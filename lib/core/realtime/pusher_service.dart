import 'dart:async';
import 'dart:convert';
import 'package:dart_pusher_channels/dart_pusher_channels.dart';
import 'package:flutter/foundation.dart';
import '../api/endpoints.dart';
import '../config/app_config.dart';
import 'zasha_auth_delegate.dart';

/// Singleton service untuk subscribe realtime events dari backend Zasha.
///
/// **Backend:** Laravel Reverb self-hosted di `wss://ws.zasha.online:443`
/// (protokol Pusher kompatibel — nama channel & event identik dengan Pusher
/// SaaS). SDK: `dart_pusher_channels` 1.3.1 (pusher_channels_flutter di-drop
/// karena tidak support custom host).
///
/// Lifecycle:
///   - `init()` dipanggil lazy oleh `subscribeOrder()` — bikin client +
///     connect sekali, re-used selama app hidup.
///   - `subscribeOrder(uuid)` ref-counted: multiple caller di uuid yang sama
///     hanya subscribe 1 kali ke server, stream-nya broadcast ke semua listener.
///   - `unsubscribeOrder(uuid)` decrement ref. Saat 0, unsubscribe dari server
///     + cancel per-event StreamSubscription + close StreamController.
///   - `dispose()` full shutdown (jarang dipanggil — biasanya cukup unsub).
///
/// Auth private channel: POST `/broadcasting/auth` dengan Bearer Sanctum
/// token (auto-inject via Dio interceptor). Kita pakai custom authorizer
/// (implement `EndpointAuthorizableChannelAuthorizationDelegate`) BUKAN
/// built-in `HttpTokenAuthorizationDelegate.forPrivateChannel` — karena
/// built-in cuma terima headers statis di init, padahal Sanctum token bisa
/// rotate antar subscribe. Custom delegate baca token segar tiap auth call.
///
/// Reconnect: SDK auto-reconnect saat socket drop (controller.dart:313-325).
/// Kita listen `client.onConnectionEstablished` lalu panggil
/// `subscribeIfNotUnsubscribed()` di semua channel cache (canonical pattern
/// dari SDK example) supaya channel re-auth + re-subscribe otomatis.
///
/// Polling tetap jalan sebagai fallback (interval di AppConfig
/// pollingFallbackInterval) — kalau realtime disconnect/auth gagal, polling
/// jadi satu-satunya sumber. JANGAN dimatikan.
class PusherService {
  PusherService._();
  static final PusherService instance = PusherService._();

  PusherChannelsClient? _client;
  StreamSubscription<PusherChannelsClientLifeCycleState>? _lifecycleSub;
  StreamSubscription<void>? _reconnectSub;

  Completer<bool>? _initCompleter;
  bool _initSucceeded = false;
  bool _isConnected = false;

  final Map<String, _OrderChannelEntry> _channels = {};

  /// Global broadcast stream — semua event dari semua channel di-fan-out
  /// ke sini selain ke per-channel stream. Buat consumer yang mau pasang
  /// listener level-app (mis. global notif dispatcher) tanpa peduli channel.
  /// Per-channel typed stream tetap tersedia via [subscribeOrder] — lebih
  /// type-safe.
  final StreamController<OrderRealtimeEvent> _globalController =
      StreamController<OrderRealtimeEvent>.broadcast();

  /// Lihat [_globalController].
  Stream<OrderRealtimeEvent> get events => _globalController.stream;

  bool get isConnected => _isConnected;

  /// True kalau init sukses DAN socket established. Consumer pakai ini buat
  /// shorten polling interval atau show "Mode hemat" indikator saat realtime
  /// path mati. Default false.
  bool get realtimeAvailable => _initSucceeded && _isConnected;

  /// Public init handle — explicit eager init (mis. dipanggil di main()
  /// setelah login sukses). Idempotent dengan lazy init di subscribeOrder.
  /// Return true kalau client siap dipakai.
  Future<bool> init() => _ensureInit();

