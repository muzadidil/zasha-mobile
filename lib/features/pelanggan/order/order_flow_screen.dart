// Iterasi 3 (host) + Iterasi 7 (wiring) — OrderFlowScreen: 1 Scaffold,
// 1 OrderFlowMap di belakang, 1 DraggableScrollableSheet di depan yang
// isinya berganti per OrderFlowStep:
//   form              → OrderFormContent   (iterasi 4)
//   searching/offers  → OrderBiddingContent (iterasi 5)
//   matched/pin/rating/closed → OrderMatchedContent (iterasi 6, switch
//                       internal per status di dalamnya)
//
// BELUM di-route (app_router.dart tidak disentuh) — layar lama
// form_order_screen.dart / matched_screen.dart tetap jalur produksi.
//
// Yang BELUM dikerjakan di iterasi ini (TODO iterasi berikutnya):
//   - Animasi zoom-out radar via _mapController (dulu _zoomOutTimer di
//     _BiddingScreen) — peta radar saat ini statis di zoom awal.
//   - fitBounds tracking/route via _mapController saat mitra bergerak.
//   - Sinkronisasi koordinat GPS form → peta host (form resolve GPS
//     internal, peta host masih pakai fallback Gresik sampai order dibuat).

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import '../../../theme/colors.dart';
import '../dashboard/categories.dart';
import 'data/bidding_repository.dart';
import 'domain/bidding_order.dart';
import 'state/order_flow_notifier.dart';
import 'widgets/order_bidding_content.dart';
import 'widgets/order_flow_map.dart';
import 'widgets/order_form_content.dart';
import 'widgets/order_matched_content.dart';

class OrderFlowScreen extends ConsumerStatefulWidget {
  final String? initialKategoriId;

  /// Order SPESIFIK untuk langsung di-resume — dipakai saat screen dibuka
  /// dari Riwayat (route `/orders/matched`, status selesai/perlu rating).
  /// Kalau di-set, `_checkActiveOrder()` (auto-detect "order aktif TERBARU
  /// milik pelanggan", dipakai saat masuk lewat `/form`) DI-SKIP total —
  /// screen langsung resume ke order ini APA PUN statusnya (selesai/batal/
  /// expired ikut termuat lewat `resumeFromOrder`, sama seperti order
  /// aktif). Null = perilaku lama.
  final BiddingOrder? initialOrder;

  const OrderFlowScreen({
    super.key,
    this.initialKategoriId,
    this.initialOrder,
  });

  @override
  ConsumerState<OrderFlowScreen> createState() => _OrderFlowScreenState();
}

class _OrderFlowScreenState extends ConsumerState<OrderFlowScreen> {
  // Fallback terakhir kalau GPS gagal total (permission ditolak/timeout) —
  // area operasi Zasha (Jember), bukan Gresik lagi.
  static const double _defaultLat = -8.1845;
  static const double _defaultLng = 113.6681;

  // Sinkron dengan konstanta di OrderFormContent. Step kenaikan/penurunan
  // budget saat mitra tawar + step staging di bidding. PERUBAHAN: 5000→1000
  // (Batch 8) untuk granularitas lebih halus di layar bidding.
  static const int _budgetStep = 1000;
  static const int _budgetFloor = 10000;

  // Disimpan untuk iterasi berikutnya (animateCamera zoom-out radar,
  // fitBounds tracking — dipanggil parent, bukan OrderFlowMap sendiri,
  // lihat keputusan desain iterasi 2). Belum ada consumer di iterasi ini.
  // ignore: unused_field
  gmaps.GoogleMapController? _mapController;

  // Kategori terpilih dari form — dibutuhkan OrderBiddingContent (icon+nama
  // header, hargaMinimum). Tetap state host, TIDAK masuk notifier (objek UI
  // dashboard, bukan domain order).
  Kategori? _kategori;

  // Estimasi ongkir (dari OrderFormContent.onOrderCreated) — kalau ada,
  // dipakai sebagai lantai tawaran OrderBiddingContent MENGGANTIKAN
  // _kategori.hargaMinimum statis (kategori tipeLokasi != null: ojek/
  // jastip/kurir). Null = kategori tanpa estimasi aktif, fallback ke
  // hargaMinimum seperti sebelumnya.
  int? _estimasiMinimum;

