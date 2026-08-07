// Iterasi 5 — konten radar (mencari mitra) + daftar tawaran, diekstrak dari
// _BiddingScreen (form_order_screen.dart baris ~1658-2551) supaya bisa
// dipasang sebagai isi sheet step "searching"/"offers" di OrderFlowScreen.
// form_order_screen.dart TIDAK diubah — _BiddingScreen lama tetap berjalan
// apa adanya sebagai layar terpisah.
//
// PALING KRITIS: TIDAK ADA GoogleMap widget di file ini — itu penyebab bug
// 2-peta-bersamaan yang membuat percobaan sheet radar sebelumnya di-revert
// (overflow 112px, header nyangkut). _buildSearchingWithMap() (yang
// membungkus GoogleMap) SENGAJA TIDAK disalin — peta sepenuhnya tanggung
// jawab OrderFlowMap milik host. Yang disalin cuma _RadarPulse (animasi
// visual murni, AnimationController + Transform.scale, tidak menyentuh
// GoogleMap sama sekali) + countdown chip + 2 baris status teks.
//
// Timer zoom radar (_zoomOutTimer/_radarGmapCtrl/_radarZoom) JUGA TIDAK
// disalin — itu punya peta, akan dikontrol dari OrderFlowScreen di iterasi
// terpisah, bukan tanggung jawab widget ini.

import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vibration/vibration.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/config/polling_config.dart';
import '../../../../core/errors/api_exception.dart';
import '../../../../core/errors/user_friendly_error.dart';
import '../../../../core/realtime/pusher_service.dart';
import '../../../../theme/colors.dart';
import '../../dashboard/categories.dart';
import '../../dashboard/domain/kategori.dart';
import '../data/bidding_repository.dart';
import '../domain/bidding_order.dart';
import '../domain/order_offer.dart';
import 'zasha_review_sheet.dart';

class OrderBiddingContent extends ConsumerStatefulWidget {
  final BiddingOrder initialOrder;
  final Kategori kategori;
  final int step;
  final int minimum;
  final ScrollController scrollController;
  final VoidCallback onCancel;
  final VoidCallback onCariLagi;
  final ValueChanged<BiddingOrder> onMatched;

  const OrderBiddingContent({
    super.key,
    required this.initialOrder,
    required this.kategori,
    required this.step,
    required this.minimum,
    required this.scrollController,
    required this.onCancel,
    required this.onCariLagi,
    required this.onMatched,
  });

  @override
  ConsumerState<OrderBiddingContent> createState() =>
      _OrderBiddingContentState();
}