  /// Init sekali per app lifetime. Idempotent — call concurrent aman, semua
  /// awaiter dapet Future yang sama. Return `false` kalau key/host belum
  /// di-config atau init gagal. Saat gagal (catch path), reset completer
  /// supaya retry di subscribeOrder berikutnya bisa coba init ulang —
  /// penting karena failure mode utama adalah transient (cold-start race
  /// dengan API call lain).
  Future<bool> _ensureInit() async {
    if (_initCompleter != null) return _initCompleter!.future;
    final completer = Completer<bool>();
    _initCompleter = completer;

    if (!AppConfig.pusherConfigured) {
      if (kDebugMode) {
        debugPrint(
          '[PusherService] PUSHER_KEY / PUSHER_HOST belum di-set. Skip init. '
          'Lihat lib/core/config/app_config.dart.',
        );
      }
      completer.complete(false);
      return false;
    }

    try {
      final options = PusherChannelsOptions.fromHost(
        scheme: AppConfig.pusherScheme,
        host: AppConfig.pusherHost,
        port: AppConfig.pusherPort,
        key: AppConfig.pusherKey,
      );

      final client = PusherChannelsClient.websocket(
        options: options,
        connectionErrorHandler: (exception, trace, refresh) {
          if (kDebugMode) {
            debugPrint('[PusherService] connection error: $exception');
          }
          // SDK auto-reconnects on socket drop via controller._shouldReconnectOnDone.
          // JANGAN panggil refresh() di sini — itu force-cycle dan bisa loop kalau
          // backend lagi 5xx. Biarin SDK manage exponential backoff sendiri.
        },
      );
      _client = client;

      // Listen lifecycle untuk update _isConnected.
      _lifecycleSub = client.lifecycleStream.listen(_onLifecycleState);

      // Auto re-subscribe semua channel cache saat socket re-established.
      // Pola canonical dari SDK example: subscribeIfNotUnsubscribed() akan
      // re-trigger auth POST + send pusher:subscribe lagi (private_channel.dart
      // override subscribe()).
      //
      // Sengaja DISERIALKAN (bukan loop sinkron fire-all-at-once): tiap
      // re-subscribe trigger POST /broadcasting/auth baru. Kalau ada banyak
      // channel cache (mis. tracking order + chat dibuka bersamaan) dan socket
      // reconnect, loop sinkron bikin semua auth POST nembak nyaris bersamaan
      // → backend rate-limit ("too many attempts" / 429). Delay kecil antar
      // channel meratakan beban request tanpa bikin reconnect kerasa lambat.
      _reconnectSub = client.onConnectionEstablished.listen((_) {
        unawaited(_resubscribeAllSerially());
      });

      await client.connect();
      _initSucceeded = true;
      completer.complete(true);
      return true;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[PusherService] init gagal: $e\n$st');
      }
      // Transient failure (network blip, server 503) — reset supaya next
      // subscribeOrder bisa retry init. Tanpa reset, satu fail = permanent
      // silent degradation seumur app process.
      await _lifecycleSub?.cancel();
      _lifecycleSub = null;
      await _reconnectSub?.cancel();
      _reconnectSub = null;
      _client = null;
      _initCompleter = null;
      completer.complete(false);
      return false;
    }
  }

  /// Subscribe ke `private-order.{uuid}`. Return broadcast stream untuk
  /// 6 event: TawaranMasuk, OrderStatusChanged, OrderSepakat, OrderBerjalan,
  /// MitraLocationUpdated, RincianItemDikoreksi.
  ///
  /// Caller WAJIB `.cancel()` subscription-nya di dispose() + panggil
  /// `unsubscribeOrder(uuid)` untuk decrement ref count.
  ///
  /// Kalau init gagal atau key belum di-set → return Stream kosong yang
  /// langsung close, consumer pasti fallback ke polling.
  Future<Stream<OrderRealtimeEvent>> subscribeOrder(String uuid) async {
    final ok = await _ensureInit();
    if (!ok || _client == null) {
      return const Stream<OrderRealtimeEvent>.empty();
    }

    final channelName = _channelName(uuid);
    var entry = _channels[channelName];
    if (entry != null) {
      entry.refCount++;
      return entry.controller.stream;
    }

    // ATOMIC: register entry SEBELUM `ch.subscribe()` supaya caller B yang
    // masuk selama auth POST async tidak dapet dead stream.
    final controller =
        StreamController<OrderRealtimeEvent>.broadcast();
    final eventSubs = <StreamSubscription<ChannelReadEvent>>[];

    try {
      final ch = _client!.privateChannel(
        channelName,
        authorizationDelegate: const ZashaPrivateAuthDelegate(
          endpointPath: ApiEndpoints.broadcastingAuth,
          label: 'PusherService',
        ),
      );

      // Bind 6 event SEBELUM subscribe — supaya kalau frame pertama datang
      // immediately after pusher:subscription_succeeded, listener-nya udah
      // siap. bind() return Stream<ChannelReadEvent>; sub-nya nyalain stream.
      eventSubs.addAll([
        ch.bind('TawaranMasuk').listen((e) => _safeEmit(
              controller,
              () => TawaranMasukEvent.fromJson(_payload(e)),
              'TawaranMasuk',
            )),
        ch.bind('OrderStatusChanged').listen((e) => _safeEmit(
              controller,
              () => OrderStatusChangedEvent.fromJson(_payload(e)),
              'OrderStatusChanged',
            )),
        ch.bind('OrderSepakat').listen((e) => _safeEmit(
              controller,
              () => OrderSepakatEvent.fromJson(_payload(e)),
              'OrderSepakat',
            )),
        ch.bind('OrderBerjalan').listen((e) => _safeEmit(
              controller,
              () => OrderBerjalanEvent.fromJson(_payload(e)),
              'OrderBerjalan',
            )),
        ch.bind('MitraLocationUpdated').listen((e) => _safeEmit(
              controller,
              () => MitraLocationUpdatedEvent.fromJson(_payload(e)),
              'MitraLocationUpdated',
            )),
        // Case 15 — checkpoint on-demand "Menuju Lokasi N" (Jastip
        // multi-lokasi). BEDA dari MitraLocationUpdated di atas: cuma
        // ditembak SEKALI per checkpoint (bukan tiap 5 detik), dan mitra
        // Jastip multi-lokasi berhenti manggil endpoint /location sama
        // sekali — jadi channel yang sama dipakai 2 event yang saling
        // eksklusif tergantung kategori order.
        ch.bind('MitraMenujuLokasi').listen((e) => _safeEmit(
              controller,
              () => MitraMenujuLokasiEvent.fromJson(_payload(e)),
              'MitraMenujuLokasi',
            )),
        ch.bind('RincianItemDikoreksi').listen((e) => _safeEmit(
              controller,
              () => RincianItemDikoreksiEvent.fromJson(_payload(e)),
              'RincianItemDikoreksi',
            )),
        // Case-19 — versi KATALOG dari RincianItemDikoreksi di atas (order
        // produk, bukan Jastip Custom pickup bebas). Event & payload
        // TERPISAH (nama field beda: nama_produk/harga_lama/harga_ajuan vs
        // nama_item/harga_satuan_lama/harga_satuan_baru) — JANGAN disatukan
        // dengan RincianItemDikoreksiEvent, beda bentuk data.
        ch.bind('RincianItemKatalogDikoreksi').listen((e) => _safeEmit(
              controller,
              () => RincianItemKatalogDikoreksiEvent.fromJson(_payload(e)),
              'RincianItemKatalogDikoreksi',
            )),
      ]);

      entry = _OrderChannelEntry(
        controller: controller,
        channel: ch,
        eventSubs: eventSubs,
        refCount: 1,
      );
      _channels[channelName] = entry;

      // PrivateChannel.subscribe() override-nya async-auth internal — gak
      // return Future, tapi sambil background kerja: tarik authKey via
      // delegate, kirim pusher:subscribe dengan auth=<authKey>. Error auth
      // di-callback via _ZashaPrivateAuthDelegate.onAuthFailed → log debug,
      // channel stay un-subscribed, stream tetap hidup, polling fallback
      // ambil alih.
      ch.subscribe();

      return entry.controller.stream;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PusherService] subscribe $channelName gagal: $e');
      }
      for (final s in eventSubs) {
        await s.cancel();
      }
      await controller.close();
      _channels.remove(channelName);
      return const Stream<OrderRealtimeEvent>.empty();
    }
  }

  /// Decrement ref count untuk uuid. Saat 0 → cancel per-event subscription,
  /// unsubscribe channel di server, close controller. Idempotent — call pada
  /// uuid yg gak ada = no-op.
  Future<void> unsubscribeOrder(String uuid) async {
    final channelName = _channelName(uuid);
    final entry = _channels[channelName];
    if (entry == null) return;
    entry.refCount--;
    if (entry.refCount <= 0) {
      for (final s in entry.eventSubs) {
        await s.cancel();
      }
      try {
        // PrivateChannel.unsubscribe() sync void (private_channel.dart:118)
        // — kirim pusher:unsubscribe ke server. Channel instance tetap cached
        // di SDK ChannelsManager, bisa di-subscribe lagi nanti kalau perlu.
        entry.channel.unsubscribe();
      } catch (_) {
        // ignore — channel mungkin udah disconnect dari sisi server
      }
      await entry.controller.close();
      _channels.remove(channelName);
    }
  }

  /// Full shutdown. Biasanya tidak dipanggil (client connection di-share
  /// sepanjang app lifetime). Tersedia buat test / logout flow.
  ///
  /// NOTE: tidak close `_globalController` — singleton, bisa hidup ulang
  /// tanpa subscriber loss. Kalau benar-benar mau tear down (mis. test),
  /// instantiate ulang dgn `PusherService._()` — `instance` field final
  /// jadi gak bisa swap di production.
  Future<void> dispose() async {
    for (final entry in _channels.values) {
      for (final s in entry.eventSubs) {
        await s.cancel();
      }
      try {
        entry.channel.unsubscribe();
      } catch (_) {}
      await entry.controller.close();
    }
    _channels.clear();

    await _lifecycleSub?.cancel();
    _lifecycleSub = null;
    await _reconnectSub?.cancel();
    _reconnectSub = null;

    try {
      await _client?.disconnect();
    } catch (_) {}
    // NOTE: tidak panggil _client?.dispose() — itu full tear-down controller
    // dan client gak bisa reuse. Match perilaku lama (cuma disconnect, supaya
    // _ensureInit bisa konstruksi ulang kalau dipanggil lagi).
    _client = null;
    _isConnected = false;
    _initSucceeded = false;
    _initCompleter = null;
  }

  // ── Internal ──────────────────────────────────────────────────────────

  /// Re-subscribe semua channel cache satu per satu (bukan concurrent) saat
  /// socket reconnect, dengan jeda kecil antar channel supaya POST
  /// /broadcasting/auth tidak membanjiri backend bersamaan. Channel >10
  /// diproses per-batch (5 channel/batch) dengan jeda lebih panjang antar
  /// batch, supaya total waktu re-subscribe tidak terlalu lama kalau cache
  /// channel banyak.
  static const _resubscribeDelay = Duration(milliseconds: 200);
  static const _resubscribeBatchSize = 5;
  static const _resubscribeBatchDelay = Duration(milliseconds: 400);

  Future<void> _resubscribeAllSerially() async {
    final entries = _channels.values.toList(growable: false);
    for (var i = 0; i < entries.length; i++) {
      try {
        entries[i].channel.subscribeIfNotUnsubscribed();
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[PusherService] re-subscribe failed: $e');
        }
      }
      final isLast = i == entries.length - 1;
      if (isLast) break;
      final isBatchBoundary = (i + 1) % _resubscribeBatchSize == 0;
      await Future.delayed(
        isBatchBoundary ? _resubscribeBatchDelay : _resubscribeDelay,
      );
    }
  }

  String _channelName(String uuid) => 'private-order.$uuid';

  void _onLifecycleState(PusherChannelsClientLifeCycleState state) {
    // Hanya `establishedConnection` yang dianggap "connected" — semua state
    // lain (pendingConnection, reconnecting, disconnected, connectionError,
    // gotPusherError, inactive, disposed) → false. Bukan masalah kalau false
    // selama reconnect window karena event tidak datang di socket mati.
    _isConnected =
        state == PusherChannelsClientLifeCycleState.establishedConnection;
    if (kDebugMode) {
      debugPrint('[PusherService] lifecycle: $state (connected=$_isConnected)');
    }
  }

  /// Ambil payload dari ChannelReadEvent. SDK kirim `data` sebagai dynamic
  /// (biasanya String JSON-encoded). `tryGetDataAsMap()` parse lalu return
  /// Map atau null. Fallback manual jsonDecode utk corner case raw String/Map.
  Map<String, dynamic> _payload(ChannelReadEvent e) {
    final m = e.tryGetDataAsMap();
    if (m != null) return m;
    final raw = e.data;
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return const {};
  }

  /// Wrap factory `fromJson` di try/catch — kalau payload Reverb missing
  /// required field (offer_id, order_uuid, dst), fromJson throw cast error.
  /// Old `_parseEvent` silently return null → di kita silent-drop juga.
  /// Tanpa wrap, satu bad frame bisa close bind() stream untuk channel itu.
  void _safeEmit(
    StreamController<OrderRealtimeEvent> ch,
    OrderRealtimeEvent Function() build,
    String eventName,
  ) {
    OrderRealtimeEvent parsed;
    try {
      parsed = build();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PusherService] parse $eventName gagal: $e');
      }
      return;
    }
    if (!ch.isClosed) ch.add(parsed);
    if (!_globalController.isClosed) _globalController.add(parsed);
  }
}

