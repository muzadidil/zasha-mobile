import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/polling_config.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/errors/user_friendly_error.dart';
import '../../../core/realtime/pusher_service.dart';
import '../../../theme/colors.dart';
import 'data/bidding_repository.dart';
import 'data/route_repository.dart';
import 'domain/bidding_order.dart';

/// Layar pasca-match (sepakat / berjalan / selesai) — extracted dari
/// `form_order_screen.dart` supaya bisa dibuka ulang dari riwayat (atau
/// notifikasi nantinya), tidak hanya dari flow post→bidding.
///
/// **Visual + lifecycle DIPERTAHANKAN IDENTIK** dengan versi yang sebelumnya
/// jadi child di `_BiddingScreen.build()`. Yang berubah hanya:
///   - Class rename: `_MatchedScreen` → `MatchedScreen` (public)
///   - Constructor input: dropped `_Offer mitra` (private cross-file dep).
///     Mitra view model di-derive internal dari `order.zasha` lewat
///     [_MatchedMitraVm.fromOrder]. Backend invariant post-sepakat:
///     `api.zasha.id == order.zasha.id` (same Zasha row, lihat
///     BiddingPresenter.php:113-121 vs 196-210), jadi color palette pick
///     identik dengan _toUiOffer behavior lama.
///   - `hargaDeal` jadi nullable. Null → derive `order.hargaSepakat ??
///     order.hargaAjuan`. Post flow tetap pass explicit value dgn fallback
///     chain `_matchedApiOffer?.hargaTawar` (lihat call site di
///     form_order_screen.dart).
///
/// PINGGIRAN UTAMA YANG TIDAK BERUBAH (penting buat post flow):
///   - State (`_order`, polling, realtime sub, rating state, tracking map,
///     OSRM route) identik.
///   - `didUpdateWidget` masih reconcile dari `widget.order` — supaya kalau
///     dipakai sebagai child build (`_BiddingScreen.build()` post flow),
///     update parent tetap nyampe.
///   - `onClose` tetap dipanggil pas tap "Kembali ke Beranda" / "Tutup".
///     Post flow pass `popUntil(isFirst)`; riwayat path pass `pop()`.
///
/// Dual mode usage:
///   1. Post flow: `_BiddingScreen.build()` return MatchedScreen sebagai
///      child (BUKAN Navigator.push) supaya didUpdateWidget bisa nge-feed
///      perubahan dari parent state.
///   2. Riwayat path: push via GoRouter `/orders/matched` route. Parent
///      tidak rebuild dgn order baru, tapi `_initRealtime()` (event Pusher)
///      + refresh on-open/on-resume jadi sumber update — TIDAK ADA polling
///      loop lagi (lihat initState/didChangeAppLifecycleState).
class MatchedScreen extends ConsumerStatefulWidget {
  final BiddingOrder order;

  /// Harga deal eksplisit. Null → derive `order.hargaSepakat ??
  /// order.hargaAjuan`. Post flow pass `_order.hargaSepakat ??
  /// _matchedApiOffer?.hargaTawar ?? _order.hargaAjuan` (preserve fallback
  /// chain asli — _matchedApiOffer cuma ada di _BiddingScreen scope).
  final int? hargaDeal;

  final VoidCallback onClose;

  const MatchedScreen({
    super.key,
    required this.order,
    this.hargaDeal,
    required this.onClose,
  });

  @override
  ConsumerState<MatchedScreen> createState() => _MatchedScreenState();
}

/// Mitra view model untuk render di matched/rating view. Pengganti `_Offer`
/// (yang stay private di form_order_screen.dart untuk offer card).
///
/// Sentinel `kendaraan = 'Mitra Zasha'`, `plat = '—'`, `eta = 0` di-preserve
/// karena `_buildMitraRow` render `'${kendaraan} · ${plat}'` dan
/// `_buildMatchedView` render `'± ${eta} menit'` — bagian visual yang
/// JANGAN hilang (constraint "sama persis").
class _MatchedMitraVm {
  final String nama;
  final double rating;
  final int trips;
  final Color warna;

