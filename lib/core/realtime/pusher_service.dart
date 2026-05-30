import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:pusher_channels_flutter/pusher_channels_flutter.dart';
import '../api/api_client.dart';
import '../api/endpoints.dart';
import '../config/app_config.dart';
import '../storage/auth_storage.dart';

/// Singleton service untuk subscribe Pusher events dari backend Zasha.
///
/// Lifecycle:
///   - `init()` dipanggil lazy oleh `subscribeOrder()` — connect ke Pusher
///     sekali, lalu re-used selama app hidup.
///   - `subscribeOrder(uuid)` ref-counted: multiple caller di uuid yang sama
///     hanya subscribe 1 kali ke Pusher, stream-nya broadcast ke semua
///     listener.
///   - `unsubscribeOrder(uuid)` decrement ref. Saat 0, unsubscribe dari
///     Pusher + close StreamController.
///   - `dispose()` full shutdown (jarang dipanggil — biasanya cukup unsub).
///
/// Auth: POST /api/broadcasting/auth dgn header `Authorization: Bearer
/// <sanctum_pelanggan token>`. Backend handle multi-guard
/// (sanctum_zasha,sanctum_pelanggan).
///
/// Web compat: pakai `pusher_channels_flutter` ^2.2.1 yg di Flutter Web
/// auto-load `pusher-js` lewat platform interface. Tambahkan script tag di
/// `web/index.html`:
///   <script src="https://js.pusher.com/8.4.0/pusher.min.js"></script>
///
/// Polling tetap jalan sebagai fallback (interval extended di consumer) —
/// kalau Pusher disconnect/auth gagal, polling jadi satu-satunya sumber.
class PusherService {
  PusherService._();
  static final PusherService instance = PusherService._();

  final PusherChannelsFlutter _pusher = PusherChannelsFlutter.getInstance();
  Completer<bool>? _initCompleter; // pending/succeeded init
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

  /// True kalau init sukses DAN paling tidak satu subscribe sudah berhasil.
  /// Consumer pakai ini buat shorten polling interval atau show "Mode hemat"
  /// indikator saat realtime path mati. Default false.
  bool get realtimeAvailable => _initSucceeded && _isConnected;

  /// Public init handle — explicit eager init (mis. dipanggil di main()
  /// setelah login sukses). Idempotent dengan lazy init di subscribeOrder.
  /// Return true kalau Pusher siap dipakai.
  Future<bool> init() => _ensureInit();