class _OrderBiddingContentState extends ConsumerState<OrderBiddingContent>
    with WidgetsBindingObserver {
  static const _palette = <Color>[
    Color(0xFF1F8A5B),
    Color(0xFFD45D9C),
    Color(0xFF2A6FDB),
    Color(0xFFE07A2F),
    Color(0xFF8B5CF6),
  ];

  late BiddingOrder _order = widget.initialOrder;
  List<OrderOffer> _apiOffers = const [];
  final Set<int> _rejectedOfferIds = <int>{};
  late int _currentBid = widget.initialOrder.hargaAjuan;
  // Nilai tawaran yang sedang di-staging lokal (belum dikirim ke server).
  // Tiap tap "Naikkan" cuma menambah nilai ini — TIDAK ada network call.
  // Baru dikirim (raiseHarga, sekali) saat tombol "Naikkan Tawaran" commit
  // ditekan — pola 2-tahap ala inDrive, ganti dari tiap-tap-langsung-PATCH.
  late int _pendingBid = _currentBid;
  bool _matched = false;
  // Di sumber asli dipakai untuk hargaDeal fallback saat construct
  // MatchedScreen langsung. Di sini transisi lewat widget.onMatched(_order)
  // — parent yang derive hargaDeal dari _order.hargaSepakat sendiri. Tetap
  // di-set di _onAccept() supaya logic penetapan _matched identik dengan
  // asal, walau belum ada consumer baca nilainya di iterasi ini.
  // ignore: unused_field
  OrderOffer? _matchedApiOffer;
  Timer? _countdownTimer;
  bool _appInForeground = true;

  StreamSubscription<OrderRealtimeEvent>? _rtSub;

  bool _polling = false;
  bool _accepting = false;
  bool _timedOut = false;
  bool _cancellingForTimeout = false;
  bool _raisingHarga = false;

  DateTime? _lastTawaranNotifAt;

  // Timer fallback terpisah — interval dinamis dari PollingConfig (admin
  // atur via Filament), bukan dihitung dari modulo ticker 1s.
  Timer? _fallbackPoll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll();
    _initRealtime();
    _fallbackPoll = Timer.periodic(PollingConfig.interval, (_) {
      if (!mounted ||
          !PollingConfig.radarEnabled ||
          !_appInForeground ||
          _matched ||
          _timedOut) {
        return;
      }
      _poll();
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {}); // rebuild buat update label MM:SS
      _checkTimeout();
    });
    // Catatan: TIDAK ada _zoomOutTimer di sini — animasi zoom radar milik
    // peta, dikontrol OrderFlowScreen (host), bukan widget ini.
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fallbackPoll?.cancel();
    _countdownTimer?.cancel();
    _rtSub?.cancel();
    // Decrement Pusher channel ref-count. Kalau parent (OrderFlowScreen)
    // nanti subscribe channel sama untuk matched, service handle
    // ref-counting — channel asli baru di-unsubscribe saat ref-count = 0.
    PusherService.instance.unsubscribeOrder(_order.uuid);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final inForeground = state == AppLifecycleState.resumed;
    if (_appInForeground != inForeground) {
      _appInForeground = inForeground;
      if (inForeground) _poll();
    }
  }

  Future<void> _initRealtime() async {
    final stream = await PusherService.instance.subscribeOrder(_order.uuid);
    if (!mounted) {
      await PusherService.instance.unsubscribeOrder(_order.uuid);
      return;
    }
    _rtSub = stream.listen(_onRealtimeEvent);
    _poll();
  }

  void _onRealtimeEvent(OrderRealtimeEvent event) {
    if (!mounted) return;
    if (_matched) return;
    switch (event) {
      case TawaranMasukEvent():
        _notifyTawaranMasuk();
        _poll();
      case OrderSepakatEvent():
        _poll();
      case OrderStatusChangedEvent(status: final s):
        if (s.isNotEmpty) _poll();
      case OrderBerjalanEvent() ||
          MitraLocationUpdatedEvent() ||
          RincianItemDikoreksiEvent():
        // Belum relevan sebelum sepakat (belum ada pickup items utk
        // dikoreksi mitra) — ignore, sama seperti 2 event lain di grup ini.
        break;
    }
  }

  Future<void> _notifyTawaranMasuk() async {
    final now = DateTime.now();
    final last = _lastTawaranNotifAt;
    final cooledDown = last == null ||
        now.difference(last) > const Duration(milliseconds: 1500);
    _lastTawaranNotifAt = now;
    if (!cooledDown) return;
    try {
      await Vibration.vibrate(pattern: [0, 250, 120, 250]);
    } catch (_) {
      // silent
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.notifications_active,
                  color: Colors.white, size: 18),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Ada tawaran masuk!',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: AppColors.navy,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  Duration get _remaining {
    final to = _order.timeoutAt;
    if (to == null) return Duration.zero;
    final d = to.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  String get _remainingLabel {
    final r = _remaining;
    final mm = r.inMinutes.toString().padLeft(2, '0');
    final ss = (r.inSeconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  void _checkTimeout() {
    if (_timedOut || _matched || _accepting || _cancellingForTimeout) return;
    final to = _order.timeoutAt;
    if (to == null) return;
    if (DateTime.now().isBefore(to)) return;
    if (!_order.isBiddable) {
      _countdownTimer?.cancel();
      return;
    }
    _triggerTimeout();
  }

  Future<void> _triggerTimeout() async {
    if (_cancellingForTimeout) return;
    _cancellingForTimeout = true;
    _countdownTimer?.cancel();
    var cancelOk = true;
    try {
      await ref
          .read(biddingRepositoryProvider)
          .cancelOrder(_order.uuid, 'Waktu habis - tidak ada mitra');
    } catch (_) {
      cancelOk = false;
    }
    if (!mounted) return;
    if (!cancelOk) {
      await _poll();
      if (!mounted) return;
      if (_matched) {
        setState(() => _cancellingForTimeout = false);
        return;
      }
    }
    setState(() {
      _timedOut = true;
      _cancellingForTimeout = false;
    });
  }

  Future<void> _poll() async {
    if (!mounted) return;
    if (_polling) return;
    _polling = true;
    try {
      final res =
          await ref.read(biddingRepositoryProvider).getStatus(_order.uuid);
      if (!mounted) return;
      setState(() {
        _order = res.order;
        _apiOffers = res.offers;
      });
      if (!res.order.isBiddable) {
        _countdownTimer?.cancel();
        if (res.order.isSepakat && res.order.zasha != null) {
          setState(() => _matched = true);
          widget.onMatched(_order);
        }
      }
    } catch (_) {
      // Telan error transient — event/refresh berikutnya yang akan retry.
    } finally {
      _polling = false;
    }
  }

  // Staging lokal — cuma nambah _pendingBid, TANPA network call. Baru
  // dikirim ke server sekali lewat _onCommitBid saat user tegas menekan
  // tombol commit (lihat komentar deklarasi _pendingBid).
  void _onPlus() {
    if (_raisingHarga || _accepting || _timedOut || _cancellingForTimeout) {
      return;
    }
    setState(() => _pendingBid += widget.step);
  }

  Future<void> _onCommitBid() async {
    if (_raisingHarga ||
        _accepting ||
        _timedOut ||
        _cancellingForTimeout ||
        _pendingBid == _currentBid) {
      return;
    }
    final target = _pendingBid;
    setState(() => _raisingHarga = true);
    try {
      final updated = await ref
          .read(biddingRepositoryProvider)
          .raiseHarga(_order.uuid, target)
          .timeout(const Duration(seconds: 10));
      if (!mounted) {
        _raisingHarga = false;
        return;
      }
      setState(() {
        _order = updated;
        _currentBid = updated.hargaAjuan;
        _pendingBid = updated.hargaAjuan;
        _raisingHarga = false;
      });
    } on ApiException catch (e) {
      if (!mounted) {
        _raisingHarga = false;
        return;
      }
      setState(() => _raisingHarga = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.message),
        backgroundColor: AppColors.danger,
      ));
    } catch (e) {
      if (!mounted) {
        _raisingHarga = false;
        return;
      }
      setState(() => _raisingHarga = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(userFriendlyError(e)),
        backgroundColor: AppColors.danger,
      ));
    }
  }

  Future<void> _onAccept(OrderOffer o) async {
    if (_accepting || _timedOut || _cancellingForTimeout) return;
    setState(() => _accepting = true);
    try {
      var updated = await ref.read(biddingRepositoryProvider).acceptOffer(
            _order.uuid,
            o.id,
          );
      // Beda dari _poll() (baris ~283) yang mensyaratkan zasha != null
      // sebelum transisi ke matched — di sini pelanggan sudah tegas
      // menerima tawaran, jadi TETAP lanjut walau data mitra belum
      // lengkap (jangan bikin macet), tapi coba 1x refresh best-effort
      // dulu supaya OrderMatchedContent tidak render placeholder
      // "Mitra"/rating 0.0 kalau bisa dihindari.
      if (updated.zasha == null) {
        try {
          final res =
              await ref.read(biddingRepositoryProvider).getStatus(_order.uuid);
          if (res.order.zasha != null) updated = res.order;
        } catch (_) {
          // Telan — lanjut pakai `updated` apa adanya.
        }
      }
      if (!mounted) return;
      _countdownTimer?.cancel();
      setState(() {
        _order = updated;
        _matched = true;
        _matchedApiOffer = o;
        _accepting = false;
      });
      widget.onMatched(_order);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _accepting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.message),
        backgroundColor: AppColors.danger,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _accepting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(userFriendlyError(e)),
        backgroundColor: AppColors.danger,
      ));
    }
  }

  // API belum punya endpoint reject per-offer; cuma sembunyikan lokal.
  void _onReject(OrderOffer o) {
    setState(() => _rejectedOfferIds.add(o.id));
  }

  // Dipanggil dari tombol "Batalkan pencarian" DAN tombol back header
  // (widget.onCancel dipanggil langsung dari header, tanpa lewat sini,
  // untuk kasus back button — lihat build()).
  Future<void> _onCancel() async {
    _countdownTimer?.cancel();
    try {
      await ref
          .read(biddingRepositoryProvider)
          .cancelOrder(_order.uuid, 'Dibatalkan oleh pelanggan');
    } catch (_) {
      // best-effort; tetap keluar walau gagal
    }
    if (!mounted) return;
    widget.onCancel();
  }

  _Offer _toUiOffer(OrderOffer api) {
    final idx = api.zasha.id.abs() % _palette.length;
    return _Offer(
      id: api.id.toString(),
      zashaId: api.zasha.id,
      nama: api.zasha.nama,
      rating: api.zasha.ratingAvg,
      trips: api.zasha.totalOrder,
      kendaraan: 'Mitra Zasha',
      plat: '—',
      warna: _palette[idx],
      eta: 0,
      jarak: 0,
      deltaHarga: api.hargaTawar - widget.initialOrder.hargaAjuan,
      avatarUrl: api.zasha.avatarUrl,
      jarakKm: api.zasha.jarakKm,
      kotaSnippet: api.zasha.kotaSnippet,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_timedOut) {
      return _buildExpiredContent();
    }

    // _matched=true sengaja TIDAK di-render sebagai view berbeda di sini
    // (beda dari _BiddingScreen asli yang `return MatchedScreen(...)`).
    // widget.onMatched sudah dipanggil di _poll()/_onAccept() saat status
    // flip — parent (OrderFlowScreen) yang urus transisi step. Widget ini
    // tinggal render kosong sesaat sebelum parent ganti sheet content.
    if (_matched) return const SizedBox.shrink();

    final visibleOffers = _apiOffers
        .where((o) => !_rejectedOfferIds.contains(o.id))
        .toList(growable: false)
      ..sort((a, b) => a.hargaTawar.compareTo(b.hargaTawar));

    // Bug fix "sheet stuck": WAJIB ListView tunggal langsung pakai
    // scrollController dari parameter (bukan Column>Expanded>ScrollView).
    // Header navy DAN bottom bar (harga/naikkan/batalkan) sekarang jadi
    // item di dalam children, bukan sibling Column di luar area scroll —
    // pola sama persis dengan _buildMatchedSheet() di matched_screen.dart.
    return ListView(
      controller: widget.scrollController,
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        // Grabber — putih semi-transparan (kontras dengan header navy).
        Center(
          child: Container(
            width: 44,
            height: 4.5,
            margin: const EdgeInsets.only(top: 10, bottom: 14),
            decoration: BoxDecoration(
              color: Colors.white54,
              borderRadius: BorderRadius.circular(100),
            ),
          ),
        ),
        _buildHeader(visibleOffers.length),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: visibleOffers.isEmpty
              ? _buildSearchingOverlay()
              : _buildOffers(visibleOffers),
        ),
        _buildBottomBar(),
      ],
    );
  }

  Widget _buildHeader(int offerCount) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: widget.onCancel,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back,
                  color: Colors.white, size: 20),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  offerCount == 0
                      ? 'Mencari mitra…'
                      : '$offerCount mitra menawarkan',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    KategoriIconWidget(
                      kategori: widget.kategori,
                      color: Colors.white70,
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.kategori.nama,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Konten radar TANPA peta — cuma countdown chip + spinner + 2 baris
  // status. Animasi pulse "radar" (lingkaran mengembang) SENGAJA TIDAK di
  // sini — sempat dicoba 2 versi (120x120 lalu 64x64 compact), tapi user
  // tegaskan radar mestinya nempel ke peta seperti Gojek/inDrive, bukan
  // jadi elemen di dalam bottom sheet. Animasinya sekarang di
  // `_RadarPulseOverlay` (order_flow_screen.dart), overlay di atas
  // GoogleMap milik host, muncul selama step searching/offers.
  Widget _buildSearchingOverlay() {
    final hasTimeout = _order.timeoutAt != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (hasTimeout) _buildCountdownChip(),
          if (hasTimeout) const SizedBox(height: 18),
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Menyebar ke mitra terdekat…',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1A2240),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Mitra sedang melihat tawaranmu sebesar ${_formatRp(_currentBid)}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF4B5680),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountdownChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.navy.withValues(alpha: 0.15),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.timer_outlined,
            size: 14,
            color: AppColors.navy,
          ),
          const SizedBox(width: 6),
          Text(
            'Sisa waktu $_remainingLabel',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOffers(List<OrderOffer> sorted) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: sorted
            .map((o) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _OfferCard(
                    offer: _toUiOffer(o),
                    customerBid: widget.initialOrder.hargaAjuan,
                    onAccept: _accepting ? () {} : () => _onAccept(o),
                    onReject: () => _onReject(o),
                  ),
                ))
            .toList(growable: false),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      color: AppColors.bgWash,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.navy, AppColors.navyDark],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.25),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'TAWARANMU SEKARANG',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: Colors.white70,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatRp(_pendingBid),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                  // Selisih staging lokal vs tawaran yang sudah tersimpan
                  // di server — cuma tampil kalau ada perubahan belum
                  // di-commit, supaya user tahu tombol "Naikkan Tawaran"
                  // di bawah masih menunggu ditekan.
                  if (_pendingBid != _currentBid) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Tawaran tersimpan: ${_formatRp(_currentBid)}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white54,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: (_raisingHarga ||
                              _accepting ||
                              _timedOut ||
                              _cancellingForTimeout)
                          ? null
                          : _onPlus,
                      icon: const Icon(Icons.add, size: 18),
                      label: Text('Naikkan ${_formatRp(widget.step)}'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white38),
                        disabledForegroundColor: Colors.white38,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: (_raisingHarga || _pendingBid == _currentBid)
                          ? null
                          : _onCommitBid,
                      icon: Icon(
                        _raisingHarga
                            ? Icons.hourglass_top
                            : Icons.arrow_upward,
                        size: 18,
                      ),
                      label: Text(
                        _raisingHarga ? 'Mengirim…' : 'Naikkan Tawaran',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.navyDark,
                        disabledBackgroundColor:
                            AppColors.gold.withValues(alpha: 0.5),
                        disabledForegroundColor:
                            AppColors.navyDark.withValues(alpha: 0.5),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Tombol batal disembunyikan sementara (semua kategori order) —
            // keputusan 7 Agustus 2026, lihat
            // prompts/hapus-tombol-batal-order.md. Backend tetap hidup.
            if (AppConfig.tampilkanTombolBatalOrder) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _onCancel,
                child: const Text(
                  'Batalkan pencarian',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF4B5680),
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildExpiredContent() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
              Icons.timer_off_outlined,
              size: 44,
              color: AppColors.danger,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Waktu habis',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1A2240),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Belum ada mitra yang sambar tawaranmu. Coba naikkan harga sedikit — mitra di sekitar mungkin lagi mempertimbangkan.',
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
            child: ElevatedButton.icon(
              onPressed: widget.onCariLagi,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Coba Lagi dengan Harga Baru'),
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
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: widget.onCancel,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.navy,
                side: const BorderSide(color: AppColors.slate200),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Tutup'),
            ),
          ),
        ],
      ),
    );
  }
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