class _OrderChannelEntry {
  final StreamController<OrderRealtimeEvent> controller;
  final PrivateChannel channel;
  final List<StreamSubscription<ChannelReadEvent>> eventSubs;
  int refCount;

  _OrderChannelEntry({
    required this.controller,
    required this.channel,
    required this.eventSubs,
    required this.refCount,
  });
}

// ============================================================
// EVENT TYPES — sealed hierarchy (PUBLIC API, preserved verbatim)
// ============================================================

sealed class OrderRealtimeEvent {
  const OrderRealtimeEvent();
}

/// `TawaranMasuk` — mitra submit offer baru.
/// Payload sync dgn BiddingPresenter::offerForPelanggan: offer_id, harga_tawar,
/// zasha(id,nama,avatar_url,rating_avg,total_order,jarak_km,kota_snippet),
/// created_at.
class TawaranMasukEvent extends OrderRealtimeEvent {
  final int offerId;
  final int hargaTawar;
  final Map<String, dynamic>? zasha;
  final DateTime? createdAt;

  const TawaranMasukEvent({
    required this.offerId,
    required this.hargaTawar,
    required this.zasha,
    required this.createdAt,
  });

  factory TawaranMasukEvent.fromJson(Map<String, dynamic> json) {
    return TawaranMasukEvent(
      offerId: (json['offer_id'] as num).toInt(),
      hargaTawar: (json['harga_tawar'] as num?)?.toInt() ?? 0,
      zasha: json['zasha'] is Map
          ? Map<String, dynamic>.from(json['zasha'] as Map)
          : null,
      createdAt: _parseDate(json['created_at']),
    );
  }
}