  // Data peta yang di-feed dari OrderMatchedContent (dia yang pegang logic
  // OSRM + Pusher lokasi mitra; host cuma render lewat OrderFlowMap).
  List<gmaps.Polyline> _polylines = const [];
  gmaps.LatLng? _mitraLocation;

  // fitBounds sekali per order saat rute pertama kali muncul — supaya
  // pelanggan langsung lihat rute utuh (jemput↔tujuan / mitra↔pelanggan)
  // tanpa perlu zoom out manual. Sekali saja: setelah itu user bebas
  // pan/zoom sendiri (step matched/pin gesturesEnabled=true), tidak
  // dipaksa re-fit tiap update lokasi mitra live.
  String? _boundsFitOrderUuid;

  // Bug fix (step form): koordinat GPS asli, di-feed dari OrderFormContent
  // begitu _resolveLatLng() selesai. Null selama belum resolve — peta
  // pakai fallback Gresik sampai callback pertama datang.
  double? _gpsLat;
  double? _gpsLng;

  // ── Radar zoom-out (step searching) — SALINAN PERSIS logic dari
  // _BiddingScreenState di form_order_screen.dart (baris ~1717-1800).
  // Dulu peta+timer ini milik _BiddingScreen sendiri; sekarang peta ada di
  // host (OrderFlowMap via _mapController), jadi timer-nya juga pindah ke
  // sini — start saat step masuk searching/offers, stop saat keluar.
  Timer? _zoomOutTimer;
  static const double _radarStartZoom = 17;
  static const double _radarMinZoom = 12;
  static const double _radarZoomStep = 0.5;
  static const Duration _radarZoomInterval = Duration(seconds: 5);
  static const Duration _radarZoomAnimDuration = Duration(milliseconds: 1800);
  double _radarZoom = _radarStartZoom;
  bool _zoomAnimating = false;

  // Step terakhir yang sudah diproses _syncZoomTimerForStep — supaya start/
  // stop timer cuma dievaluasi saat step BERUBAH, bukan tiap build().
  OrderFlowStep? _zoomTimerStep;

  // Redirect "halaman aktif → papan": saat layar dibuka, cek dulu apakah
  // pelanggan masih punya order aktif (mencari/nego/sepakat/berjalan).
  // Kalau ada → resume flow di step yang sesuai, bukan form kosong yang
  // ujungnya ditolak backend ("Selesaikan dulu order yang masih jalan").
  // true selama pengecekan — sheet step form menampilkan loading dulu
  // supaya form tidak sempat muncul lalu tiba-tiba berganti step.
  bool _checkingActive = true;

  // Reset sheet ke initialChildSize tiap kali step berganti — tanpa ini,
  // sheet tetap di posisi drag terakhir user (mis. di-geser ke minChildSize
  // 0.15 saat lihat radar/offers), sehingga konten step baru (mis. "Mitra
  // ditemukan!" setelah accept offer) render tapi nyaris tidak terlihat,
  // kepotong di tepi sheet — gejalanya mirip "blank" walau sebenarnya ada
  // isinya.
  final _sheetController = DraggableScrollableController();
  OrderFlowStep? _lastSheetStep;