  // Legacy sentinels — preserve render `'${kendaraan} · ${plat}'` di
  // _buildMitraRow dan `'± ${eta} menit'` di _buildMatchedView. Initializer
  // langsung di field (BUKAN constructor param) karena nilainya gak pernah
  // beda — VM ini selalu produk backend `order.zasha`.
  final String kendaraan = 'Mitra Zasha';
  final String plat = '—';
  final int eta = 0;

  _MatchedMitraVm({
    required this.nama,
    required this.rating,
    required this.trips,
    required this.warna,
  });

  factory _MatchedMitraVm.fromOrder(BiddingOrder order) {
    final z = order.zasha;
    final id = z?.id ?? 0;
    return _MatchedMitraVm(
      nama: z?.nama ?? 'Mitra',
      rating: z?.ratingAvg ?? 0,
      trips: z?.totalOrder ?? 0,
      warna: _palette[id.abs() % _palette.length],
    );
  }
}

class _MatchedScreenState extends ConsumerState<MatchedScreen>
    with WidgetsBindingObserver {
  late BiddingOrder _order = widget.order;
  bool _appInForeground = true;

  // Pusher realtime — sama channel dgn _BiddingScreen (ref-counted di service).
  // Listener handle OrderStatusChanged + OrderBerjalan (status flip) +
  // MitraLocationUpdated (GPS marker tanpa fetch /status).
  StreamSubscription<OrderRealtimeEvent>? _rtSub;

  // In-flight dedup (sama alasannya dgn _BiddingScreen — Pusher burst event
  // + 15s timer bisa trigger overlapping _poll → stale overwrite).
  bool _polling = false;

  // Rating state
  int _bintang = 0;
  final TextEditingController _komentarCtrl = TextEditingController();
  bool _submittingRating = false;
  bool _thanks = false;
  String? _rateError;

  // ── Tracking map (live posisi mitra) ────────────────────────────────
  // Map cuma muncul di _buildMatchedView (status sepakat/berjalan). Pas
  // status berubah ke selesai/batal/expired, build() pindah ke view lain
  // dan map widget di-dispose otomatis oleh framework.
  // Auto-fit bounds dilakukan SATU KALI pas mitra_location pertama datang,
  // supaya view gak loncat-loncat tiap mitra gerak. User-controlled zoom
  // Sekarang pakai Google Map (SDK mobile, map load gratis) — user bebas
  // pan/zoom manual, gaya sama dengan tracking di app mitra.
  gmaps.GoogleMapController? _trackingGmapCtrl;
  bool _trackingFitDone = false;

  // ── Garis rute OSRM ─────────────────────────────────────────────────
  // Polyline biru ngikutin jalan dari mitra → pelanggan. Recalc di-throttle
  // (>=100m pergerakan ATAU >=20s) supaya gak spam OSRM public demo.
  // Kalau OSRM gagal/timeout, _routePoints null → fallback garis lurus
  // tipis (lihat _buildTrackingMap).
  List<LatLng>? _routePoints;
  LatLng? _lastRouteFrom;
  DateTime? _lastRouteAt;
  bool _routeFetching = false;
  bool _routeFitDone = false;
  static const double _routeRecalcMinMeters = 100;
  static const Duration _routeRecalcMinInterval = Duration(seconds: 20);
  static const Distance _distance = Distance();

  /// Mitra VM untuk render — di-derive ulang setiap akses dari `_order.zasha`.
  /// Murah (4 field copy). Kalau order.zasha berubah lewat poll/realtime,
  /// VM otomatis ikut.
  _MatchedMitraVm get _mitraVm => _MatchedMitraVm.fromOrder(_order);

  /// Harga deal yang ditampilkan. Eksplisit dari widget.hargaDeal kalau
  /// di-pass (post flow), kalau null derive dari order.
  int get _hargaDeal =>
      widget.hargaDeal ?? _order.hargaSepakat ?? _order.hargaAjuan;

  // Polling fallback — websocket bisa mati di shared hosting; tanpa ini
  // status flip & posisi mitra tidak pernah update sampai app di-resume.
  Timer? _fallbackPoll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Refresh saat layar dibuka. Update instan via event Reverb
    // (OrderStatusChanged/OrderBerjalan/MitraLocationUpdated via
    // _onRealtimeEvent), PLUS polling fallback (interval dari
    // PollingConfig — admin atur via Filament).
    if (!_order.isFinal) _poll();
    _fallbackPoll = Timer.periodic(PollingConfig.interval, (_) {
      if (!mounted ||
          !PollingConfig.matchedEnabled ||
          !_appInForeground ||
          _order.isFinal) {
        return;
      }
      _poll();
    });
    _initRealtime();
    // Kalau order pertama datang udah ada mitra_location (mis. user balik
    // ke screen setelah background), fit setelah frame pertama + trigger
    // route fetch.
    if (_order.mitraLocation != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitTrackingBounds());
      _maybeUpdateRoute();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Refresh SEKALI saat app kembali ke foreground — bukan loop.
    final inForeground = state == AppLifecycleState.resumed;
    if (_appInForeground != inForeground) {
      _appInForeground = inForeground;
      if (inForeground && !_order.isFinal) _poll();
    }
  }

  @override
  void didUpdateWidget(covariant MatchedScreen old) {
    super.didUpdateWidget(old);
    // _BiddingScreen state masih hidup setelah matched → rebuild bisa pass
    // order baru ke MatchedScreen. Tanpa ini, kita stuck di snapshot
    // widget.order yang lama. Lihat finding race-correctness #5.
    if (widget.order.uuid != old.order.uuid ||
        widget.order.status != old.order.status ||
        widget.order.hargaSepakat != old.order.hargaSepakat) {
      _order = widget.order;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fallbackPoll?.cancel();
    _komentarCtrl.dispose();
    _trackingGmapCtrl?.dispose();
    _rtSub?.cancel();
    PusherService.instance.unsubscribeOrder(_order.uuid);
    super.dispose();
  }

  Future<void> _initRealtime() async {
    final stream = await PusherService.instance.subscribeOrder(_order.uuid);
    if (!mounted) {
      // Race: dispose ran during await. Compensate ref-count.
      await PusherService.instance.unsubscribeOrder(_order.uuid);
      return;
    }
    _rtSub = stream.listen(_onRealtimeEvent);
    // Reconciliation poll setelah subscribe ready, sama alasannya dgn
    // _BiddingScreen — event yang fire selama subscribe await bisa lost.
    if (!_order.isFinal) _poll();
  }

  void _onRealtimeEvent(OrderRealtimeEvent event) {
    if (!mounted) return;
    switch (event) {
      case MitraLocationUpdatedEvent(
          lat: final lat,
          lng: final lng,
          updatedAt: final ts
        ):
        // Update marker tanpa hit /status — hemat request paling banyak (event
        // ini fire tiap mitra GPS ping, bisa per beberapa detik).
        final hadMitraLoc = _order.mitraLocation != null;
        setState(() {
          _order = _order.copyWith(
            mitraLocation: MitraLocation(lat: lat, lng: lng, updatedAt: ts),
          );
        });
        if (!hadMitraLoc && !_trackingFitDone) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _fitTrackingBounds());
        }
        _maybeUpdateRoute();
      case OrderStatusChangedEvent() ||
            OrderBerjalanEvent() ||
            OrderSepakatEvent():
        // Status flip — refetch /status biar zasha, harga_sepakat, pin, dll
        // sinkron sebelum render view berikutnya.
        _poll();
      case TawaranMasukEvent():
        // Tidak relevan di matched screen (sudah pasca-sepakat) — ignore.
        break;
    }
  }

  Future<void> _poll() async {
    if (!mounted) return;
    if (_polling) return;
    _polling = true;
    try {
      final res =
          await ref.read(biddingRepositoryProvider).getStatus(_order.uuid);
      if (!mounted) return;
      final hadMitraLoc = _order.mitraLocation != null;
      setState(() => _order = res.order);
      // First time mitra_location datang → fit bounds setelah frame siap.
      if (!hadMitraLoc &&
          res.order.mitraLocation != null &&
          !_trackingFitDone) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitTrackingBounds());
      }
      // Trigger throttled route recalc kalau mitra_location ada.
      if (res.order.mitraLocation != null) {
        _maybeUpdateRoute();
      }
    } catch (_) {
      // Telan error transient — event/refresh berikutnya yang akan retry.
    } finally {
      _polling = false;
    }
  }

  /// Recalc rute kalau:
  /// - belum pernah dihitung, ATAU
  /// - mitra pindah >= 100m dari posisi route terakhir, ATAU
  /// - sudah >= 20 detik sejak recalc terakhir.
  /// HEMAT OSRM call (public demo punya rate-limit implisit).
  Future<void> _maybeUpdateRoute() async {
    if (_routeFetching) return;
    final loc = _order.mitraLocation;
    if (loc == null) return;
    final mitraNow = LatLng(loc.lat, loc.lng);
    final pelangganPoint = LatLng(_order.lokasiLat, _order.lokasiLng);

    final lastFrom = _lastRouteFrom;
    final lastAt = _lastRouteAt;
    if (lastFrom != null && lastAt != null) {
      final moved = _distance.as(LengthUnit.Meter, lastFrom, mitraNow);
      final elapsed = DateTime.now().difference(lastAt);
      if (moved < _routeRecalcMinMeters &&
          elapsed < _routeRecalcMinInterval) {
        return;
      }
    }

    _routeFetching = true;
    final points = await ref
        .read(routeRepositoryProvider)
        .getRoute(mitraNow, pelangganPoint);
    if (!mounted) {
      _routeFetching = false;
      return;
    }
    setState(() {
      _routePoints = points;
      _lastRouteFrom = mitraNow;
      _lastRouteAt = DateTime.now();
      _routeFetching = false;
    });
    // First time route datang → refit bounds biar seluruh polyline keliatan.
    if (points != null && !_routeFitDone) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitRouteBounds());
    }
  }

  void _fitRouteBounds() {
    if (!mounted) return;
    final points = _routePoints;
    if (points == null || points.isEmpty) return;
    final ctrl = _trackingGmapCtrl;
    if (ctrl == null) return;
    double minLat = points.first.latitude, maxLat = points.first.latitude;
    double minLng = points.first.longitude, maxLng = points.first.longitude;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    ctrl.animateCamera(
      gmaps.CameraUpdate.newLatLngBounds(
        gmaps.LatLngBounds(
          southwest: gmaps.LatLng(minLat, minLng),
          northeast: gmaps.LatLng(maxLat, maxLng),
        ),
        48,
      ),
    );
    _routeFitDone = true;
  }

  void _fitTrackingBounds() {
    if (!mounted) return;
    final loc = _order.mitraLocation;
    if (loc == null) return;
    final ctrl = _trackingGmapCtrl;
    if (ctrl == null) return;
    final sw = gmaps.LatLng(
      loc.lat < _order.lokasiLat ? loc.lat : _order.lokasiLat,
      loc.lng < _order.lokasiLng ? loc.lng : _order.lokasiLng,
    );
    final ne = gmaps.LatLng(
      loc.lat > _order.lokasiLat ? loc.lat : _order.lokasiLat,
      loc.lng > _order.lokasiLng ? loc.lng : _order.lokasiLng,
    );
    ctrl.animateCamera(
      gmaps.CameraUpdate.newLatLngBounds(
        gmaps.LatLngBounds(southwest: sw, northeast: ne),
        72,
      ),
    );
    _trackingFitDone = true;
  }

  Future<void> _submitRating() async {
    if (_submittingRating) return;
    if (_bintang < 1) {
      setState(() => _rateError = 'Pilih bintang dulu.');
      return;
    }
    setState(() {
      _submittingRating = true;
      _rateError = null;
    });
    final komentar = _komentarCtrl.text.trim();
    try {
      await ref.read(biddingRepositoryProvider).rateOrder(
            _order.uuid,
            bintang: _bintang,
            komentar: komentar.isEmpty ? null : komentar,
          );
      if (!mounted) return;
      setState(() {
        _submittingRating = false;
        _thanks = true;
      });
    } on ApiException catch (e) {
      // 422 = sudah pernah rating / validasi gagal. Tampilkan pesan inline,
      // jangan crash.
      if (!mounted) return;
      setState(() {
        _submittingRating = false;
        _rateError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submittingRating = false;
        _rateError = userFriendlyError(e);
      });
    }
  }

  Future<void> _telepon() async {
    final hp = _order.zasha?.hp;
    if (hp == null || hp.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Nomor mitra belum tersedia.'),
      ));
      return;
    }
    final uri = Uri.parse('tel:$hp');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Tidak bisa membuka aplikasi telepon.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_thanks) return _buildThanksView();
    if (_order.status == BiddingOrder.statusSelesai) return _buildRatingView();
    if (_order.isFinal) return _buildClosedView();
    return _buildMatchedView();
  }

  // ── View: order masih sepakat/berjalan — tunggu mitra konfirmasi PIN ──
  // Layout gaya tracking mitra: Google Map full-screen (marker mitra +
  // rute OSRM) di belakang, info order di DraggableScrollableSheet yang
  // bisa digeser naik-turun.
  Widget _buildMatchedView() {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Stack(
        children: [
          // ── Peta full-screen (Google Map, realtime posisi mitra) ──────
          Positioned.fill(child: _buildTrackingMap()),
          // ── Close button overlay (kiri-atas) ──────────────────────────
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 4,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: widget.onClose,
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(
                    Icons.arrow_back,
                    color: AppColors.slate800,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
          // ── Banner "Menunggu mitra berangkat…" (posisi mitra belum ada) ──
          if (_order.mitraLocation == null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 12,
              left: 64,
              right: 64,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.navy,
                      ),
                    ),
                    SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Menunggu mitra berangkat…',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // ── Bottom sheet draggable — info mitra + harga + PIN ─────────
          _buildMatchedSheet(),
        ],
      ),
    );
  }

  // ── Bottom sheet gaya Gojek — isi info matched ─────────────────────────
  Widget _buildMatchedSheet() {
    final mitra = _mitraVm;
    final order = _order;
    return DraggableScrollableSheet(
      initialChildSize: 0.40,
      minChildSize: 0.24,
      maxChildSize: 0.86,
      builder: (context, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          children: [
            // Grabber
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: AppColors.slate200,
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
            const SizedBox(height: 14),
            // Judul — pengganti header navy "Mitra ditemukan!" lama.
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.gold.withValues(alpha: 0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.check,
                    size: 18,
                    color: AppColors.navyDark,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mitra ditemukan!',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1A2240),
                        ),
                      ),
                      SizedBox(height: 1),
                      Text(
                        'Mitra sedang menuju ke kamu',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF4B5680),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Stepper 5-tahap khusus order Jastip — order Umum tidak
            // menampilkan ini sama sekali (tampilan lama tidak berubah).
            if (_order.isJastip) ...[
              _JastipStepper(status: _order.status),
              const SizedBox(height: 14),
            ],
            _buildMitraRow(mitra),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.bgWash,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'HARGA DEAL',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF8892B0),
                            letterSpacing: 0.4,
                          ),
                        ),
                        Text(
                          _formatRp(_hargaDeal),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        'SAMPAI',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF8892B0),
                          letterSpacing: 0.4,
                        ),
                      ),
                      Text(
                        '± ${mitra.eta} menit',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1A2240),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    // Chat in-app (Pusher cloud, terpisah dari Reverb).
                    // order.id wajib > 0; kalau 0 (backend tidak kirim)
                    // tombol disable.
                    onPressed: order.id > 0
                        ? () => context.push(
                              '/orders/${order.id}/chat',
                              extra: {
                                'mitraNama': order.zasha?.nama,
                                'kota': order.zasha?.kotaSnippet,
                                'jarakKm': order.zasha?.jarakKm,
                              },
                            )
                        : null,
                    icon: const Icon(Icons.forum_outlined, size: 16),
                    label: const Text('Chat'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.navy,
                      backgroundColor: AppColors.bgWash,
                      side: const BorderSide(color: AppColors.slate200),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _telepon,
                    icon: const Icon(Icons.call, size: 16),
                    label: const Text('Telepon'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (order.pin != null && order.pin!.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E2),
                  border: Border.all(color: AppColors.gold),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.vpn_key,
                        color: AppColors.navyDark, size: 22),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'PIN KONFIRMASI',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: Color(0xFFA07700),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Sebut ke mitra saat ketemu',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF4B5680),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      order.pin!,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: AppColors.navyDark,
                        letterSpacing: 4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Tracking map (live posisi mitra, Google Map full-screen) ──────────
  // Dua marker: pelanggan (merah, lokasi order), mitra (gold, update
  // realtime via MitraLocationUpdated). Rute OSRM jadi polyline biru;
  // fallback garis lurus putus-putus kalau OSRM belum ada. Padding bottom
  // sinkron initialChildSize sheet (0.40) supaya fit bounds + logo Google
  // render di area peta yang tidak ketutup sheet. Auto-fit bounds satu
  // kali pas mitra_location pertama datang.
  Widget _buildTrackingMap() {
    final mapBottomPad = MediaQuery.of(context).size.height * 0.40;
    final mitraLoc = _order.mitraLocation;
    final pelangganPoint = gmaps.LatLng(_order.lokasiLat, _order.lokasiLng);
    final mitraPoint =
        mitraLoc == null ? null : gmaps.LatLng(mitraLoc.lat, mitraLoc.lng);

    final markers = <gmaps.Marker>{
      // Marker pelanggan (lokasi order).
      gmaps.Marker(
        markerId: const gmaps.MarkerId('pelanggan'),
        position: pelangganPoint,
        icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
          gmaps.BitmapDescriptor.hueRed,
        ),
        infoWindow: const gmaps.InfoWindow(title: 'Lokasi kamu'),
      ),
      // Marker mitra (cuma kalau mitra_location ada).
      if (mitraPoint != null)
        gmaps.Marker(
          markerId: const gmaps.MarkerId('mitra'),
          position: mitraPoint,
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueYellow,
          ),
          anchor: const Offset(0.5, 0.5),
          flat: true,
          infoWindow: gmaps.InfoWindow(title: _mitraVm.nama),
        ),
    };

    final route = _routePoints;
    final polylines = <gmaps.Polyline>{
      // Garis rute OSRM. Kalau ada → polyline biru ngikutin jalan.
      if (route != null && route.length >= 2)
        gmaps.Polyline(
          polylineId: const gmaps.PolylineId('rute'),
          points: [
            for (final p in route) gmaps.LatLng(p.latitude, p.longitude),
          ],
          width: 5,
          color: const Color(0xFF2A6FDB),
          startCap: gmaps.Cap.roundCap,
          endCap: gmaps.Cap.roundCap,
        )
      // Kalau OSRM gagal/null tapi mitra ada → fallback garis lurus
      // putus-putus (low opacity) biar ada hint arah.
      else if (mitraPoint != null)
        gmaps.Polyline(
          polylineId: const gmaps.PolylineId('rute-lurus'),
          points: [mitraPoint, pelangganPoint],
          width: 3,
          color: const Color(0xFF2A6FDB).withValues(alpha: 0.45),
          patterns: [gmaps.PatternItem.dash(24), gmaps.PatternItem.gap(12)],
        ),
    };

    return gmaps.GoogleMap(
      initialCameraPosition: gmaps.CameraPosition(
        target: pelangganPoint,
        zoom: 15,
      ),
      onMapCreated: (c) {
        _trackingGmapCtrl = c;
        // Posisi mitra bisa udah ada sebelum map siap (buka ulang dari
        // riwayat) → langsung fit bounds begitu controller tersedia.
        if (_order.mitraLocation != null && !_trackingFitDone) {
          _fitTrackingBounds();
        }
      },
      padding: EdgeInsets.only(bottom: mapBottomPad),
      markers: markers,
      polylines: polylines,
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
    );
  }

  // ── View: status='selesai' (mitra sudah konfirmasi PIN) — rating mitra ──
  Widget _buildRatingView() {
    final mitra = _mitraVm;
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.navy, AppColors.navyDark],
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(24, 64, 24, 32),
              child: Center(
                child: Column(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.gold.withValues(alpha: 0.4),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.star_rounded,
                        size: 40,
                        color: AppColors.navyDark,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Beri nilai untuk mitra',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Order sudah selesai. Bagaimana pengalamanmu?',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppColors.slate200),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildMitraRow(mitra),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(5, (i) {
                        final idx = i + 1;
                        final filled = idx <= _bintang;
                        return GestureDetector(
                          onTap: _submittingRating
                              ? null
                              : () => setState(() {
                                    _bintang = idx;
                                    _rateError = null;
                                  }),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(
                              filled
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 44,
                              color: filled
                                  ? AppColors.gold
                                  : AppColors.slate200,
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _komentarCtrl,
                      maxLines: 4,
                      maxLength: 500,
                      enabled: !_submittingRating,
                      decoration: InputDecoration(
                        hintText: 'Tulis komentar (opsional)…',
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF8892B0),
                        ),
                        filled: true,
                        fillColor: AppColors.bgWash,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: AppColors.slate200),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: AppColors.slate200),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: AppColors.navy),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                    ),
                    if (_rateError != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _rateError!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _submittingRating ? null : _submitRating,
                        icon: _submittingRating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.navyDark,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 18),
                        label: Text(_submittingRating ? 'Mengirim…' : 'Kirim'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: AppColors.navyDark,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                          elevation: 4,
                          shadowColor: AppColors.gold.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── View: rating sukses ──────────────────────────────────────────────
  Widget _buildThanksView() {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 48,
                  color: AppColors.navyDark,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Terima kasih!',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A2240),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Rating kamu sudah terkirim ke mitra.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF4B5680),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 26),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: widget.onClose,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('Kembali ke Beranda'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── View: status batal / expired — kasih tau, tombol Tutup ──────────
  Widget _buildClosedView() {
    final reason = _order.batalReason;
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cancel_outlined,
                  size: 44,
                  color: AppColors.danger,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Order dibatalkan',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A2240),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                reason?.isNotEmpty == true
                    ? reason!
                    : 'Order tidak dilanjutkan.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF4B5680),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 26),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: widget.onClose,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Avatar circle + nama + rating + kendaraan — dipakai matched & rating view.
  Widget _buildMitraRow(_MatchedMitraVm mitra) {
    return Row(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                mitra.warna,
                mitra.warna.withValues(alpha: 0.85),
              ],
            ),
          ),
          child: Center(
            child: Text(
              mitra.nama.isEmpty ? '?' : mitra.nama[0].toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 22,
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                mitra.nama,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A2240),
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.star,
                      size: 12, color: Color(0xFFD9A400)),
                  const SizedBox(width: 2),
                  Text(
                    '${mitra.rating.toStringAsFixed(1)} · ${mitra.trips} trip',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF4B5680),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${mitra.kendaraan} · ${mitra.plat}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF4B5680),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Helpers di-duplikat dari form_order_screen.dart ──────────────────────
// Sengaja duplikat (BUKAN extract ke shared util) — keep refactor ini sempit.
// SYNC dengan form_order_screen.dart: _formatRp (sekarang line 1432),
// _palette (sekarang static const di _BiddingScreenState ~line 1569).
// Kalau salah satu berubah di file sana, update sini juga.
// TODO(cleanup-terpisah): _formatRp ke-duplikat di 3 tempat lain juga
// (riwayat_screen.dart, order_detail_screen.dart). Worth extract bareng
// di refactor terpisah nanti.

String _formatRp(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return 'Rp ${buf.toString()}';
}

const List<Color> _palette = <Color>[
  Color(0xFF1F8A5B),
  Color(0xFFD45D9C),
  Color(0xFF2A6FDB),
  Color(0xFFE07A2F),
  Color(0xFF8B5CF6),
];

/// Stepper horizontal 5-tahap khusus order Jastip. Dipetakan LANGSUNG dari
/// `order.status` existing (mencari/nego/sepakat/berjalan/selesai) —
/// TIDAK ada sub-status baru. "berjalan" sengaja mewakili gabungan
/// belanja+antar karena backend belum bedakan keduanya.
///
/// Animasi implicit-only (AnimatedContainer + AnimatedSwitcher) — tidak
/// pakai AnimationController supaya ringan, sesuai widget stepper lain
/// di codebase ini (lihat _StatusSteps di app mitra, tracking_screen.dart).
class _JastipStepper extends StatelessWidget {
  final String status;
  const _JastipStepper({required this.status});

  static const _labels = <String>[
    'Mencari Jastip',
    'Nego Ongkir',
    'Sepakat',
    'Proses Belanja & Antar',
    'Selesai',
  ];

  static const _animDuration = Duration(milliseconds: 350);

  int get _activeIdx {
    switch (status) {
      case BiddingOrder.statusMencari:
        return 0;
      case BiddingOrder.statusNego:
        return 1;
      case BiddingOrder.statusSepakat:
        return 2;
      case BiddingOrder.statusBerjalan:
        return 3;
      case BiddingOrder.statusSelesai:
        return 4;
      default:
        // MatchedScreen cuma render widget ini pas status sepakat/berjalan
        // (lihat build()) — fallback ke 'sepakat' aman untuk status tak
        // dikenal (mis. data lama/legacy).
        return 2;
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _activeIdx;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: List.generate(_labels.length * 2 - 1, (i) {
            // Index genap = dot tahap, index ganjil = garis penghubung.
            if (i.isOdd) {
              final segmentIdx = i ~/ 2;
              final filled = segmentIdx < active;
              return Expanded(
                child: AnimatedContainer(
                  duration: _animDuration,
                  curve: Curves.easeInOut,
                  height: 3,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: filled ? AppColors.gold : AppColors.slate200,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }
            final stepIdx = i ~/ 2;
            final done = stepIdx < active;
            final isActive = stepIdx == active;
            return AnimatedContainer(
              duration: _animDuration,
              curve: Curves.easeInOut,
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: (done || isActive) ? AppColors.gold : AppColors.slate200,
                border: isActive
                    ? Border.all(color: AppColors.navy, width: 2)
                    : null,
              ),
              child: done
                  ? const Icon(Icons.check, size: 13, color: AppColors.navyDark)
                  : Text(
                      '${stepIdx + 1}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color:
                            isActive ? AppColors.navyDark : AppColors.slate400,
                      ),
                    ),
            );
          }),
        ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: _animDuration,
          child: Text(
            'Tahap ${active + 1}/5 — ${_labels[active]}',
            key: ValueKey(active),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ),
      ],
    );
  }
}