/// `OrderStatusChanged` — status order berubah.
/// Payload: status, matched_at, zasha(nama,hp,rating_avg,total_order).
class OrderStatusChangedEvent extends OrderRealtimeEvent {
  final String status;
  final DateTime? matchedAt;
  final Map<String, dynamic>? zasha;

  const OrderStatusChangedEvent({
    required this.status,
    required this.matchedAt,
    required this.zasha,
  });

  factory OrderStatusChangedEvent.fromJson(Map<String, dynamic> json) {
    return OrderStatusChangedEvent(
      status: (json['status'] ?? '') as String,
      matchedAt: _parseDate(json['matched_at']),
      zasha: json['zasha'] is Map
          ? Map<String, dynamic>.from(json['zasha'] as Map)
          : null,
    );
  }
}

/// `OrderSepakat` — pelanggan terima salah satu offer.
/// Payload: order_uuid, status, harga_sepakat, pin, zasha_id, offer_id.
class OrderSepakatEvent extends OrderRealtimeEvent {
  final String orderUuid;
  final String status;
  final int hargaSepakat;
  final String? pin;
  final int? zashaId;
  final int? offerId;

  const OrderSepakatEvent({
    required this.orderUuid,
    required this.status,
    required this.hargaSepakat,
    required this.pin,
    required this.zashaId,
    required this.offerId,
  });