// ── Offer model — duplikasi dari form_order_screen.dart (class asli
// private, tidak bisa diimpor lintas file). form_order_screen.dart TIDAK
// diubah. ─────────────────────────────────────────────────────────────
class _Offer {
  final String id;
  final int zashaId;
  final String nama;
  final double rating;
  final int trips;
  final String kendaraan;
  final String plat;
  final Color warna;
  final int eta;
  final double jarak;
  final int deltaHarga;
  final String? avatarUrl;
  final double? jarakKm;
  final String? kotaSnippet;

  const _Offer({
    required this.id,
    required this.zashaId,
    required this.nama,
    required this.rating,
    required this.trips,
    required this.kendaraan,
    required this.plat,
    required this.warna,
    required this.eta,
    required this.jarak,
    required this.deltaHarga,
    this.avatarUrl,
    this.jarakKm,
    this.kotaSnippet,
  });

  int hargaWithBid(int bid) => bid + deltaHarga;
}

class _OfferCard extends StatelessWidget {
  final _Offer offer;
  final int customerBid;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _OfferCard({
    required this.offer,
    required this.customerBid,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final harga = offer.hargaWithBid(customerBid);
    final sama = offer.deltaHarga == 0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.slate200),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => ZashaReviewSheet.show(
                  context,
                  zashaId: offer.zashaId,
                  nama: offer.nama,
                  ratingAvg: offer.rating,
                  totalOrder: offer.trips,
                  avatarUrl: offer.avatarUrl,
                ),
                child: _OfferAvatar(offer: offer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            offer.nama,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1A2240),
                            ),
                          ),
                        ),
                        Text(
                          '${offer.trips} trip',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF8892B0),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.star,
                            size: 12, color: Color(0xFFD9A400)),
                        const SizedBox(width: 2),
                        Text(
                          offer.rating.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFD9A400),
                          ),
                        ),
                      ],
                    ),
                    if (offer.jarakKm != null || offer.kotaSnippet != null) ...[
                      const SizedBox(height: 4),
                      _OfferLocationRow(
                        jarakKm: offer.jarakKm,
                        kotaSnippet: offer.kotaSnippet,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: sama ? const Color(0xFFEAFBF1) : const Color(0xFFFFF8E2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        sama
                            ? 'SAMA DENGAN TAWARANMU'
                            : '+ ${_formatRp(offer.deltaHarga)} DARI TAWARANMU',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: sama
                              ? AppColors.success
                              : const Color(0xFFA07700),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _formatRp(harga),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1A2240),
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF4B5680),
                    side: const BorderSide(color: AppColors.slate200),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Tolak'),
                ),
                const SizedBox(width: 6),
                ElevatedButton(
                  onPressed: onAccept,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: sama ? AppColors.gold : AppColors.navy,
                    foregroundColor: sama ? AppColors.navyDark : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('Terima'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OfferAvatar extends StatelessWidget {
  final _Offer offer;
  const _OfferAvatar({required this.offer});

  @override
  Widget build(BuildContext context) {
    final url = offer.avatarUrl;
    final fallback = _Initial(nama: offer.nama, warna: offer.warna);
    if (url == null) return fallback;
    return ClipOval(
      child: SizedBox(
        width: 44,
        height: 44,
        child: CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.cover,
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  final String nama;
  final Color warna;
  const _Initial({required this.nama, required this.warna});

  @override
  Widget build(BuildContext context) {
    final ch = nama.isEmpty ? '?' : nama[0].toUpperCase();
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [warna, warna.withValues(alpha: 0.85)],
        ),
      ),
      child: Center(
        child: Text(
          ch,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
      ),
    );
  }
}

class _OfferLocationRow extends StatelessWidget {
  final double? jarakKm;
  final String? kotaSnippet;
  const _OfferLocationRow({required this.jarakKm, required this.kotaSnippet});

  @override
  Widget build(BuildContext context) {
    const dim = TextStyle(fontSize: 11, color: Color(0xFF8892B0));
    const iconColor = Color(0xFF8892B0);
    final hasJarak = jarakKm != null;
    final hasKota = kotaSnippet != null && kotaSnippet!.isNotEmpty;
    return Row(
      children: [
        if (hasJarak) ...[
          const Icon(Icons.place_outlined, size: 12, color: iconColor),
          const SizedBox(width: 3),
          Text(
            '${jarakKm!.toStringAsFixed(1).replaceAll('.', ',')} km',
            style: dim,
          ),
        ],
        if (hasJarak && hasKota) const SizedBox(width: 10),
        if (hasKota) ...[
          const Icon(Icons.location_city_outlined, size: 12, color: iconColor),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              'Dari $kotaSnippet',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: dim,
            ),
          ),
        ],
      ],
    );
  }
}

// _RadarPulseCompact (animasi pulse di dalam sheet) DIHAPUS — atas
// klarifikasi user, radar mestinya nempel ke peta seperti Gojek/inDrive,
// bukan jadi elemen di dalam bottom sheet. Animasinya sekarang
// `_RadarPulseOverlay` di order_flow_screen.dart, overlay di atas GoogleMap
// milik host.