  /// Init sekali per app lifetime. Idempotent — call concurrent aman, semua
  /// awaiter dapet Future yang sama. Return `false` kalau key belum di-config
  /// atau init gagal. Saat gagal (catch path), reset completer supaya retry
  /// di subscribeOrder berikutnya bisa coba init ulang — penting karena
  /// failure mode utama adalah transient (cold-start race dgn API call lain).
  Future<bool> _ensureInit() async {
    if (_initCompleter != null) return _initCompleter!.future;
    final completer = Completer<bool>();
    _initCompleter = completer;

    if (!AppConfig.pusherConfigured) {
      // Belum di-set up — non-transient, cache forever (sampai hot restart).
      if (kDebugMode) {
        debugPrint(
          '[PusherService] PUSHER_KEY belum di-set. Skip init. '
          'Lihat lib/core/config/app_config.dart.',
        );
      }
      completer.complete(false);
      return false;
    }

    try {
      await _pusher.init(
        apiKey: AppConfig.pusherKey,
        cluster: AppConfig.pusherCluster,
        useTLS: AppConfig.pusherUseTLS,
        onConnectionStateChange: _onConnectionStateChange,
        onError: _onError,
        onSubscriptionError: _onSubscriptionError,
        onEvent: _onEvent,
        onAuthorizer: _authorizer,
      );
      await _pusher.connect();
      _initSucceeded = true;
      completer.complete(true);
      return true;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[PusherService] init gagal: $e\n$st');
      }
      // Transient failure (network blip, Pusher 503) — reset completer
      // supaya next subscribeOrder bisa retry init. Tanpa reset, satu fail
      // = permanent silent degradation untuk seumur app process.
      _initCompleter = null;
      completer.complete(false);
      return false;
    }
  }

  /// Subscribe ke `private-order.{uuid}`. Return broadcast stream untuk
  /// 5 event: TawaranMasuk, OrderStatusChanged, OrderSepakat, OrderBerjalan,
  /// MitraLocationUpdated.
  ///
  /// Caller WAJIB `.cancel()` subscription-nya di dispose() + panggil
  /// `unsubscribeOrder(uuid)` untuk decrement ref count.
  ///
  /// Kalau init gagal atau key belum di-set → return Stream kosong yang
  /// langsung close, consumer pasti fallback ke polling.
  Future<Stream<OrderRealtimeEvent>> subscribeOrder(String uuid) async {
    final ok = await _ensureInit();
    if (!ok) {
      // Empty stream — listener langsung dapet onDone.
      return const Stream<OrderRealtimeEvent>.empty();
    }

    final channelName = _channelName(uuid);
    var entry = _channels[channelName];
    if (entry == null) {
      // ATOMIC: register entry + refCount=1 SEBELUM await _pusher.subscribe.
      // Tanpa ini ada race: caller B yang masuk selama caller A await akan
      // baca entry (refCount=0), increment ke 1, return stream — kalau A
      // subsequently fail, A close controller-nya, B dapet dead stream.
      entry = _OrderChannelEntry(
        controller: StreamController<OrderRealtimeEvent>.broadcast(),
        refCount: 1,
      );
      _channels[channelName] = entry;
      try {
        await _pusher.subscribe(channelName: channelName);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[PusherService] subscribe $channelName gagal: $e');
        }
        // Cuma cleanup kalau gak ada caller lain yang piggy-back selama
        // await. Kalau refCount > 1, caller B udah ngandelin stream-nya —
        // biarin entry hidup, B akan trigger cleanup pas unsubscribe-nya
        // (refCount akan turun ke 1, lalu 0).
        if (entry.refCount <= 1) {
          await entry.controller.close();
          _channels.remove(channelName);
        }
        return const Stream<OrderRealtimeEvent>.empty();
      }
      // Subscribe sukses — entry udah ter-register dgn refCount=1. Stream
      // pertama untuk caller A, return langsung.
      return entry.controller.stream;
    }
    // Existing entry (caller A udah register dulu) — piggy-back.
    entry.refCount++;
    return entry.controller.stream;
  }

  /// Decrement ref count untuk uuid. Saat 0 → unsubscribe dari Pusher + close
  /// controller. Idempotent — call pada uuid yg gak ada = no-op.
  Future<void> unsubscribeOrder(String uuid) async {
    final channelName = _channelName(uuid);
    final entry = _channels[channelName];
    if (entry == null) return;
    entry.refCount--;
    if (entry.refCount <= 0) {
      try {
        await _pusher.unsubscribe(channelName: channelName);
      } catch (_) {
        // ignore — channel mungkin udah disconnect dari sisi server
      }
      await entry.controller.close();
      _channels.remove(channelName);
    }
  }

  /// Full shutdown. Biasanya tidak dipanggil (Pusher connection di-share
  /// sepanjang app lifetime). Tersedia buat test / logout flow.
  ///
  /// NOTE: tidak close `_globalController` — singleton, bisa hidup ulang
  /// tanpa subscriber loss. Kalau benar-benar mau tear down (mis. test),
  /// instantiate ulang dgn `PusherService._()` — `instance` field final
  /// jadi gak bisa swap di production.
  Future<void> dispose() async {
    for (final entry in _channels.values) {
      await entry.controller.close();
    }
    _channels.clear();
    try {
      await _pusher.disconnect();
    } catch (_) {}
    _isConnected = false;
    _initSucceeded = false;
    _initCompleter = null;
  }

  // ── Internal ──────────────────────────────────────────────────────────

  String _channelName(String uuid) => 'private-order.$uuid';

  void _onConnectionStateChange(String prev, String current) {
    _isConnected = current == 'CONNECTED';
    if (kDebugMode) {
      debugPrint('[PusherService] connection: $prev → $current');
    }
  }

  void _onError(String message, int? code, dynamic e) {
    if (kDebugMode) {
      debugPrint('[PusherService] error: $message (code=$code, e=$e)');
    }
  }

  void _onSubscriptionError(String message, dynamic e) {
    if (kDebugMode) {
      debugPrint('[PusherService] subscribe error: $message ($e)');
    }
  }

  void _onEvent(PusherEvent event) {
    final parsed = _parseEvent(event);
    if (parsed == null) return;
    // Fan-out ke per-channel stream (typed consumer) DAN global stream
    // (untyped/global consumer). Keduanya optional — kalau gak ada
    // listener, broadcast controller silent-drop event.
    final entry = _channels[event.channelName];
    if (entry != null && !entry.controller.isClosed) {
      entry.controller.add(parsed);
    }
    if (!_globalController.isClosed) {
      _globalController.add(parsed);
    }
  }

  OrderRealtimeEvent? _parseEvent(PusherEvent event) {
    final raw = event.data;
    Map<String, dynamic> data;
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! Map) return null;
      data = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
    switch (event.eventName) {
      case 'TawaranMasuk':
        return TawaranMasukEvent.fromJson(data);
      case 'OrderStatusChanged':
        return OrderStatusChangedEvent.fromJson(data);
      case 'OrderSepakat':
        return OrderSepakatEvent.fromJson(data);
      case 'OrderBerjalan':
        return OrderBerjalanEvent.fromJson(data);
      case 'MitraLocationUpdated':
        return MitraLocationUpdatedEvent.fromJson(data);
      default:
        return null;
    }
  }

  /// onAuthorizer callback dari pusher_channels_flutter.
  /// POST ke /api/broadcasting/auth dgn Sanctum bearer (auto via interceptor).
  /// Backend balikin `{"auth":"key:signature"}` — kita return as-is.
  Future<Map<String, dynamic>?> _authorizer(
    String channelName,
    String socketId,
    dynamic options,
  ) async {
    try {
      final token = await AuthStorage.getToken();
      if (token == null || token.isEmpty) return null;
      // Pakai Dio dgn baseUrl ApiClient. Interceptor auto-attach Bearer.
      // Body: application/x-www-form-urlencoded (canonical Pusher auth
      // format; sama dengan pusher-js default). FormData = multipart, gak
      // dipakai di sini karena Laravel Broadcast::auth() simpler dgn form-
      // encoded params.
      final dio = ApiClient.createDio();
      final resp = await dio.post<dynamic>(
        ApiEndpoints.broadcastingAuth,
        data: {
          'socket_id': socketId,
          'channel_name': channelName,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
        ),
      );
      // Validasi shape: backend Laravel Broadcast::auth() balikin
      // {"auth": "<key>:<sig>"} untuk private channel. Tanpa cek, response
      // 200 kosong / wrong shape dilewatkan ke Pusher SDK yang akan fail
      // dgn error obscure ("subscription_error"). Cek eksplisit di sini
      // bikin debug lebih jelas dan return null = clean auth failure.
      final body = resp.data;
      Map<String, dynamic>? decoded;
      if (body is Map) {
        decoded = Map<String, dynamic>.from(body);
      } else if (body is String) {
        try {
          final parsed = jsonDecode(body);
          if (parsed is Map) decoded = Map<String, dynamic>.from(parsed);
        } catch (_) {}
      }
      if (decoded == null || decoded['auth'] is! String) {
        if (kDebugMode) {
          debugPrint(
            '[PusherService] auth response shape invalid for $channelName: '
            '${body.runtimeType}, keys=${decoded?.keys.toList()}',
          );
        }
        return null;
      }
      return decoded;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PusherService] authorizer gagal ($channelName): $e');
      }
      return null;
    }
  }
}

class _OrderChannelEntry {
  final StreamController<OrderRealtimeEvent> controller;
  int refCount;

  _OrderChannelEntry({required this.controller, required this.refCount});
}

// ============================================================
// EVENT TYPES — sealed hierarchy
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

double _toDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

DateTime? _parseDate(dynamic v) {
  if (v == null) return null;
  return DateTime.tryParse(v.toString());
}