  factory OrderSepakatEvent.fromJson(Map<String, dynamic> json) {
    return OrderSepakatEvent(
      orderUuid: (json['order_uuid'] ?? '') as String,
      status: (json['status'] ?? '') as String,
      hargaSepakat: (json['harga_sepakat'] as num?)?.toInt() ?? 0,
      pin: json['pin'] as String?,
      zashaId: (json['zasha_id'] as num?)?.toInt(),
      offerId: (json['offer_id'] as num?)?.toInt(),
    );
  }
}

/// `OrderBerjalan` — mitra input PIN, order resmi berjalan.
/// Payload: order_uuid, status, pin_confirmed_at.
class OrderBerjalanEvent extends OrderRealtimeEvent {
  final String orderUuid;
  final String status;
  final DateTime? pinConfirmedAt;

  const OrderBerjalanEvent({
    required this.orderUuid,
    required this.status,
    required this.pinConfirmedAt,
  });

  factory OrderBerjalanEvent.fromJson(Map<String, dynamic> json) {
    return OrderBerjalanEvent(
      orderUuid: (json['order_uuid'] ?? '') as String,
      status: (json['status'] ?? '') as String,
      pinConfirmedAt: _parseDate(json['pin_confirmed_at']),
    );
  }
}

/// `MitraLocationUpdated` — GPS ping dari mitra.
/// Payload: order_uuid, lat, lng, updated_at.
class MitraLocationUpdatedEvent extends OrderRealtimeEvent {
  final String orderUuid;
  final double lat;
  final double lng;
  final DateTime? updatedAt;

