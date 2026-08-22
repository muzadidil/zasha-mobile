// Iterasi 6 — konten matched/PIN/rating/closed/thanks, diekstrak dari
// MatchedScreen (matched_screen.dart) supaya bisa dipasang sebagai isi
// sheet step "matched" di OrderFlowScreen. matched_screen.dart TIDAK
// diubah — tetap berjalan apa adanya (post flow + riwayat path).
//
// TANPA GoogleMap, TANPA Scaffold — sama disiplin dengan iterasi 5.
// _buildTrackingMap() TIDAK disalin; yang dipindah cuma LOGIC penghitungan
// polyline OSRM (rute biru / fallback garis putus-putus), hasilnya
// di-expose ke parent lewat onPolylinesUpdated supaya OrderFlowMap (host)
// yang render. Posisi mitra juga di-expose lewat onMitraLocationUpdated.
// Fit-bounds camera (_fitTrackingBounds/_fitRouteBounds di sumber asli)
// TIDAK dipindah — itu manipulasi GoogleMapController, tanggung jawab host.
//
// Banner "Menunggu mitra berangkat…" (Positioned overlay di atas peta di
// sumber asli) juga TIDAK dipindah — host bisa render sendiri berdasarkan
// onMitraLocationUpdated(null).
//
// PIN di sisi pelanggan hanya DITAMPILKAN (mitra yang input di app-nya) —
// tidak ada logic confirm PIN untuk dipindah, cukup blok display.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart';
// `show` WAJIB — zasha_core juga mengekspor AppColors (palet GELAP) yang
// akan bentrok/menimpa AppColors milik zasha_mobile (palet TERANG).
import 'package:zasha_core/zasha_core.dart' show QuickReplyChips, QuickReview;
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/config/polling_config.dart';
import '../../../../core/errors/api_exception.dart';
import '../../../../core/errors/user_friendly_error.dart';
import '../../../../core/realtime/pusher_service.dart';
import '../../../../theme/colors.dart';
import '../../akun/data/places_repository.dart' show placesRepositoryProvider;
import '../data/bidding_repository.dart';
import '../data/route_repository.dart';
import '../domain/bidding_order.dart';
import 'order_stepper.dart';

class OrderMatchedContent extends ConsumerStatefulWidget {
  final BiddingOrder initialOrder;
  final ScrollController scrollController;
  final VoidCallback onClose;
  final ValueChanged<BiddingOrder> onOrderUpdated;
  final ValueChanged<List<gmaps.Polyline>> onPolylinesUpdated;
  final ValueChanged<gmaps.LatLng?> onMitraLocationUpdated;

  /// Host SUDAH punya polyline rute untuk order ini (digambar sejak step
  /// form). Kalau true, widget ini TIDAK BOLEH menghitung/mengirim rute apa
  /// pun — rute yang dilihat pelanggan wajib sama persis dari awal sampai
  /// order selesai. Hanya false pada kasus resume order aktif yang tidak
  /// pernah melewati step form (host belum punya rute sama sekali).
  final bool hostSudahPunyaRute;

  const OrderMatchedContent({
    super.key,
    required this.initialOrder,
    required this.scrollController,
    required this.onClose,
    required this.onOrderUpdated,
    required this.onPolylinesUpdated,
    required this.onMitraLocationUpdated,
    this.hostSudahPunyaRute = false,
  });

  @override
  ConsumerState<OrderMatchedContent> createState() =>
      _OrderMatchedContentState();
}