  @override
  void initState() {
    super.initState();
    // Bug fix: peta dulu selalu mulai di fallback (Gresik/Jember) sampai
    // user tap tombol My Location manual. Sekarang auto-fetch sekali saat
    // layar dibuka — one-shot (getCurrentPosition), BUKAN stream/listener
    // realtime. _goToMyLocation() sendiri sudah aman dipanggil di sini:
    // _mapController masih null (GoogleMap belum di-onMapCreated), jadi
    // animateCamera di dalamnya no-op — tapi setState(_gpsLat/_gpsLng)
    // tetap kepakai karena build() pertama membaca _gpsLat/_gpsLng untuk
    // initialCameraPosition peta.
    _goToMyLocation();
    // Post-frame supaya setState di dalamnya legal (initState sync belum
    // boleh setState) dan context siap untuk pushReplacement (kasus jastip).
    final initial = widget.initialOrder;
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resumeInitialOrder(initial));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkActiveOrder());
    }
  }

  /// Resume LANGSUNG ke order yang di-pass lewat constructor (dibuka dari
  /// Riwayat) — tanpa lewat auto-detect `_checkActiveOrder` (yang cuma
  /// mencari order berstatus aktif). Order jastip katalog (isJastip=true)
  /// tetap dialihkan ke JastipOrderScreen (bukan ditangani di sini) — sama
  /// pemisahan dengan yang sudah dipakai RiwayatScreen sebelum push kemari,
  /// dijaga lagi di sini sebagai defensif kalau ada caller lain di masa
  /// depan yang lupa memisahkan.
  void _resumeInitialOrder(BiddingOrder order) {
    if (!mounted) return;
    if (order.isJastip) {
      context.pushReplacement('/jastip/order/${order.uuid}');
      return;
    }
    final k = order.kategori;
    _kategori = Kategori(
      id: k.id,
      nama: k.nama,
      slug: slugifyKategori(k.nama),
      hargaMinimum: k.hargaMinimum,
    );
    ref.read(orderFlowProvider.notifier).resumeFromOrder(order);
    setState(() => _checkingActive = false);
  }

  /// Cek order aktif milik pelanggan (page 1 riwayat, urut terbaru).
  /// - Order umum aktif → resume di flow ini (step ikut status).
  /// - Order jastip aktif → layar resume yang benar adalah
  ///   JastipOrderScreen (flow nego ongkir, beda dari bidding umum).
  /// - Tidak ada / gagal cek (offline dll) → tampilkan form seperti biasa;
  ///   backend tetap jadi guard anti-double-order saat submit.
  Future<void> _checkActiveOrder() async {
    if (ref.read(orderFlowProvider).order != null) {
      // Flow sudah pegang order (state provider masih hidup dari sesi
      // sebelumnya di process yang sama) — tidak perlu fetch ulang.
      if (mounted) setState(() => _checkingActive = false);
      return;
    }
    try {
      final page =
          await ref.read(biddingRepositoryProvider).getPelangganOrders();
      if (!mounted) return;
      BiddingOrder? active;
      for (final o in page.orders) {
        if (o.status == BiddingOrder.statusMencari ||
            o.status == BiddingOrder.statusNego ||
            o.status == BiddingOrder.statusSepakat ||
            o.status == BiddingOrder.statusBerjalan) {
          active = o;
          break;
        }
      }
      if (active != null) {
        if (active.isJastip) {
          context.pushReplacement('/jastip/order/${active.uuid}');
          return;
        }
        final k = active.kategori;
        _kategori = Kategori(
          id: k.id,
          nama: k.nama,
          slug: slugifyKategori(k.nama),
          hargaMinimum: k.hargaMinimum,
        );
        ref.read(orderFlowProvider.notifier).resumeFromOrder(active);
      }
    } catch (_) {
      // Silent — form tetap tampil, submit di-guard backend.
    } finally {
      if (mounted) setState(() => _checkingActive = false);
    }
  }

  @override
  void dispose() {
    // Pusher subscription + Timer polling dipegang masing-masing content
    // widget (initState/dispose sendiri) — tidak ada yang perlu
    // di-dispose di level host untuk itu.
    _zoomOutTimer?.cancel();
    _sheetController.dispose();
    super.dispose();
  }

  void _syncZoomTimerForStep(OrderFlowStep step) {
    if (_zoomTimerStep == step) return;
    _zoomTimerStep = step;
    final isRadarSearching = step == OrderFlowStep.searching ||
        step == OrderFlowStep.offers;
    if (isRadarSearching) {
      _zoomOutTimer ??= Timer.periodic(
        _radarZoomInterval,
        (_) => _triggerZoomStep(),
      );
    } else {
      _zoomOutTimer?.cancel();
      _zoomOutTimer = null;
      // Reset supaya lain kali masuk searching lagi (order baru setelah
      // "Coba Lagi"/reset), zoom mulai dari awal (17), bukan lanjut dari
      // posisi zoom-out sebelumnya.
      _radarZoom = _radarStartZoom;
      _zoomAnimating = false;
    }
  }

  // SALINAN PERSIS logic dari _triggerZoomStep di form_order_screen.dart
  // (baris 1776-1800) — cuma sumber koordinat target yang diganti (dulu
  // _order.lokasiLat/Lng dari _BiddingScreen, sekarang GPS host / order
  // aktif, sesuai OrderFlowMap.centerLat/Lng yang sama dipakai build()).
  void _triggerZoomStep() {
    if (!mounted) return;
    final ctrl = _mapController;
    if (ctrl == null) return;
    if (_zoomAnimating) return;
    if (_radarZoom <= _radarMinZoom) return;
    final target =
        (_radarZoom - _radarZoomStep).clamp(_radarMinZoom, _radarStartZoom);
    _radarZoom = target;
    _zoomAnimating = true;
    final order = ref.read(orderFlowProvider).order;
    final lat = order?.lokasiLat ?? _gpsLat ?? _defaultLat;
    final lng = order?.lokasiLng ?? _gpsLng ?? _defaultLng;
    ctrl.animateCamera(
      gmaps.CameraUpdate.newLatLngZoom(gmaps.LatLng(lat, lng), target),
      duration: _radarZoomAnimDuration,
    );
    Future.delayed(_radarZoomAnimDuration, () {
      if (mounted) _zoomAnimating = false;
    });
  }

  // Bug 2 — tombol "My Location". Geolocator.getCurrentPosition() lalu
  // animateCamera + update _gpsLat/_gpsLng (supaya centerLat/centerLng di
  // build() ikut GPS terbaru kalau peta di-rebuild, mis. ganti step).
  Future<void> _goToMyLocation() async {
    final ctrl = _mapController;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 5),
      );
      if (!mounted) return;
      setState(() {
        _gpsLat = pos.latitude;
        _gpsLng = pos.longitude;
      });
      ctrl?.animateCamera(
        gmaps.CameraUpdate.newLatLng(
          gmaps.LatLng(pos.latitude, pos.longitude),
        ),
      );
    } catch (_) {
      // Silent — permission ditolak / GPS timeout. Tombol tetap bisa
      // dicoba lagi, tidak perlu snackbar untuk aksi opsional ini.
    }
  }

  // fitBounds sekali per order begitu rute pertama kali punya ≥2 titik —
  // gabungkan semua titik dari seluruh polyline (rute mitra→pelanggan +
  // rute titik-lokasi jemput↔tujuan kalau ada) supaya kelihatan utuh,
  // bukan cuma center+zoom tetap yang bisa motong sebagian rute.
  void _maybeFitBoundsForPolylines(String orderUuid) {
    if (_boundsFitOrderUuid == orderUuid) return;
    final ctrl = _mapController;
    if (ctrl == null) return;
    final points = <gmaps.LatLng>[
      for (final line in _polylines) ...line.points,
    ];
    if (points.length < 2) return;
    _boundsFitOrderUuid = orderUuid;

    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    var minLng = points.first.longitude;
    var maxLng = points.first.longitude;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    final bounds = gmaps.LatLngBounds(
      southwest: gmaps.LatLng(minLat, minLng),
      northeast: gmaps.LatLng(maxLat, maxLng),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ctrl.animateCamera(gmaps.CameraUpdate.newLatLngBounds(bounds, 72));
    });
  }

  OrderFlowMapMode _mapModeFromStep(OrderFlowStep step) {
    switch (step) {
      case OrderFlowStep.form:
      case OrderFlowStep.searching:
      case OrderFlowStep.offers:
        return OrderFlowMapMode.radar;
      case OrderFlowStep.matched:
      case OrderFlowStep.pin:
        return OrderFlowMapMode.tracking;
      case OrderFlowStep.rating:
      case OrderFlowStep.closed:
        return OrderFlowMapMode.static;
    }
  }

  // Bug fix — gesture per step, BUKAN blanket true/false:
  // - form: user geser peta pilih lokasi → true.
  // - searching/offers: radar cuma visual pencarian, sama seperti
  //   _buildSearchingWithMap() lama (gesture semua false) → false.
  // - matched/pin: tracking mitra, user boleh pan/zoom lihat rute → true.
  // - rating/closed: static, tidak relevan interaksi peta → false.
  bool _gesturesEnabledForStep(OrderFlowStep step) {
    switch (step) {
      case OrderFlowStep.form:
      case OrderFlowStep.matched:
      case OrderFlowStep.pin:
        return true;
      case OrderFlowStep.searching:
      case OrderFlowStep.offers:
      case OrderFlowStep.rating:
      case OrderFlowStep.closed:
        return false;
    }
  }

  // Blue dot bawaan Google Maps (bukan marker merah kustom) untuk step
  // sebelum matching — form/searching/offers cuma butuh "di mana saya",
  // belum ada mitra untuk di-track. matched/pin/rating/closed tetap marker
  // merah+kuning (posisi order tetap, tidak selalu = posisi user saat ini).
  bool _showMyLocationDotForStep(OrderFlowStep step) {
    switch (step) {
      case OrderFlowStep.form:
      case OrderFlowStep.searching:
      case OrderFlowStep.offers:
        return true;
      case OrderFlowStep.matched:
      case OrderFlowStep.pin:
      case OrderFlowStep.rating:
      case OrderFlowStep.closed:
        return false;
    }
  }

  /// Kembali ke kondisi awal (step form, tanpa order) + bersihkan data peta.
  /// Draft form (case-27) SENGAJA tidak disentuh di sini — dipakai juga
  /// oleh alur "Coba Lagi" pasca order expired, yang wajib mempertahankan
  /// draft. Lihat _cancelAndResetFlow() untuk varian yang membuang draft.
  void _resetFlow() {
    setState(() {
      _polylines = const [];
      _mitraLocation = null;
    });
    ref.read(orderFlowProvider.notifier).reset();
  }

  /// Sama seperti _resetFlow(), TAPI juga buang draft form — dipakai saat
  /// pelanggan SENDIRI yang memutuskan batal (tombol "Batalkan pencarian"/
  /// cancel eksplisit di OrderBiddingContent), bukan kegagalan sistem.
  void _cancelAndResetFlow() {
    _resetFlow();
    ref.read(orderFlowProvider.notifier).clearDraft();
  }

  // Dibuka dari Riwayat (initialOrder di-set) → pop kembali ke Riwayat, ada
  // history stack untuk itu (sama seperti MatchedScreen lama, "onClose = pop
  // ke riwayat" — lihat komentar route `/orders/matched`). Dibuka dari flow
  // post-order normal (`/form`, tidak ada initialOrder) → tidak ada yang
  // relevan untuk di-pop ke, jadi tetap ke `/home` seperti sebelumnya.
  void _exitToHome() {
    _cancelAndResetFlow();
    if (!mounted) return;
    if (widget.initialOrder != null && context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  // Callback dari content widget bisa fire saat build/initState child masih
  // berjalan (mis. _pushMitraLocation di initState OrderMatchedContent) —
  // setState langsung akan throw "setState during build". Selalu defer.
  void _deferredSetState(VoidCallback fn) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(fn);
    });
  }

  @override
  Widget build(BuildContext context) {
    final flowState = ref.watch(orderFlowProvider);
    final step = flowState.step;
    final order = flowState.order;

    // Start/stop Timer zoom-out radar mengikuti step — no-op kalau step
    // sama dengan panggilan build() sebelumnya (guard _zoomTimerStep).
    _syncZoomTimerForStep(step);

    // Step berganti → jadwalkan reset sheet ke initialChildSize (0.50) post-
    // frame. Post-frame supaya animateTo dipanggil setelah sheet dengan
    // konten step BARU selesai ke-layout (controller butuh sheet ter-attach).
    if (_lastSheetStep != step) {
      _lastSheetStep = step;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_sheetController.isAttached) return;
        _sheetController.animateTo(
          0.50,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      });
    }

    // Zoom-out sekali begitu masuk matched, supaya rute utuh (jemput→tujuan)
    // langsung kelihatan dari ujung ke ujung, sejauh apapun jaraknya — TIDAK
    // dipicu lewat onPolylinesUpdated lagi (rute sekarang dikunci dari step
    // form, callback itu tidak pernah terpanggil ulang setelah matched).
    // Dipanggil dari sini supaya jalan terlepas dari sumber _polylines mana
    // pun. Idempotent per order via guard _boundsFitOrderUuid di dalamnya —
    // aman dipanggil tiap build().
    if (order != null &&
        (step == OrderFlowStep.matched || step == OrderFlowStep.pin) &&
        _polylines.isNotEmpty) {
      _maybeFitBoundsForPolylines(order.uuid);
    }

    // Bug fix: order.lokasiLat/Lng cuma ada SETELAH order dibuat (step
    // searching dst.). Selama step form, pakai GPS asli yang di-feed dari
    // OrderFormContent (_gpsLat/_gpsLng) — fallback Gresik cuma dipakai
    // sesaat sebelum GPS pertama resolve.
    final centerLat = order?.lokasiLat ?? _gpsLat ?? _defaultLat;
    final centerLng = order?.lokasiLng ?? _gpsLng ?? _defaultLng;

    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Stack(
        children: [
          Positioned.fill(
            child: OrderFlowMap(
              // TIDAK pakai key per mode di sini lagi — versi sebelumnya
              // sengaja paksa Flutter buang & buat ulang platform view Google
              // Maps setiap ganti mode (radar→tracking dkk) untuk menghindari
              // race saat properti (myLocationEnabled/gesturesEnabled/mode)
              // berubah bersamaan. Ternyata destroy+recreate itu SENDIRI yang
              // memicu bug: platform view baru sempat menggambar ulang
              // MENUTUPI widget Flutter lain (termasuk bottom sheet) selagi
              // surface belum ter-attach — gejala "sheet blank" persis
              // setelah bidding accepted (step searching/offers → matched).
              // OrderFlowMap sudah reaktif penuh lewat didUpdateWidget/build
              // (lihat widgets/order_flow_map.dart) jadi tidak butuh
              // recreate — cukup update in-place, platform view tetap sama.
              mode: _mapModeFromStep(step),
              centerLat: centerLat,
              centerLng: centerLng,
              mitraLocation: _mitraLocation,
              mitraNama: order?.zasha?.nama,
              polylines: _polylines,
              pickups: order?.pickups,
              gesturesEnabled: _gesturesEnabledForStep(step),
              showMyLocationDot: _showMyLocationDotForStep(step),
              // Sinkron initialChildSize sheet — pin & logo Google render
              // di area peta yang tidak ketutup sheet.
              mapBottomPad: MediaQuery.of(context).size.height * 0.50,
              onMapCreated: (c) => _mapController = c,
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.50,
            minChildSize: 0.15,
            maxChildSize: 0.92,
            // Bug fix "sheet stuck": snap ke titik jelas supaya sheet tidak
            // tersangkut di posisi setengah-geser yang bikin gesture
            // berikutnya terasa macet.
            snap: true,
            snapSizes: const [0.30, 0.50, 0.90],
            builder: (context, scrollController) =>
                _buildSheetContent(step, order, scrollController),
          ),
          if (step != OrderFlowStep.form) _buildBackButton(context, step),
          // Bug 2 — tombol My Location. Positioned langsung di Stack host
          // (bukan konten sheet), di atas peta, sejajar bagian atas sheet
          // (initialChildSize 0.50 dari bawah layar).
          Positioned(
            right: 16,
            bottom: MediaQuery.of(context).size.height * 0.50 + 16,
            child: FloatingActionButton.small(
              heroTag: 'order-flow-my-location',
              backgroundColor: Colors.white,
              onPressed: _goToMyLocation,
              child: const Icon(Icons.my_location, color: AppColors.navy),
            ),
          ),
        ],
      ),
    );
  }

  // ── Sheet content — konten per step (wiring iterasi 7) ──────────────────
  Widget _buildSheetContent(
    OrderFlowStep step,
    BiddingOrder? order,
    ScrollController scrollController,
  ) {
    final Widget child;
    switch (step) {
      case OrderFlowStep.form:
        if (_checkingActive) {
          // Masih cek order aktif — jangan render form dulu (mencegah form
          // muncul sekejap lalu berganti step, atau user keburu mengisi).
          child = _buildCheckingActiveContent();
          break;
        }
        child = PopScope(
          // Gap Case 27 (lihat "Batasan/gap yang diketahui"): step form
          // tidak punya tombol back app-bar (`_buildBackButton` disembunyikan
          // di step ini), jadi satu-satunya jalur keluar adalah gesture back
          // sistem. canPop=true — route `/form` selalu dibuka via
          // context.push (lihat home_screen.dart/riwayat_screen.dart), pop
          // normal aman, tidak perlu diblok. onPopInvokedWithResult hanya
          // dipakai sebagai hook side-effect SETELAH pop terjadi.
          canPop: true,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) return;
            // Urutan: pop → OrderFormContent.dispose() jalan duluan (masih
            // simpan draft via saveDraft(), lihat _draftHandledOnExit di
            // order_form_content.dart — tidak diubah, tidak tahu soal
            // system back ini) → baru clearDraft() di sini MENIMPA balik
            // jadi null. Sama seperti tombol "Kembali ke Beranda"/cancel
            // manual (case-27 aturan #2): keluar dari form = draft dibuang,
            // back gesture sistem dianggap keputusan keluar yang sama.
            _cancelAndResetFlow();
          },
          child: OrderFormContent(
            initialKategoriId: widget.initialKategoriId,
            scrollController: scrollController,
            onOrderCreated: (createdOrder, kategori, estimasiMinimum) {
              // Polyline form (jemput→tujuan) SENGAJA tidak di-clear di sini
              // — rute tidak berubah selama step searching/offers
              // (OrderBiddingContent tidak render polyline sendiri), jadi
              // biarkan tetap tampil tanpa panggil Directions API lagi.
              // OrderMatchedContent akan menimpanya sendiri lewat
              // onPolylinesUpdated begitu order matched.
              setState(() {
                _kategori = kategori;
                _estimasiMinimum = estimasiMinimum;
              });
              final notifier = ref.read(orderFlowProvider.notifier);
              // Order berhasil di-post — draft (kalau ada, dari percobaan
              // sebelumnya) sudah tidak relevan lagi (case-27 aturan #3).
              notifier.clearDraft();
              notifier.submitOrder(createdOrder);
            },
            // Bug fix (peta step form pakai GPS asli, bukan fallback Gresik).
            // setState doang TIDAK cukup — GoogleMap.initialCameraPosition
            // cuma dibaca sekali saat peta pertama kali dibuat (bukan tiap
            // rebuild), jadi kalau map sudah lebih dulu render duluan
            // sebelum GPS resolve, kamera diam di fallback walau marker
            // sudah pindah ke koordinat asli. animateCamera eksplisit
            // (sama seperti _goToMyLocation) supaya kamera ikut bergerak
            // begitu GPS pertama kali resolve.
            onLocationUpdated: (coord) => _deferredSetState(() {
              _gpsLat = coord.lat;
              _gpsLng = coord.lng;
              _mapController?.animateCamera(
                gmaps.CameraUpdate.newLatLng(
                  gmaps.LatLng(coord.lat, coord.lng),
                ),
              );
            }),
            // Polyline rute jemput→tujuan/antar (kategori tipe_lokasi) —
            // dipakai field yang sama dgn OrderMatchedContent
            // (onPolylinesUpdated) karena keduanya tidak pernah mounted
            // bersamaan (step form vs step matched/pin, widget berbeda).
            onRoutePolylineUpdated: (polylines) => _deferredSetState(() {
              _polylines = polylines;
            }),
          ),
        );
      case OrderFlowStep.searching:
      case OrderFlowStep.offers:
        if (order == null || _kategori == null) {
          // Defensif — seharusnya tidak terjadi (submitOrder selalu set
          // order + _kategori sebelum step pindah ke sini).
          child = _buildErrorContent('Data order tidak tersedia.');
        } else {
          child = OrderBiddingContent(
            initialOrder: order,
            kategori: _kategori!,
            step: _budgetStep,
            // Estimasi ongkir (kalau ada, dari form) MENGGANTIKAN
            // hargaMinimum statis kategori — lantai tawaran ikut jarak
            // jemput→tujuan riil, bukan angka flat kategori. Lihat
            // _estimasiMinimum di atas.
            minimum: _estimasiMinimum ??
                (_kategori!.hargaMinimum > 0
                    ? _kategori!.hargaMinimum
                    : _budgetFloor),
            scrollController: scrollController,
            // Order dibatalkan (tombol "Batalkan pencarian" / back header —
            // API cancel sudah dipanggil di dalam content) → balik ke form,
            // draft dibuang (keputusan pelanggan sendiri, bukan expired).
            onCancel: _cancelAndResetFlow,
            // Timeout habis, "Coba Lagi dengan Harga Baru" → balik ke form.
            // _resetFlow() (BUKAN _cancelAndResetFlow()) — draft SENGAJA
            // dipertahankan (case-27): expired bukan salah pelanggan,
            // OrderFormContent.initState() akan restore isian dari draft.
            onCariLagi: _resetFlow,
            onMatched: (matchedOrder) =>
                ref.read(orderFlowProvider.notifier).onMatched(matchedOrder),
          );
        }
      case OrderFlowStep.matched:
      case OrderFlowStep.pin:
      case OrderFlowStep.rating:
      case OrderFlowStep.closed:
        if (order == null) {
          child = _buildErrorContent('Data order tidak tersedia.');
        } else {
          // OrderMatchedContent switch internal per status (matched sheet /
          // rating / closed / thanks) — host cukup pasang sekali untuk
          // semua step pasca-sepakat.
          child = OrderMatchedContent(
            key: ValueKey(order.uuid),
            initialOrder: order,
            scrollController: scrollController,
            onClose: _exitToHome,
            onOrderUpdated: (updated) =>
                ref.read(orderFlowProvider.notifier).updateOrder(updated),
            // Rute yang sudah digambar sejak step form WAJIB bertahan apa
            // adanya sampai order selesai (keputusan produk: peta tidak boleh
            // berubah setelah deal). Kalau host sudah punya polyline, matched
            // content tidak menghitung rute apa pun — lihat
            // OrderMatchedContent.hostSudahPunyaRute.
            hostSudahPunyaRute: _polylines.isNotEmpty,
            onPolylinesUpdated: (lines) {
              // Palang kedua: kiriman rute hanya diterima kalau host memang
              // belum punya (resume order aktif tanpa step form). Sesudah itu
              // polyline dikunci — tidak ada jalur untuk menimpanya.
              if (_polylines.isNotEmpty) return;
              _deferredSetState(() {
                _polylines = lines;
                _maybeFitBoundsForPolylines(order.uuid);
              });
            },
            onMitraLocationUpdated: (loc) =>
                _deferredSetState(() => _mitraLocation = loc),
          );
        }
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgWash,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      // Header navy OrderBiddingContent nempel di tepi atas sheet — clip
      // supaya ikut rounded corner container.
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  /// Konten sheet ringan selama _checkActiveOrder berlangsung (biasanya
  /// <1 detik). Sengaja tanpa scrollController — sementara, drag sheet
  /// tidak relevan di fase ini.
  Widget _buildCheckingActiveContent() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: AppColors.navy,
              ),
            ),
            SizedBox(height: 12),
            Text(
              'Memeriksa order aktif…',
              style: TextStyle(fontSize: 12.5, color: AppColors.slate600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorContent(String message) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 32),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.slate800),
          ),
          const SizedBox(height: 14),
          TextButton(
            onPressed: _exitToHome,
            child: const Text('Kembali ke Beranda'),
          ),
        ],
      ),
    );
  }

  // ── Back button — perilaku beda per step ─────────────────────────────────
  Widget _buildBackButton(BuildContext context, OrderFlowStep step) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      left: 12,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 4,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _onBackTap(context, step),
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
    );
  }

  void _onBackTap(BuildContext context, OrderFlowStep step) {
    switch (step) {
      case OrderFlowStep.form:
        // Tidak pernah terpanggil — tombol disembunyikan di step ini
        // (lihat kondisi `step != OrderFlowStep.form` di build()).
        break;
      case OrderFlowStep.searching:
      case OrderFlowStep.offers:
        _confirmCancelSearch(context);
      case OrderFlowStep.matched:
      case OrderFlowStep.pin:
        // Tidak bisa cancel setelah matching (aturan bisnis inti,
        // DOKUMENTASI_ZASHA.md §7.5) — back cuma minimize sheet, tidak ada
        // aksi lain untuk di-trigger dari sini.
        break;
      case OrderFlowStep.rating:
      case OrderFlowStep.closed:
        _exitToHome();
    }
  }

  Future<void> _confirmCancelSearch(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan pencarian?'),
        content: const Text(
          'Order yang sedang dicari mitra akan dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Tidak'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // Cancel di backend (best-effort, sama pola _onCancel di bidding
    // content) lalu balik ke form. OrderBiddingContent akan ter-unmount →
    // Pusher/Timer-nya berhenti lewat dispose-nya sendiri.
    final uuid = ref.read(orderFlowProvider).order?.uuid;
    if (uuid != null) {
      try {
        await ref
            .read(biddingRepositoryProvider)
            .cancelOrder(uuid, 'Dibatalkan oleh pelanggan');
      } catch (_) {
        // best-effort; tetap keluar walau gagal
      }
    }
    if (mounted) _resetFlow();
  }
}