  const MitraLocationUpdatedEvent({
    required this.orderUuid,
    required this.lat,
    required this.lng,
    required this.updatedAt,
  });

  factory MitraLocationUpdatedEvent.fromJson(Map<String, dynamic> json) {
    return MitraLocationUpdatedEvent(
      orderUuid: (json['order_uuid'] ?? '') as String,
      lat: _toDouble(json['lat']),
      lng: _toDouble(json['lng']),
      updatedAt: _parseDate(json['updated_at']),
    );
  }
}

/// `MitraMenujuLokasi` — Case 15, checkpoint on-demand (BUKAN live
/// tracking). Ditembak SEKALI saat mitra tap "Menuju Lokasi N" di order
/// Jastip multi-lokasi — snapshot GPS sesaat, tidak ada update lanjutan
/// sampai checkpoint berikutnya. Payload dari
/// `app/Events/MitraMenujuLokasi.php`: order_uuid, pickup_id, lat, lng,
/// sent_at. Konsumen (matched_screen/order_matched_content) re-center peta
/// SEKALI saat terima ini — tidak ada animasi kontinu seperti
/// MitraLocationUpdated.
class MitraMenujuLokasiEvent extends OrderRealtimeEvent {
  final String orderUuid;
  final int pickupId;
  final double lat;
  final double lng;
  final DateTime? sentAt;

  const MitraMenujuLokasiEvent({
    required this.orderUuid,
    required this.pickupId,
    required this.lat,
    required this.lng,
    required this.sentAt,
  });

  factory MitraMenujuLokasiEvent.fromJson(Map<String, dynamic> json) {
    return MitraMenujuLokasiEvent(
      orderUuid: (json['order_uuid'] ?? '') as String,
      pickupId: (json['pickup_id'] as num?)?.toInt() ?? 0,
      lat: _toDouble(json['lat']),
      lng: _toDouble(json['lng']),
      sentAt: _parseDate(json['sent_at']),
    );
  }
}