/// Mitra view model — duplikasi dari matched_screen.dart (class asli
/// private, tidak bisa diimpor lintas file). Sentinel kendaraan/plat/eta
/// dipertahankan (dipakai render _buildMitraRow + label ETA).
class _MatchedMitraVm {
  final String nama;
  final double rating;
  final int trips;
  final Color warna;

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

class _OrderMatchedContentState extends ConsumerState<OrderMatchedContent>
    with WidgetsBindingObserver {
  late BiddingOrder _order = widget.initialOrder;
  bool _appInForeground = true;

  StreamSubscription<OrderRealtimeEvent>? _rtSub;
  bool _polling = false;

  // Rating state
  int _bintang = 0;
  final TextEditingController _komentarCtrl = TextEditingController();
  bool _submittingRating = false;
  bool _thanks = false;
  String? _rateError;

  /// Ulasan cepat yang sedang dipilih (mode radio, lihat QuickReplyChips
  /// di zasha_core). Isinya ikut ditulis ke _komentarCtrl supaya TIDAK
  /// perlu kolom baru di backend — tetap satu string `komentar`.
  String? _ulasanCepat;

  /// Tap chip: isi/kosongkan kolom komentar. Teks yang diketik user secara
  /// manual TIDAK ditimpa diam-diam — chip cuma menambah di baris atas.
  void _pilihUlasanCepat(String? teks) {
    final manual = _komentarCtrl.text.trim() == (_ulasanCepat ?? '')
        ? ''
        : _komentarCtrl.text.trim();

    setState(() {
      _ulasanCepat = teks;
      _rateError = null;
      _komentarCtrl.text = [?teks, if (manual.isNotEmpty) manual].join('\n');
      _komentarCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: _komentarCtrl.text.length),
      );
    });
  }

  // Rincian item pickup (case-32) — id item yang sedang diproses "Tolak"
  // (null = tidak ada yang sedang submit). Dipakai disable tombol item itu
  // saja, bukan seluruh sheet.
  int? _tolakSubmittingItemId;

  // ── Rute OSRM — logic throttle identik sumber asli. Hasil polyline
  // di-push ke parent (onPolylinesUpdated), TIDAK dirender di sini. ──────
  List<LatLng>? _routePoints;
  LatLng? _lastRouteFrom;
  DateTime? _lastRouteAt;
  bool _routeFetching = false;
  static const double _routeRecalcMinMeters = 100;
  static const Duration _routeRecalcMinInterval = Duration(seconds: 20);
  static const Distance _distance = Distance();

  // ── Rute titik-lokasi (jemput↔kedua) — kategori tipe_lokasi (ojek/
  // jastip/kurir). Titik IMMUTABLE sepanjang order (beda dari rute mitra→
  // pelanggan di atas yang bergerak live) — cukup fetch SEKALI per order,
  // tidak perlu re-fetch tiap update GPS mitra.
  List<gmaps.LatLng> _titikRoutePoints = const [];
  bool _titikRouteFetched = false;

  _MatchedMitraVm get _mitraVm => _MatchedMitraVm.fromOrder(_order);

  int get _hargaDeal => _order.hargaSepakat ?? _order.hargaAjuan;

  Timer? _fallbackPoll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    if (_order.mitraLocation != null) {
      _pushMitraLocation();
      _maybeUpdateRoute();
    }
    _maybeFetchTitikRoute();
  }

  /// Dua koordinat dianggap titik yang sama kalau selisihnya < ~1 meter —
  /// dipakai membuang waypoint yang duplikat dengan origin rute.
  static bool _titikSama(double aLat, double aLng, double bLat, double bLng) =>
      (aLat - bLat).abs() < 0.00001 && (aLng - bLng).abs() < 0.00001;

  /// Fetch rute jemput↔kedua SEKALI (titik immutable, tidak perlu re-fetch
  /// tiap update GPS mitra — beda dari _maybeUpdateRoute di atas).
  Future<void> _maybeFetchTitikRoute() async {
    if (_titikRouteFetched) return;
    // Host sudah pegang rute hasil step form — JANGAN hitung ulang. Fetch
    // ulang (walau ke API yang sama) bisa menghasilkan geometri sedikit
    // berbeda dan memicu peta redraw; selain itu buang kuota Directions.
    if (widget.hostSudahPunyaRute) return;
    final titik = _order.titikLokasi;
    if (titik == null) return;
    _titikRouteFetched = true;
    // Waypoint titik jemput TAMBAHAN (jastip multi-lokasi). Tanpa ini rute
    // yang digambar cuma jemput→antar langsung, sehingga BENTUKNYA beda dari
    // rute yang sudah dilihat pelanggan di step form — form mengirim
    // _extraPickups sebagai waypoints (lihat
    // OrderFormContent._maybeUpdateRoutePolyline). Titik yang koordinatnya
    // sama dengan origin di-skip supaya tidak jadi stop ganda.
    final pickups = [...?_order.pickups]
      ..sort((a, b) => a.urutan.compareTo(b.urutan));
    final waypoints = <gmaps.LatLng>[
      for (final p in pickups)
        if (!_titikSama(p.lat, p.lng, titik.jemput.lat, titik.jemput.lng))
          gmaps.LatLng(p.lat, p.lng),
    ];
    final points = await ref
        .read(placesRepositoryProvider)
        .directions(
          originLat: titik.jemput.lat,
          originLng: titik.jemput.lng,
          destLat: titik.kedua.lat,
          destLng: titik.kedua.lng,
          waypoints: waypoints.isEmpty ? null : waypoints,
        );
    if (!mounted || points.length < 2) return;
    setState(() => _titikRoutePoints = points);
    _pushPolylines();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final inForeground = state == AppLifecycleState.resumed;
    if (_appInForeground != inForeground) {
      _appInForeground = inForeground;
      if (inForeground && !_order.isFinal) _poll();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fallbackPoll?.cancel();
    _komentarCtrl.dispose();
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
    if (!_order.isFinal) _poll();
  }

  void _onRealtimeEvent(OrderRealtimeEvent event) {
    if (!mounted) return;
    switch (event) {
      case MitraLocationUpdatedEvent(
        lat: final lat,
        lng: final lng,
        updatedAt: final ts,
      ):
        setState(() {
          _order = _order.copyWith(
            mitraLocation: MitraLocation(lat: lat, lng: lng, updatedAt: ts),
          );
        });
        _pushMitraLocation();
        _maybeUpdateRoute();
      case OrderStatusChangedEvent() ||
          OrderBerjalanEvent() ||
          OrderSepakatEvent():
        _poll();
      case MitraMenujuLokasiEvent():
        // Case 15 — checkpoint on-demand. Host ini (dipakai OrderFlowScreen,
        // bottom-sheet order aktif) belum punya wiring camera-move dedicated
        // seperti matched_screen.dart (jalur push/riwayat, lihat
        // _onMenujuLokasi di sana) — scope case 15 sengaja dibatasi ke jalur
        // itu dulu. Minimal di sini: refetch supaya state tetap sinkron,
        // TIDAK crash/ignore diam-diam.
        _poll();
      case TawaranMasukEvent():
        // Tidak relevan pasca-sepakat — ignore.
        break;
      case RincianItemDikoreksiEvent():
        // Koreksi harga item pickup jastip multi-lokasi. Host ini (dipakai
        // OrderFlowScreen step "matched") belum punya UI banner dedicated
        // untuk event ini — display detail (banner mencolok + kunci item)
        // ada di matched_screen.dart (jalur push/riwayat). Minimal di sini:
        // refetch /status supaya `order.pickups[].items[].status` tetap
        // sinkron sehingga `onOrderUpdated` meneruskan state terbaru ke
        // host, TIDAK crash/ignore diam-diam.
        _poll();
      case RincianItemKatalogDikoreksiEvent():
        // Case-19, versi KATALOG. Sama seperti RincianItemDikoreksiEvent di
        // atas — host ini belum punya banner dedicated (ada di
        // jastip_order_screen.dart), minimal refetch biar state tetap
        // sinkron.
        _poll();
    }
  }

  Future<void> _poll() async {
    if (!mounted) return;
    if (_polling) return;
    _polling = true;
    try {
      final res = await ref
          .read(biddingRepositoryProvider)
          .getStatus(_order.uuid);
      if (!mounted) return;
      setState(() => _order = res.order);
      widget.onOrderUpdated(_order);
      if (res.order.mitraLocation != null) {
        _pushMitraLocation();
        _maybeUpdateRoute();
      }
    } catch (_) {
      // Telan error transient — event/refresh berikutnya yang akan retry.
    } finally {
      _polling = false;
    }
  }

  void _pushMitraLocation() {
    final loc = _order.mitraLocation;
    widget.onMitraLocationUpdated(
      loc == null ? null : gmaps.LatLng(loc.lat, loc.lng),
    );
  }

  /// Logic throttle identik sumber asli (_maybeUpdateRoute di
  /// matched_screen.dart). Setelah route ke-update, hitung set polyline
  /// (rute OSRM biru ATAU fallback garis lurus putus-putus — disalin dari
  /// _buildTrackingMap baris 856-879) lalu push ke parent.
  Future<void> _maybeUpdateRoute() async {
    if (_routeFetching) return;
    // Kategori 3-titik (jastip/ojek/kurir): rute yang ditampilkan tetap
    // jemput→tujuan (akurat, Google Directions — sama persis dengan yang
    // sudah tampil sejak step form), BUKAN rute mitra→pelanggan. Skip fetch
    // OSRM di sini: hemat panggilan API sekaligus menjaga tampilan peta
    // tidak berubah begitu tawaran mitra diterima.
    if (_order.titikLokasi != null) return;
    final loc = _order.mitraLocation;
    if (loc == null) return;
    final mitraNow = LatLng(loc.lat, loc.lng);
    final pelangganPoint = LatLng(_order.lokasiLat, _order.lokasiLng);

    final lastFrom = _lastRouteFrom;
    final lastAt = _lastRouteAt;
    if (lastFrom != null && lastAt != null) {
      final moved = _distance.as(LengthUnit.Meter, lastFrom, mitraNow);
      final elapsed = DateTime.now().difference(lastAt);
      if (moved < _routeRecalcMinMeters && elapsed < _routeRecalcMinInterval) {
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
    _pushPolylines();
  }

  void _pushPolylines() {
    final loc = _order.mitraLocation;
    final pelangganPoint = gmaps.LatLng(_order.lokasiLat, _order.lokasiLng);
    final mitraPoint = loc == null ? null : gmaps.LatLng(loc.lat, loc.lng);
    final route = _routePoints;

    // Tidak ada data baru/valid sama sekali — skip callback, biar polylines
    // yang sudah ada di parent/host TETAP DIPAKAI (jangan pernah ditimpa
    // list kosong, hemat re-fetch API).
    if (route == null && mitraPoint == null && _titikRoutePoints.isEmpty) {
      return;
    }

    // Order jastip/ojek (punya titikLokasi) tapi rute jemput↔tujuan belum
    // selesai di-fetch (_maybeFetchTitikRoute async, race dengan
    // _maybeUpdateRoute) — jangan push dulu. Tanpa guard ini, panggilan
    // pertama yang selesai (biasanya rute mitra→pelanggan lebih cepat
    // karena OSRM) menimpa _polylines host dengan set yang BELUM lengkap,
    // sehingga garis jemput→tujuan sempat hilang sesaat sampai fetch titik
    // route menyusul. Skip di sini, biar polylines lama (dari form) tetap
    // dipakai host sampai kedua rute siap sekaligus.
    if (_order.titikLokasi != null && _titikRoutePoints.isEmpty) {
      return;
    }

    final polylines = <gmaps.Polyline>[
      // Rute mitra→pelanggan — HANYA untuk kategori biasa (titikLokasi null).
      // Untuk jastip/ojek/kurir garis ini sengaja TIDAK digambar: posisi mitra
      // bisa jauh (beda kota), sehingga garisnya memanjang keluar area order
      // dan memaksa fitBounds zoom-out drastis — rute jemput→tujuan yang
      // relevan jadi ikut mengecil/tak terbaca. Posisi mitra tetap terlihat
      // lewat marker kuning yang bergerak (lihat _pushMitraLocation).
      if (_order.titikLokasi == null) ...[
        if (route != null && route.length >= 2)
          gmaps.Polyline(
            polylineId: const gmaps.PolylineId('rute'),
            points: [
              for (final p in route) gmaps.LatLng(p.latitude, p.longitude),
            ],
            width: 5,
            color: AppColors.navy,
            startCap: gmaps.Cap.roundCap,
            endCap: gmaps.Cap.roundCap,
          )
        else if (mitraPoint != null)
          gmaps.Polyline(
            polylineId: const gmaps.PolylineId('rute-lurus'),
            points: [mitraPoint, pelangganPoint],
            width: 3,
            color: AppColors.navy.withValues(alpha: 0.45),
            patterns: [gmaps.PatternItem.dash(24), gmaps.PatternItem.gap(12)],
          ),
      ],
      // Rute titik-lokasi jemput↔kedua (ojek/jastip/kurir) — IMMUTABLE,
      // terpisah dari rute mitra→pelanggan di atas yang bergerak live.
      // Warna & tebal WAJIB sama persis dengan polyline form
      // ('form-jemput-tujuan' di OrderFormContent: width 5, Colors.black) —
      // rute ini menggambar titik yang sama dengan yang sudah pelanggan
      // lihat sebelum tawaran diterima, jadi tampilannya tidak boleh
      // berubah (dulu navy → terlihat seperti garis lain).
      if (_titikRoutePoints.length >= 2)
        gmaps.Polyline(
          polylineId: const gmaps.PolylineId('rute-titik-lokasi'),
          points: _titikRoutePoints,
          width: 5,
          color: Colors.black,
          startCap: gmaps.Cap.roundCap,
          endCap: gmaps.Cap.roundCap,
        ),
    ];
    widget.onPolylinesUpdated(polylines);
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
      await ref
          .read(biddingRepositoryProvider)
          .rateOrder(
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor mitra belum tersedia.')),
      );
      return;
    }
    final uri = Uri.parse('tel:$hp');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak bisa membuka aplikasi telepon.')),
      );
    }
  }

  /// Tolak koreksi harga 1 item (case-32) — mirror pola `_kunciPickupItem`
  /// di matched_screen.dart (jalur legacy): 422 "sudah final" ditangani
  /// sebagai sukses-diam (race auto-accept timeout vs tap pelanggan).
  Future<void> _tolakPickupItem(int itemId) async {
    if (_tolakSubmittingItemId != null) return;
    setState(() => _tolakSubmittingItemId = itemId);
    try {
      final updated = await ref
          .read(biddingRepositoryProvider)
          .tolakPickupItem(_order.uuid, itemId);
      if (!mounted) return;
      setState(() {
        _order = updated;
        _tolakSubmittingItemId = null;
      });
      widget.onOrderUpdated(_order);
    } on ApiException catch (e) {
      if (!mounted) return;
      final alreadyFinal = e.statusCode == 422;
      setState(() => _tolakSubmittingItemId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            alreadyFinal
                ? 'Item ini sudah final (mungkin waktu 60 detik sudah habis).'
                : e.message,
          ),
          backgroundColor: alreadyFinal ? AppColors.navy : AppColors.danger,
        ),
      );
      if (alreadyFinal) _poll();
    } catch (e) {
      if (!mounted) return;
      setState(() => _tolakSubmittingItemId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFriendlyError(e)),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_thanks) return _buildThanksContent();
    if (_order.status == BiddingOrder.statusSelesai) {
      return _buildRatingContent();
    }
    if (_order.isFinal) return _buildClosedContent();
    return _buildMatchedSheetContent();
  }

  // ── Konten sheet matched — isi ListView disalin persis dari
  // _buildMatchedSheet() (matched_screen.dart:575-812), tanpa
  // DraggableScrollableSheet + Container pembungkus (host yang sediakan).
  Widget _buildMatchedSheetContent() {
    final mitra = _mitraVm;
    final order = _order;
    return ListView(
      controller: widget.scrollController,
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        // Grabber — abu-abu (background sheet di sini putih/bgWash, bukan
        // navy; putih semi-transparan tidak kontras).
        Center(
          child: Container(
            width: 44,
            height: 4.5,
            margin: const EdgeInsets.only(top: 10, bottom: 14),
            decoration: BoxDecoration(
              color: AppColors.slate200,
              borderRadius: BorderRadius.circular(100),
            ),
          ),
        ),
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
                    style: TextStyle(fontSize: 11, color: Color(0xFF4B5680)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        OrderStepper(
          status: _order.status,
          kategoriNama: _order.kategori.nama,
          pickups: _order.pickups,
        ),
        const SizedBox(height: 14),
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
                // Chat in-app tetap full-screen route push (di atas sheet),
                // BUKAN callback — sesuai keputusan iterasi 6.
                // order.id wajib > 0; kalau 0 (backend tidak kirim) disable.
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
        if (order.pickups != null && order.pickups!.isNotEmpty) ...[
          const SizedBox(height: 14),
          _buildRincianItemSection(order.pickups!),
        ],
        if (_pinCardValue(order) != null) ...[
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
                const Icon(Icons.vpn_key, color: AppColors.navyDark, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'PIN KONFIRMASI',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: Color(0xFFA07700),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        // Jastip multi-lokasi (>1 pickup) & order sudah
                        // berjalan → ini PIN HANDOVER (kolom `pin_handover`,
                        // TERPISAH dari `pin` pertama) — TAMPILAN SAJA,
                        // dicocokkan lisan oleh mitra, tidak divalidasi
                        // backend. Beda konteks dari PIN pertama
                        // (sepakat→berjalan, tervalidasi).
                        _isHandoverPinContext(order)
                            ? 'Sebutkan PIN ini ke mitra saat barang diserahkan'
                            : 'Sebut ke mitra saat ketemu',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF4B5680),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  _pinCardValue(order)!,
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
    );
  }

  // ── Rincian item per lokasi pickup (case-32) — widget PERMANEN (bukan
  // cuma banner reaktif-saat-event seperti _buildKoreksiBanner legacy di
  // matched_screen.dart). Render semua item, dikelompokkan per titik
  // pickup sesuai `urutan`. TIDAK ADA countdown ditampilkan sama sekali
  // (auto-accept 60 detik backend tetap jalan diam-diam) — begitu
  // pelanggan buka layar ini, mereka sudah "menyentuh" order, tekanan
  // visual countdown tidak relevan lagi (keputusan eksplisit user). ──────
  Widget _buildRincianItemSection(List<PickupPoint> pickups) {
    final sorted = [...pickups]..sort((a, b) => a.urutan.compareTo(b.urutan));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.slate200),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Rincian Item',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1A2240),
            ),
          ),
          for (final p in sorted)
            if (p.items.isNotEmpty) ...[
              const SizedBox(height: 10),
              if (sorted.length > 1) ...[
                Text(
                  p.alamat,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4B5680),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              for (final item in [
                ...p.items,
              ]..sort((a, b) => a.urutan.compareTo(b.urutan)))
                _buildPickupItemRow(item, p.alamat),
            ],
        ],
      ),
    );
  }

  Widget _buildPickupItemRow(PickupItem item, String lokasiNama) {
    final ditolak = item.status == 'ditolak';
    final dikunci = item.status == 'dikunci';
    final pending = item.status == 'pending';
    final submitting = _tolakSubmittingItemId == item.id;

    final textStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: ditolak ? const Color(0xFF8892B0) : const Color(0xFF1A2240),
      decoration: ditolak ? TextDecoration.lineThrough : null,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Text('${item.namaItem} ×${item.qty}', style: textStyle),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  _formatRp(item.subtotal),
                  textAlign: TextAlign.right,
                  style: textStyle,
                ),
              ),
            ],
          ),
          if (pending) ...[
            const SizedBox(height: 4),
            Text(
              'Harga baru dari mitra: ${_formatRp(item.hargaSatuan)}/item',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.danger,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Tolak jika perubahan harga tidak sesuai dengan kamu',
              style: TextStyle(fontSize: 11, color: Color(0xFF4B5680)),
            ),
            const Text(
              'Abaikan jika kamu setuju',
              style: TextStyle(fontSize: 11, color: Color(0xFF4B5680)),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 32,
              child: OutlinedButton(
                onPressed: submitting ? null : () => _tolakPickupItem(item.id),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: submitting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.danger,
                        ),
                      )
                    : const Text(
                        'Tolak',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
          if (dikunci) ...[
            const SizedBox(height: 2),
            const Text(
              'Harga final',
              style: TextStyle(fontSize: 11, color: Color(0xFF4B5680)),
            ),
          ],
          if (ditolak) ...[
            const SizedBox(height: 2),
            const Text(
              'Ditolak — tidak dihitung ke total',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Rating (status='selesai') — disalin dari _buildRatingView() tanpa
  // Scaffold; SingleChildScrollView pakai scrollController sheet. ────────
  Widget _buildRatingContent() {
    final mitra = _mitraVm;
    return SingleChildScrollView(
      controller: widget.scrollController,
      physics: const ClampingScrollPhysics(),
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
                top: Radius.circular(20),
                bottom: Radius.circular(28),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            child: Column(
              children: [
                // Grabber — putih semi-transparan, di dalam area navy
                // (kontras). Beda dari 3 view lain (background putih/
                // bgWash) yang grabber-nya abu-abu.
                Center(
                  child: Container(
                    width: 44,
                    height: 4.5,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white54,
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
                Center(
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
              ],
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
                        // Ganti bintang → daftar ulasan cepat ikut berubah,
                        // jadi pilihan lama dibatalkan (bisa jadi sudah tidak
                        // ada di daftar baru).
                        onTap: _submittingRating
                            ? null
                            : () {
                                setState(() {
                                  _bintang = idx;
                                  _rateError = null;
                                });
                                _pilihUlasanCepat(null);
                              },
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            filled
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 44,
                            color: filled ? AppColors.gold : AppColors.slate200,
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 14),
                  QuickReplyChips(
                    options: QuickReview.untukMitra(_bintang),
                    selected: _ulasanCepat,
                    enabled: !_submittingRating,
                    onSelected: _pilihUlasanCepat,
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
                        borderSide: const BorderSide(color: AppColors.slate200),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.slate200),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.navy),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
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
    );
  }

  // ── Thanks (rating terkirim) — dari _buildThanksView() tanpa Scaffold ──
  Widget _buildThanksContent() {
    return SingleChildScrollView(
      controller: widget.scrollController,
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Grabber — abu-abu (background putih/bgWash di sini).
          Center(
            child: Container(
              width: 44,
              height: 4.5,
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: AppColors.slate200,
                borderRadius: BorderRadius.circular(100),
              ),
            ),
          ),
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
    );
  }

  // ── Closed (batal/expired) — dari _buildClosedView() tanpa Scaffold ────
  Widget _buildClosedContent() {
    final reason = _order.batalReason;
    return SingleChildScrollView(
      controller: widget.scrollController,
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Grabber — abu-abu (background putih/bgWash di sini).
          Center(
            child: Container(
              width: 44,
              height: 4.5,
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: AppColors.slate200,
                borderRadius: BorderRadius.circular(100),
              ),
            ),
          ),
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
            reason?.isNotEmpty == true ? reason! : 'Order tidak dilanjutkan.',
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
    );
  }

  // Avatar circle + nama + rating + kendaraan — dipakai matched & rating.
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
              colors: [mitra.warna, mitra.warna.withValues(alpha: 0.85)],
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
                  const Icon(Icons.star, size: 12, color: Color(0xFFD9A400)),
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
                style: const TextStyle(fontSize: 12, color: Color(0xFF4B5680)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Helpers — duplikasi dari matched_screen.dart (top-level private di
// file asal, tidak bisa diimpor lintas file). SYNC manual kalau berubah. ──

/// True kalau kartu PIN sedang menampilkan PIN HANDOVER (kolom
/// `pin_handover`, 4-digit, tampilan-saja) — bukan PIN pertama (`pin`,
/// 6-digit, tervalidasi). Konteks: Jastip multi-lokasi (>1 titik pickup)
/// yang sudah `berjalan` (PIN pertama sudah confirmed sebelumnya).
bool _isHandoverPinContext(BiddingOrder order) =>
    (order.pickups?.length ?? 0) > 1 && order.isBerjalan;

/// Nilai PIN yang ditampilkan di kartu — pilih sumber sesuai konteks
/// (lihat [_isHandoverPinContext]). Return null kalau tidak ada PIN yang
/// relevan ditampilkan sama sekali (mis. order berjalan tapi
/// `pin_handover` belum di-generate backend — mitra belum check-in semua
/// titik).
String? _pinCardValue(BiddingOrder order) {
  if (_isHandoverPinContext(order)) {
    final h = order.pinHandover;
    return (h != null && h.isNotEmpty) ? h : null;
  }
  final p = order.pin;
  return (p != null && p.isNotEmpty) ? p : null;
}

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
