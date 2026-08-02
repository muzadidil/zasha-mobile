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

  const OrderFlowScreen({super.key, this.initialKategoriId});

  @override
  ConsumerState<OrderFlowScreen> createState() => _OrderFlowScreenState();
}

class _OrderFlowScreenState extends ConsumerState<OrderFlowScreen> {
  // Fallback terakhir kalau GPS gagal total (permission ditolak/timeout) —
  // area operasi Zasha (Jember), bukan Gresik lagi.
  static const double _defaultLat = -8.1845;
  static const double _defaultLng = 113.6681;

  // Sinkron dengan konstanta di OrderFormContent/_BiddingScreen lama.
  static const int _budgetStep = 5000;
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

  // Data peta yang di-feed dari OrderMatchedContent (dia yang pegang logic
  // OSRM + Pusher lokasi mitra; host cuma render lewat OrderFlowMap).
  List<gmaps.Polyline> _polylines = const [];
  gmaps.LatLng? _mitraLocation;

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkActiveOrder());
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
  void _resetFlow() {
    setState(() {
      _polylines = const [];
      _mitraLocation = null;
    });
    ref.read(orderFlowProvider.notifier).reset();
  }

  void _exitToHome() {
    _resetFlow();
    if (mounted) context.go('/home');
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
              // Key per mode: paksa Flutter buang platform view lama & buat
              // baru saat radar→tracking dkk, bukan update in-place lewat
              // didUpdateWidget. Mitigasi bug dikenal google_maps_flutter di
              // Android: ganti myLocationEnabled/gesturesEnabled/mode
              // bersamaan pada AndroidView yang sama bisa bikin platform
              // view itu menggambar ulang MENUTUPI widget Flutter lain
              // (termasuk bottom sheet) — gejala "sheet blank putih" setelah
              // bidding accepted (step searching/offers → matched).
              key: ValueKey(_mapModeFromStep(step)),
              mode: _mapModeFromStep(step),
              centerLat: centerLat,
              centerLng: centerLng,
              mitraLocation: _mitraLocation,
              mitraNama: order?.zasha?.nama,
              polylines: _polylines,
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
          // Radar pulse — DI ATAS PETA (bukan konten sheet). Sempat dipindah
          // ke dalam sheet (_RadarPulseCompact di order_bidding_content.dart)
          // lalu direvisi lagi atas permintaan user: radar mestinya nempel
          // ke peta seperti Gojek/inDrive, bukan jadi elemen dalam bottom
          // sheet. Diposisikan di tengah area peta yang TIDAK ketutup sheet
          // (top 50% layar — sinkron dengan mapBottomPad OrderFlowMap di
          // atas, supaya pulse kira-kira senter dengan marker pelanggan).
          // IgnorePointer supaya tidak menutup tap ke FAB/back button.
          if (step == OrderFlowStep.searching || step == OrderFlowStep.offers)
            IgnorePointer(
              child: Positioned.fill(
                bottom: MediaQuery.of(context).size.height * 0.50,
                child: const Center(child: _RadarPulseOverlay()),
              ),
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
        child = OrderFormContent(
          initialKategoriId: widget.initialKategoriId,
          scrollController: scrollController,
          onOrderCreated: (createdOrder, kategori) {
            setState(() => _kategori = kategori);
            ref.read(orderFlowProvider.notifier).submitOrder(createdOrder);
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
            minimum: _kategori!.hargaMinimum > 0
                ? _kategori!.hargaMinimum
                : _budgetFloor,
            scrollController: scrollController,
            // Order dibatalkan (tombol "Batalkan pencarian" / back header —
            // API cancel sudah dipanggil di dalam content) → balik ke form.
            onCancel: _resetFlow,
            // Timeout habis, "Coba Lagi dengan Harga Baru" → balik ke form.
            // Catatan: isian form lama hilang (state lokal form ikut
            // unmount saat pindah step) — beda dari perilaku lama yang
            // pop kembali ke FormOrderScreen yang masih hidup.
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
            initialOrder: order,
            scrollController: scrollController,
            onClose: _exitToHome,
            onOrderUpdated: (updated) =>
                ref.read(orderFlowProvider.notifier).updateOrder(updated),
            onPolylinesUpdated: (lines) =>
                _deferredSetState(() => _polylines = lines),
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

// ── Radar pulse — overlay DI ATAS PETA (step searching/offers) ────────────
// Desain 3-ring mengembang, disalin dari _RadarPulse asli
// (form_order_screen.dart, layar lama) — file itu TIDAK disentuh, versi ini
// instance baru khusus host OrderFlowScreen supaya independen dari kode lama.
class _RadarPulseOverlay extends StatefulWidget {
  const _RadarPulseOverlay();
  @override
  State<_RadarPulseOverlay> createState() => _RadarPulseOverlayState();
}

class _RadarPulseOverlayState extends State<_RadarPulseOverlay>
    with TickerProviderStateMixin {
  late final List<AnimationController> _ctrls;

  @override
  void initState() {
    super.initState();
    _ctrls = List.generate(
      3,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(seconds: 2),
      ),
    );
    for (var i = 0; i < _ctrls.length; i++) {
      Future.delayed(Duration(milliseconds: i * 600), () {
        if (mounted) _ctrls[i].repeat();
      });
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      height: 120,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ..._ctrls.map(
            (c) => AnimatedBuilder(
              animation: c,
              builder: (ctx, child) => Opacity(
                opacity: (1 - c.value) * 0.45,
                child: Transform.scale(
                  scale: 0.5 + c.value * 1.4,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.navy, width: 2),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.navy, AppColors.navyDark],
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.35),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(Icons.radar, color: AppColors.gold, size: 24),
          ),
        ],
      ),
    );
  }
}