/// `RincianItemDikoreksi` — mitra koreksi harga 1 item di 1 titik pickup
/// jastip multi-lokasi (jastip §5.3-5.4 master spec). Payload dari
/// `app/Events/RincianItemDikoreksi.php`: order_uuid, item_id, nama_item,
/// qty, harga_satuan_lama, harga_satuan_baru, lokasi_nama, status,
/// koreksi_expired_at. TIDAK ADA aksi tolak — pelanggan cuma diam (auto-
/// accept 60 detik, lazy-resolve server) atau edit+kunci manual.
class RincianItemDikoreksiEvent extends OrderRealtimeEvent {
  final String orderUuid;
  final int itemId;
  final String namaItem;
  final int qty;
  final int hargaSatuanLama;
  final int hargaSatuanBaru;
  final String lokasiNama;
  final String status;
  final DateTime? koreksiExpiredAt;

  const RincianItemDikoreksiEvent({
    required this.orderUuid,
    required this.itemId,
    required this.namaItem,
    required this.qty,
    required this.hargaSatuanLama,
    required this.hargaSatuanBaru,
    required this.lokasiNama,
    required this.status,
    required this.koreksiExpiredAt,
  });

  factory RincianItemDikoreksiEvent.fromJson(Map<String, dynamic> json) {
    return RincianItemDikoreksiEvent(
      orderUuid: (json['order_uuid'] ?? '') as String,
      itemId: (json['item_id'] as num?)?.toInt() ?? 0,
      namaItem: (json['nama_item'] ?? '') as String,
      qty: (json['qty'] as num?)?.toInt() ?? 0,
      hargaSatuanLama: (json['harga_satuan_lama'] as num?)?.toInt() ?? 0,
      hargaSatuanBaru: (json['harga_satuan_baru'] as num?)?.toInt() ?? 0,
      lokasiNama: (json['lokasi_nama'] ?? '') as String,
      status: (json['status'] ?? '') as String,
      koreksiExpiredAt: _parseDate(json['koreksi_expired_at']),
    );
  }
}

/// `RincianItemKatalogDikoreksi` — case-19, versi KATALOG dari
/// [RincianItemDikoreksiEvent] (order produk dari `jastip_produk`, BUKAN
/// Jastip Custom pickup bebas). Payload dari
/// `app/Events/RincianItemKatalogDikoreksi.php`: order_uuid, item_id,
/// nama_produk, qty, harga_lama, harga_ajuan, warung_id, status,
/// koreksi_expired_at. Beda dari versi pickup: field bernama
/// `nama_produk`/`harga_lama`/`harga_ajuan` (bukan
/// `nama_item`/`harga_satuan_lama`/`harga_satuan_baru`), dan punya
/// `warung_id` (order katalog boleh 1 toko banyak warung). PUNYA aksi
/// tolak (beda dari versi pickup yang cuma diam/edit — lihat case-19 §
/// "Item DENGAN ajuan harga → pelanggan approve/reject PER PRODUK").
class RincianItemKatalogDikoreksiEvent extends OrderRealtimeEvent {
  final String orderUuid;
  final int itemId;
  final String namaProduk;
  final int qty;
  final int hargaLama;
  final int hargaAjuan;
  final int? warungId;
  final String status;
  final DateTime? koreksiExpiredAt;

  const RincianItemKatalogDikoreksiEvent({
    required this.orderUuid,
    required this.itemId,
    required this.namaProduk,
    required this.qty,
    required this.hargaLama,
    required this.hargaAjuan,
    this.warungId,
    required this.status,
    required this.koreksiExpiredAt,
  });

  factory RincianItemKatalogDikoreksiEvent.fromJson(Map<String, dynamic> json) {
    return RincianItemKatalogDikoreksiEvent(
      orderUuid: (json['order_uuid'] ?? '') as String,
      itemId: (json['item_id'] as num?)?.toInt() ?? 0,
      namaProduk: (json['nama_produk'] ?? '') as String,
      qty: (json['qty'] as num?)?.toInt() ?? 0,
      hargaLama: (json['harga_lama'] as num?)?.toInt() ?? 0,
      hargaAjuan: (json['harga_ajuan'] as num?)?.toInt() ?? 0,
      warungId: (json['warung_id'] as num?)?.toInt(),
      status: (json['status'] ?? '') as String,
      koreksiExpiredAt: _parseDate(json['koreksi_expired_at']),
    );
  }
}

double _toDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

DateTime? _parseDate(dynamic v) {
  if (v == null) return null;
  return DateTime.tryParse(v.toString());
}
