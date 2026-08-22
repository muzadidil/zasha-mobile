import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
// Peta tracking katalog memakai widget rute BERSAMA (case-28) — bukan lagi
// implementasi peta sendiri. Pola sama matched_screen.dart.
// `show` WAJIB — zasha_core juga mengekspor AppColors (palet GELAP) yang
// akan bentrok dengan AppColors milik zasha_mobile (palet TERANG).
import 'package:zasha_core/zasha_core.dart'
    show RouteTrackingMap, GayaTitikJemput, QuickReplyChips, QuickReview;

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/errors/user_friendly_error.dart';
import '../../../core/realtime/pusher_service.dart';
import '../../../theme/colors.dart';
import '../../../shared/providers/auth_provider.dart';
import '../order/data/bidding_repository.dart';
import '../order/domain/bidding_order.dart';
import '../order/widgets/nota_pdf.dart';

// ─── Screen ──────────────────────────────────────────────────────────────────

class JastipOrderScreen extends ConsumerStatefulWidget {
  final String uuid;

  const JastipOrderScreen({super.key, required this.uuid});

  @override
  ConsumerState<JastipOrderScreen> createState() => _JastipOrderScreenState();
}

class _JastipOrderScreenState extends ConsumerState<JastipOrderScreen>
    with WidgetsBindingObserver {
  BiddingOrder? _order;
  bool _loading = true;
  String? _error;

  // Generation token: _fetchStatus dipanggil dari banyak sumber tak
  // terkoordinasi (poll, Pusher event, resume, pull-refresh, aksi). Tanpa
  // guard, response lambat yg datang belakangan bisa overwrite status yg lebih
  // baru (UI mundur sepakat→nego sekejap). Hanya request ter-akhir-issued yg
  // boleh menulis state.
  int _fetchSeq = 0;

  bool _accepting = false;
  bool _rejecting = false;
  bool _cancelling = false;

  // Rating state
  int _bintang = 0;
  final _komentarCtrl = TextEditingController();
  bool _submittingRating = false;
  bool _ratingDone = false;
  String? _ratingError;

  /// Ulasan cepat yang sedang dipilih (mode radio, QuickReplyChips di
  /// zasha_core). Ikut ditulis ke _komentarCtrl — tidak ada kolom baru di
  /// backend, tetap satu string `komentar`.
  String? _ulasanCepat;

  /// Tap chip: isi/kosongkan kolom komentar tanpa menimpa teks yang
  /// diketik user secara manual (itu digeser ke baris bawah).
  void _pilihUlasanCepat(String? teks) {
    final manual = _komentarCtrl.text.trim() == (_ulasanCepat ?? '')
        ? ''
        : _komentarCtrl.text.trim();

    setState(() {
      _ulasanCepat = teks;
      _ratingError = null;
      _komentarCtrl.text = [?teks, if (manual.isNotEmpty) manual].join('\n');
      _komentarCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: _komentarCtrl.text.length),
      );
    });
  }

  StreamSubscription<OrderRealtimeEvent>? _pusherSub;

  // Dio instance untuk endpoint jastip terima/tolak ongkir
  final Dio _dio = ApiClient.createDio();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAndSubscribe();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pusherSub?.cancel();
    // Decrement ref-count channel di PusherService (ref-counted per-uuid).
    // Tanpa ini channel private-order.{uuid} + sub per-event + controller
    // bocor seumur app session. Sama pola dgn matched_screen.
    PusherService.instance.unsubscribeOrder(widget.uuid);
    _komentarCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _fetchStatus();
  }

  // ─── Data ────────────────────────────────────────────────────────────────

  Future<void> _loadAndSubscribe() async {
    await _fetchStatus();
    _subscribeRealtime();
  }

  Future<void> _fetchStatus() async {
    final reqId = ++_fetchSeq;
    try {
      final result = await ref
          .read(biddingRepositoryProvider)
          .getStatus(widget.uuid);
      // Hanya request terbaru yg boleh menulis state — drop kalau ada fetch
      // lain yg di-issue setelah ini (last-issued-wins, monoton maju).
      if (!mounted || reqId != _fetchSeq) return;
      setState(() {
        _order = result.order;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || reqId != _fetchSeq) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted || reqId != _fetchSeq) return;
      setState(() {
        _loading = false;
        _error = userFriendlyError(e);
      });
    }
  }

  void _subscribeRealtime() async {
    try {
      final stream = await PusherService.instance.subscribeOrder(widget.uuid);
      if (!mounted) {
        // Race: dispose() jalan selama await. dispose sudah unsubscribe sekali,
        // tapi subscribeOrder ini baru increment ref SETELAH itu → kompensasi
        // decrement biar refCount balance (sama pola matched_screen).
        PusherService.instance.unsubscribeOrder(widget.uuid);
        return;
      }
      _pusherSub = stream.listen(_onRealtimeEvent);
    } catch (_) {
      // Pusher gagal — refresh on-resume (didChangeAppLifecycleState) tetap
      // jadi jaring pengaman, tanpa loop polling.
    }
  }

  void _onRealtimeEvent(OrderRealtimeEvent event) {
    if (!mounted) return;
    switch (event) {
      case OrderStatusChangedEvent():
        _fetchStatus();
      case OrderSepakatEvent():
        _fetchStatus();
      case OrderBerjalanEvent():
        _fetchStatus();
      case RincianItemKatalogDikoreksiEvent():
        // Case-19 — kurir ajukan koreksi harga 1 item. Refetch status penuh
        // (bukan patch lokal) supaya `_order.jastipItems` konsisten dengan
        // server — banner koreksi diturunkan langsung dari state itu di
        // build(), bukan queue event terpisah (lebih tahan restart app
        // daripada pola _koreksiQueue di matched_screen.dart).
        _fetchStatus();
      default:
        break;
    }
  }

  // ─── Koreksi harga per item (case-19) ───────────────────────────────────

  bool _kunciTolakBusy = false;

  Future<void> _kunciItem(JastipItemRef item) async {
    setState(() => _kunciTolakBusy = true);
    try {
      await ref.read(biddingRepositoryProvider).kunciItem(widget.uuid, item.id);
      await _fetchStatus();
    } on ApiException catch (e) {
      if (!mounted) return;
      // 422 kemungkinan besar item sudah keburu dikunci (lazy-expiry server
      // duluan) — bukan error nyata, cukup refresh diam-diam.
      if (e.statusCode == 422) {
        await _fetchStatus();
      } else {
        _showError(e.message);
      }
    } catch (e) {
      if (!mounted) return;
      _showError(userFriendlyError(e));
    } finally {
      if (mounted) setState(() => _kunciTolakBusy = false);
    }
  }

  Future<void> _tolakItem(JastipItemRef item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tolak Item Ini?'),
        content: Text(
          '${item.nama} tidak akan dihitung di pesananmu. Item lain tetap lanjut.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Tolak', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _kunciTolakBusy = true);
    try {
      await ref.read(biddingRepositoryProvider).tolakItem(widget.uuid, item.id);
      await _fetchStatus();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 422) {
        await _fetchStatus();
      } else {
        _showError(e.message);
      }
    } catch (e) {
      if (!mounted) return;
      _showError(userFriendlyError(e));
    } finally {
      if (mounted) setState(() => _kunciTolakBusy = false);
    }
  }

  // ─── Aksi ────────────────────────────────────────────────────────────────

  Future<void> _terimaOngkir() async {
    setState(() => _accepting = true);
    try {
      await _dio.post(ApiEndpoints.jastipTerimaOngkir(widget.uuid));
      await _fetchStatus();
    } on DioException catch (e) {
      if (!mounted) return;
      _showError(_dioError(e, 'Gagal menerima ongkir.'));
    } catch (e) {
      if (!mounted) return;
      _showError(userFriendlyError(e));
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  Future<void> _tolakOngkir() async {
    setState(() => _rejecting = true);
    try {
      await _dio.post(ApiEndpoints.jastipTolakOngkir(widget.uuid));
      await _fetchStatus();
    } on DioException catch (e) {
      if (!mounted) return;
      _showError(_dioError(e, 'Gagal menolak ongkir.'));
    } catch (e) {
      if (!mounted) return;
      _showError(userFriendlyError(e));
    } finally {
      if (mounted) setState(() => _rejecting = false);
    }
  }

  Future<void> _batalkan() async {
    final confirmed = await _confirmCancel();
    if (!confirmed || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await ref
          .read(biddingRepositoryProvider)
          .cancelOrder(widget.uuid, 'Dibatalkan pelanggan');
      await _fetchStatus();
    } on ApiException catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } catch (e) {
      if (!mounted) return;
      _showError(userFriendlyError(e));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _submitRating() async {
    if (_bintang == 0) return;
    setState(() {
      _submittingRating = true;
      _ratingError = null;
    });
    try {
      await ref
          .read(biddingRepositoryProvider)
          .rateOrder(
            widget.uuid,
            bintang: _bintang,
            komentar: _komentarCtrl.text.trim().isEmpty
                ? null
                : _komentarCtrl.text.trim(),
          );
      if (!mounted) return;
      setState(() => _ratingDone = true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _ratingError = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _ratingError = userFriendlyError(e));
    } finally {
      if (mounted) setState(() => _submittingRating = false);
    }
  }

  Future<bool> _confirmCancel() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Batalkan order?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: const Text('Order yang dibatalkan tidak bisa dipulihkan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tidak'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Ya, batalkan',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  static String _dioError(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map) {
      // Laravel validator: { errors: { field: [msg] } } — ambil pesan pertama.
      final errors = data['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final first = errors.values.first;
        if (first is List && first.isNotEmpty) return first.first.toString();
      }
      if (data['message'] is String) return data['message'] as String;
    }
    return fallback;
  }

  // ─── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Layar ini bisa dimasuki via push (dari riwayat → stack utuh, back pop
    // balik ke riwayat) ATAU via go (dari cart → stack collapse 1 elemen,
    // back default = exit app). PopScope: kalau bisa pop, biarkan pop natural;
    // kalau stack collapsed, redirect ke /jastip (bukan keluar app).
    final canPop = context.canPop();
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        context.go('/jastip');
      },
      child: _buildBody(),
    );
  }

  AppBar _plainAppBar() => AppBar(
    backgroundColor: AppColors.navyDark,
    foregroundColor: Colors.white,
    title: const Text(
      'Order Jastip',
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
    elevation: 0,
  );

  Widget _buildBody() {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.bgWash,
        appBar: _plainAppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null && _order == null) {
      return Scaffold(
        backgroundColor: AppColors.bgWash,
        appBar: _plainAppBar(),
        body: _buildErrorState(),
      );
    }

    final order = _order!;

    // "Terima kasih" setelah submit rating — flag lokal transient, BUKAN
    // salah satu dari 6 status order, jadi tetap full-screen center tanpa
    // peta (sama seperti loading/error di atas).
    if (_ratingDone) {
      return Scaffold(
        backgroundColor: AppColors.bgWash,
        appBar: _plainAppBar(),
        body: _buildRatingDoneView(),
      );
    }

    // Order berhasil dimuat → gaya Gojek: peta full-screen + sheet geser,
    // sama pola dengan matched_screen.dart (order bidding biasa). Isi sheet
    // beralih per status via _statusContent, sama persis dengan branching
    // status yang dulu ada di sini.
    return _buildTrackingScaffold(order);
  }

  // ── Tampilan gaya Gojek (map full-screen + sheet) ─────────────────────────

  Widget _buildTrackingScaffold(BiddingOrder order) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Stack(
        children: [
          Positioned.fill(child: _JastipCustomerMap(order: order)),
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 4,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/jastip');
                  }
                },
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(
                    Icons.arrow_back_rounded,
                    color: AppColors.slate800,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
          _buildTrackingSheet(order),
        ],
      ),
    );
  }

  Widget _buildTrackingSheet(BiddingOrder order) {
    return DraggableScrollableSheet(
      initialChildSize: 0.40,
      minChildSize: 0.24,
      maxChildSize: 0.86,
      builder: (context, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: RefreshIndicator(
          onRefresh: _fetchStatus,
          child: ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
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
              // Case-19 — banner koreksi harga item, diturunkan LANGSUNG
              // dari state order (bukan queue event lokal) supaya tetap
              // konsisten walau app baru dibuka/di-resume setelah event
              // Pusher lewat. Tampil di ATAS konten status apa pun selama
              // masih ada item 'pending' — order bisa di status
              // sepakat/berjalan saat ini terjadi.
              for (final item
                  in (order.jastipItems ?? const <JastipItemRef>[]).where(
                    (it) => it.ajuanMasihPending,
                  ))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _KoreksiHargaBanner(
                    item: item,
                    busy: _kunciTolakBusy,
                    onKunci: () => _kunciItem(item),
                    onTolak: () => _tolakItem(item),
                  ),
                ),
              ..._statusContent(order),
            ],
          ),
        ),
      ),
    );
  }

  /// Isi sheet per status — sama persis branching yang dulu ada di
  /// `_buildBody()`, cuma sekarang tiap cabang return `List<Widget>` (isi
  /// konten kartu), bukan `Widget` Scaffold/ListView lengkap.
  List<Widget> _statusContent(BiddingOrder order) {
    final status = order.status;
    if (status == 'selesai') return _ratingContent();
    if (status == 'batal' || status == 'expired') {
      return _batalContent(order);
    }
    if (status == 'berjalan') return _berjalanContent(order);
    if (status == 'sepakat') return _sepakatContent(order);
    if (status == 'nego') {
      return order.menungguKurir
          ? _menungguKurirContent(order)
          : _negoContent(order);
    }
    return _mencariContent(order);
  }

  // ── mencari ───────────────────────────────────────────────────────────────

  List<Widget> _mencariContent(BiddingOrder order) => [
    _JastipTimeline(status: order.status),
    const SizedBox(height: 32),
    const Center(child: _PulsingIcon(icon: Icons.phone_in_talk_rounded)),
    const SizedBox(height: 24),
    const Text(
      'Menghubungi toko…',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.navyDark,
      ),
    ),
    const SizedBox(height: 8),
    const Text(
      'Toko sedang menyiapkan ongkir untuk ordermu.\nMohon tunggu sebentar.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 13, color: AppColors.slate400),
    ),
    const SizedBox(height: 40),
    _buildOrderSummaryCard(order),
    const SizedBox(height: 24),
    _CancelButton(loading: _cancelling, onTap: _batalkan),
  ];

  // ── nego → menunggu kurir ────────────────────────────────────────────────

  /// Ongkir sudah diterima pelanggan, tapi pemilik toko sedang mengantar
  /// pesanan lain sehingga order ditawarkan ke kurir terdekat.
  ///
  /// Sengaja TIDAK menampilkan tombol Terima/Tolak lagi — keputusan pelanggan
  /// sudah diambil dan harganya tidak berubah walau yang mengantar kurir lain.
  /// Tombol batal tetap ada supaya pelanggan tidak terkunci menunggu.
  List<Widget> _menungguKurirContent(BiddingOrder order) => [
    _JastipTimeline(status: order.status),
    const SizedBox(height: 32),
    const Center(child: _PulsingIcon(icon: Icons.delivery_dining_rounded)),
    const SizedBox(height: 24),
    const Text(
      'Mencari kurir…',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.navyDark,
      ),
    ),
    const SizedBox(height: 8),
    const Text(
      'Toko sedang mengantar pesanan lain, jadi pesananmu\n'
      'ditawarkan ke kurir terdekat. Ongkirmu tidak berubah.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 13, color: AppColors.slate400),
    ),
    const SizedBox(height: 40),
    _buildOrderSummaryCard(order),
    const SizedBox(height: 24),
    _CancelButton(loading: _cancelling, onTap: _batalkan),
  ];

  // ── nego ──────────────────────────────────────────────────────────────────

  List<Widget> _negoContent(BiddingOrder order) => [
    _JastipTimeline(status: order.status),
    const SizedBox(height: 8),
    _buildOrderSummaryCard(order),
    const SizedBox(height: 16),
    _buildRincianOngkirCard(
      order,
      ongkir: order.hargaAjuan,
      ongkirLabel: 'Ongkos kirim',
    ),
    const SizedBox(height: 16),
    Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _rejecting || _accepting ? null : _tolakOngkir,
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.danger),
              foregroundColor: AppColors.danger,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _rejecting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.danger,
                    ),
                  )
                : const Text(
                    'Tolak',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: ElevatedButton(
            onPressed: _accepting || _rejecting ? null : _terimaOngkir,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            child: _accepting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Terima Ongkir',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
          ),
        ),
      ],
    ),
    const SizedBox(height: 8),
    Center(
      child: TextButton(
        onPressed: _cancelling ? null : _batalkan,
        child: const Text(
          'Batalkan order',
          style: TextStyle(color: AppColors.slate400, fontSize: 12),
        ),
      ),
    ),
  ];

  /// Kartu rincian ongkir + harga produk + total — pola sama dipakai di
  /// nego, sepakat, dan berjalan (extract dari tampilan nego yang sudah ada).
  Widget _buildRincianOngkirCard(
    BiddingOrder order, {
    required int ongkir,
    required String ongkirLabel,
  }) {
    final produkTotal = _extractProdukTotal(order);
    final total = produkTotal != null ? produkTotal + ongkir : null;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_shipping_rounded,
                color: AppColors.gold,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Text(
                'Ongkir dari toko',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navyDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                ongkirLabel,
                style: const TextStyle(fontSize: 13, color: AppColors.slate600),
              ),
              Text(
                _rupiahFormat(ongkir),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyDark,
                ),
              ),
            ],
          ),
          if (produkTotal != null) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Harga produk',
                  style: TextStyle(fontSize: 13, color: AppColors.slate600),
                ),
                Text(
                  _rupiahFormat(produkTotal),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.slate600,
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
                Text(
                  _rupiahFormat(total!),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navyDark,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── berjalan ──────────────────────────────────────────────────────────────

  // TANPA PIN (dihapus 4 Agustus 2026, disamakan Gojek) — mitra konfirmasi
  // "pesanan selesai" cukup dengan tap manual di app-nya sendiri, tidak ada
  // kode yang perlu disebut pelanggan ke mitra lagi.
  List<Widget> _berjalanContent(BiddingOrder order) {
    return [
      _JastipTimeline(status: order.status),
      // Case-28 — kalau pesanan diambil dari beberapa warung, tunjukkan
      // kurir sudah sampai mana. Otomatis tidak tampil untuk order
      // 1 warung (mayoritas kasus).
      _ProgresTitikJemput(titik: order.titikJemput),
      const SizedBox(height: 24),
      Center(
        child: Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: AppColors.navyDark.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.shopping_bag_rounded,
            color: AppColors.navyDark,
            size: 44,
          ),
        ),
      ),
      const SizedBox(height: 16),
      const Text(
        'Mitra sedang belanja',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.navyDark,
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        'Mitra sedang belanja pesananmu.\nMohon tunggu sebentar.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, color: AppColors.slate400),
      ),
      const SizedBox(height: 16),
      _MultiPesananNotice(jumlah: order.pesananDibawa),
      const SizedBox(height: 8),
      if (_extractItems(order).isNotEmpty) ...[
        _RincianPesananCard(
          items: _extractItems(order),
          ongkir: order.hargaSepakat ?? order.hargaAjuan,
        ),
        const SizedBox(height: 16),
      ],
      const SizedBox(height: 16),
      _KontakMitraButtons(order: order),
      const SizedBox(height: 16),
      _buildOrderSummaryCard(order),
      const SizedBox(height: 16),
      _buildRincianOngkirCard(
        order,
        ongkir: order.hargaSepakat ?? order.hargaAjuan,
        ongkirLabel: 'Ongkir disepakati',
      ),
      const SizedBox(height: 16),
      _notaButton(order),
    ];
  }

  // ── sepakat ───────────────────────────────────────────────────────────────

  List<Widget> _sepakatContent(BiddingOrder order) {
    return [
      _JastipTimeline(status: order.status),
      const SizedBox(height: 16),
      Center(
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: AppColors.success.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.check_circle_rounded,
            color: AppColors.success,
            size: 44,
          ),
        ),
      ),
      const SizedBox(height: 12),
      const Text(
        'Order disepakati!',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.navyDark,
        ),
      ),
      const SizedBox(height: 4),
      const Text(
        'Mitra sedang menuju toko untuk mengambil produkmu.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, color: AppColors.slate400),
      ),
      const SizedBox(height: 16),
      _MultiPesananNotice(jumlah: order.pesananDibawa),
      const SizedBox(height: 8),
      if (_extractItems(order).isNotEmpty) ...[
        _RincianPesananCard(
          items: _extractItems(order),
          ongkir: order.hargaSepakat ?? order.hargaAjuan,
        ),
        const SizedBox(height: 16),
      ],
      const SizedBox(height: 16),
      _KontakMitraButtons(order: order),
      const SizedBox(height: 16),
      _buildOrderSummaryCard(order),
      const SizedBox(height: 16),
      _buildRincianOngkirCard(
        order,
        ongkir: order.hargaSepakat ?? order.hargaAjuan,
        ongkirLabel: 'Ongkir disepakati',
      ),
      const SizedBox(height: 16),
      _notaButton(order),
    ];
  }

  // ── selesai → form rating ─────────────────────────────────────────────────

  List<Widget> _ratingContent() {
    return [
      const _JastipTimeline(status: 'selesai'),
      const SizedBox(height: 16),
      Center(
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: AppColors.gold.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.star_rounded,
            color: AppColors.gold,
            size: 44,
          ),
        ),
      ),
      const SizedBox(height: 12),
      const Text(
        'Order selesai!',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.navyDark,
        ),
      ),
      const SizedBox(height: 4),
      const Text(
        'Beri rating untuk mitra kamu.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, color: AppColors.slate400),
      ),
      const SizedBox(height: 28),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(5, (i) {
          final filled = i < _bintang;
          return GestureDetector(
            // Ganti bintang → daftar ulasan cepat ikut berubah, jadi
            // pilihan lama dibatalkan (bisa jadi tidak ada di daftar baru).
            onTap: () {
              setState(() => _bintang = i + 1);
              _pilihUlasanCepat(null);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Icon(
                filled ? Icons.star_rounded : Icons.star_outline_rounded,
                color: AppColors.gold,
                size: 40,
              ),
            ),
          );
        }),
      ),
      const SizedBox(height: 16),
      QuickReplyChips(
        options: QuickReview.untukMitra(_bintang),
        selected: _ulasanCepat,
        enabled: !_submittingRating,
        onSelected: _pilihUlasanCepat,
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _komentarCtrl,
        maxLines: 3,
        maxLength: 500,
        decoration: InputDecoration(
          hintText: 'Komentar (opsional)',
          hintStyle: TextStyle(
            color: AppColors.slate400.withValues(alpha: 0.7),
          ),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.slate200),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.slate200),
          ),
        ),
      ),
      if (_ratingError != null) ...[
        const SizedBox(height: 8),
        Text(
          _ratingError!,
          style: const TextStyle(color: AppColors.danger, fontSize: 12),
        ),
      ],
      const SizedBox(height: 16),
      ElevatedButton(
        onPressed: (_bintang == 0 || _submittingRating) ? null : _submitRating,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.navyDark,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 0,
        ),
        child: _submittingRating
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Text(
                'Kirim Rating',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: () => context.go('/riwayat'),
        child: const Text('Lewati'),
      ),
    ];
  }

  Widget _buildRatingDoneView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.favorite_rounded,
              color: AppColors.danger,
              size: 64,
            ),
            const SizedBox(height: 16),
            const Text(
              'Terima kasih!',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Ratingmu membantu mitra berkembang.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.slate600),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => context.go('/home'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navyDark,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Kembali ke Beranda',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── batal / expired ───────────────────────────────────────────────────────

  List<Widget> _batalContent(BiddingOrder order) => [
    const SizedBox(height: 16),
    Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cancel_rounded, color: AppColors.danger, size: 64),
          const SizedBox(height: 16),
          Text(
            order.status == 'expired' ? 'Order expired' : 'Order dibatalkan',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.navyDark,
            ),
          ),
          if (order.batalReason != null && order.batalReason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              order.batalReason!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.slate600, fontSize: 13),
            ),
          ],
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: () => context.go('/jastip'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navyDark,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Pesan lagi',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  ];

  // ── error state ───────────────────────────────────────────────────────────

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: AppColors.slate400,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              _error ?? 'Gagal memuat status order.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.slate600),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _loading = true;
                  _error = null;
                });
                _loadAndSubscribe();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navyDark,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }

  // ── ringkasan order ───────────────────────────────────────────────────────

  Widget _buildOrderSummaryCard(BiddingOrder order) {
    final items = _extractItems(order);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.shopping_bag_rounded,
                color: AppColors.navyDark,
                size: 16,
              ),
              SizedBox(width: 8),
              Text(
                'Ringkasan Pesanan',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isNotEmpty)
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${item.qty}× ${item.nama}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.navyDark,
                        ),
                      ),
                    ),
                    Text(
                      _rupiahFormat(_itemSubtotal(item)),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.slate600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (order.deskripsi != null && order.deskripsi!.isNotEmpty)
            Text(
              order.deskripsi!,
              style: const TextStyle(fontSize: 13, color: AppColors.slate600),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          if (order.alamat.isNotEmpty) ...[
            const Divider(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  color: AppColors.slate400,
                  size: 14,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    order.alamat,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.slate600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Tombol download nota PDF — dipakai view sepakat & berjalan.
  Widget _notaButton(BiddingOrder order) {
    return OutlinedButton.icon(
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        final nama = ref.read(authProvider).user?.nama ?? '';
        try {
          await exportPelangganNotaPdf(order: order, pelangganNama: nama);
        } catch (_) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Gagal membuat PDF nota. Coba lagi.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      },
      icon: const Icon(
        Icons.picture_as_pdf_outlined,
        size: 18,
        color: AppColors.gold,
      ),
      label: const Text(
        'Download Nota PDF',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.navy,
        ),
      ),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.slate200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────

  List<_ItemVm> _extractItems(BiddingOrder order) {
    try {
      final rincian = order.rincian;
      if (rincian is List) {
        return rincian
            .whereType<Map<String, dynamic>>()
            .map(
              (m) => _ItemVm(
                nama: (m['nama'] as String?) ?? (m['name'] as String?) ?? '—',
                harga:
                    (m['harga'] as num?)?.toInt() ??
                    (m['price'] as num?)?.toInt() ??
                    0,
                qty: (m['qty'] as num?)?.toInt() ?? 1,
                varians: (m['varians'] is List)
                    ? (m['varians'] as List)
                          .whereType<Map<String, dynamic>>()
                          .map(
                            (v) => _VarianVm(
                              namaGroup: (v['nama_group'] as String?) ?? '',
                              namaVarian: (v['nama_varian'] as String?) ?? '',
                              subopsi: v['subopsi'] as String?,
                              tambahHarga:
                                  (v['tambah_harga'] as num?)?.toDouble() ?? 0,
                            ),
                          )
                          .toList()
                    : const [],
              ),
            )
            .toList();
      }
    } catch (_) {}
    return [];
  }

  int? _extractProdukTotal(BiddingOrder order) {
    final items = _extractItems(order);
    if (items.isEmpty) return null;
    return items.fold<int>(0, (sum, i) => sum + _itemSubtotal(i));
  }

  /// Subtotal 1 item TERMASUK tambahan harga varian (mis. "M Large
  /// +Rp25.000") — tanpa ini kartu "Ringkasan Pesanan" (mencari/nego/
  /// sepakat/berjalan) menampilkan harga dasar produk saja, padahal
  /// pelanggan sudah bayar varian di checkout. `_RincianItemRow` sudah
  /// menghitung ini dengan benar; helper ini menyamakan kartu lain.
  static int _itemSubtotal(_ItemVm item) {
    final tambahHargaVarian = item.varians.fold<double>(
      0,
      (s, v) => s + v.tambahHarga,
    );
    return ((item.harga + tambahHargaVarian) * item.qty).round();
  }

  static String _rupiahFormat(int amount) {
    final s = amount.toString();
    final buf = StringBuffer('Rp ');
    final mod = s.length % 3;
    for (int i = 0; i < s.length; i++) {
      if (i != 0 && (i - mod) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}

// ─── Peta full-screen (toko + pelanggan + mitra live) ─────────────────────

/// Peta full-screen di belakang sheet — marker toko/asal (dari
/// `order.jastipToko`/`alamat_pickup_*`), pelanggan (`order.lokasiLat/
/// lokasiLng` — selalu ada), dan mitra (kuning, `order.mitraLocation`, cuma
/// kalau mitra sudah bergerak). Rute Google Directions (proxy backend
/// `placesRepositoryProvider.directions`, sama sumber dgn OrderFormContent/
/// OrderMatchedContent) — mitra→pelanggan kalau mitra sudah ada (leg toko
/// sudah lewat), atau toko→pelanggan sebagai preview kalau belum ada mitra.
/// SENGAJA BUKAN OSRM lagi (dulu `routeRepositoryProvider`, public demo
/// server) — rutenya sering "nyasar"/bentuknya aneh dan gaya visualnya beda
/// dari jastip custom/ojek/kurir. Style (garis hitam + icon origin/finish)
/// disamakan persis dengan `OrderFlowMap`/`OrderMatchedContent` supaya
/// pelanggan lihat satu bahasa visual konsisten di semua jenis order.
/// Throttle refetch rute: copy pola `matched_screen._maybeUpdateRoute`
/// (≥100m ATAU ≥20 detik).
/// Peta tracking order jastip KATALOG (sisi pelanggan).
///
/// Case-28: dulu ini implementasi peta SENDIRI (~240 baris: fetch rute
/// sendiri, marker sendiri, kamera sendiri, DAN polyline garis putus-putus
/// fallback). Itu membuatnya jadi implementasi peta KEEMPAT di proyek ini,
/// dan gayanya sudah menyimpang dari gaya kanonik — garis putus-putus
/// justru sudah dihapus dari sisi driver di
/// [[bug-3-polyline-driver-warna-navy-bukan-hitam]] supaya seragam.
///
/// Sekarang delegasi penuh ke [RouteTrackingMap] (zasha_core) — widget
/// yang sama dipakai driver & layar tracking pelanggan lain. Efeknya:
/// satu sumber kebenaran polyline (solid hitam, tanpa fallback dash),
/// dukungan N titik jemput gratis, dan tidak ada lagi peta keempat yang
/// bisa menyimpang sendiri.
class _JastipCustomerMap extends StatelessWidget {
  final BiddingOrder order;
  const _JastipCustomerMap({required this.order});

  @override
  Widget build(BuildContext context) {
    final mapBottomPad = MediaQuery.of(context).size.height * 0.40;
    final pelanggan = LatLng(order.lokasiLat, order.lokasiLng);

    // Case-28 — N titik jemput (1 toko bisa punya banyak warung).
    // Fallback berlapis untuk order lama / backend lama:
    //   titik_jemput[]  →  alamat_pickup (anchor tunggal)  →  lokasi toko.
    final titik = order.titikJemput ?? const <JastipTitikJemput>[];
    final waypoints = <LatLng>[];
    final labels = <String>[];

    if (titik.isNotEmpty) {
      for (final t in titik) {
        waypoints.add(LatLng(t.lat, t.lng));
        labels.add(t.label);
      }
    } else {
      final pickupLat = order.alamatPickupLat;
      final pickupLng = order.alamatPickupLng;
      if (pickupLat != null && pickupLng != null) {
        waypoints.add(LatLng(pickupLat, pickupLng));
        labels.add('Toko');
      } else {
        final toko = order.jastipToko;
        if (toko != null) {
          waypoints.add(LatLng(toko.lat, toko.lng));
          labels.add('Toko');
        }
      }
    }

    waypoints.add(pelanggan);
    labels.add('Lokasimu');

    final loc = order.mitraLocation;
    final mitra = loc == null ? null : LatLng(loc.lat, loc.lng);

    return RouteTrackingMap(
      waypoints: waypoints,
      // Tiap titik jemput = bendera kotak-kotak, tujuan akhir = papan
      // FINISH (keputusan pemilik produk 22 Agustus 2026, case-28 §6b).
      gayaTitikJemput: GayaTitikJemput.bendera,
      labels: labels,
      driverLocation: mitra,
      showDriverMarker: true,
      animateDriverMarker: true,
      showMyLocationDot: false,
      padding: EdgeInsets.only(bottom: mapBottomPad),
      initialZoom: 15,
    );
  }
}

// ─── Reusable Widgets ─────────────────────────────────────────────────────────

/// Timeline progress 5 tahap gaya Shopee untuk order jastip.
/// Ditampilkan di atas konten tiap view — tidak menggantikan view apapun.
class _JastipTimeline extends StatelessWidget {
  final String status;

  const _JastipTimeline({required this.status});

  // Label singkat supaya tidak terpotong di HP kecil.
  static const _stages = [
    (label: 'Hubungi\nToko', statuses: ['mencari']),
    (label: 'Nego\nOngkir', statuses: ['nego']),
    (label: 'Diambil', statuses: ['sepakat']),
    (label: 'Diproses', statuses: ['berjalan']),
    (label: 'Selesai', statuses: ['selesai']),
  ];

  int get _activeIndex {
    final order = ['mencari', 'nego', 'sepakat', 'berjalan', 'selesai'];
    final idx = order.indexOf(status.toLowerCase());
    return idx < 0 ? 0 : idx;
  }

  @override
  Widget build(BuildContext context) {
    final active = _activeIndex;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < _stages.length; i++) ...[
            _StageNode(
              label: _stages[i].label,
              done: i < active || (i == active && active == _stages.length - 1),
              active: i == active && active < _stages.length - 1,
            ),
            if (i < _stages.length - 1)
              Expanded(
                child: Padding(
                  // Align garis ke tengah lingkaran 26px: (26/2) - lineHeight/2 = 12
                  padding: const EdgeInsets.only(top: 12),
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      color: i < active ? AppColors.navy : AppColors.slate200,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _StageNode extends StatelessWidget {
  final String label;
  // done = tahap SUDAH TERLEWATI (sebelum active). active = tahap SEDANG.
  final bool done;
  final bool active;

  const _StageNode({
    required this.label,
    required this.done,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Lingkaran utama
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // Selesai: navy solid. Aktif: navy + ring gold tipis.
              // Belum: putih + border abu.
              color: (done || active) ? AppColors.navy : Colors.white,
              border: active
                  ? Border.all(color: AppColors.gold, width: 2.5)
                  : done
                  ? null
                  : Border.all(color: AppColors.slate200, width: 1.5),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.25),
                        blurRadius: 6,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: done
                ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                : active
                ? Center(
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.gold,
                      ),
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 5),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              height: 1.25,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active
                  ? AppColors.navyDark
                  : done
                  ? AppColors.slate600
                  : AppColors.slate400,
            ),
          ),
        ],
      ),
    );
  }
}

class _PulsingIcon extends StatefulWidget {
  final IconData icon;
  const _PulsingIcon({required this.icon});

  @override
  State<_PulsingIcon> createState() => _PulsingIconState();
}

class _PulsingIconState extends State<_PulsingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _scale = Tween<double>(
      begin: 0.85,
      end: 1.15,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 88,
        height: 88,
        decoration: BoxDecoration(
          color: AppColors.navyDark.withValues(alpha: 0.08),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.phone_in_talk_rounded,
          color: AppColors.navyDark,
          size: 44,
        ),
      ),
    );
  }
}

// Tombol Chat & Telepon ke mitra — pola SAMA dengan MatchedScreen
// (matched_screen.dart baris 568-623), di-extract jadi widget reusable
// supaya bisa dipakai di _sepakatContent DAN _berjalanContent tanpa
// duplikasi. Data (order.zasha.hp, order.id) sudah tersedia di response
// API jastip — TIDAK perlu perubahan backend.
class _KontakMitraButtons extends StatelessWidget {
  final BiddingOrder order;
  const _KontakMitraButtons({required this.order});

  Future<void> _telepon(BuildContext context) async {
    final hp = order.zasha?.hp;
    if (hp == null || hp.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor mitra belum tersedia.')),
      );
      return;
    }
    final uri = Uri.parse('tel:$hp');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak bisa membuka aplikasi telepon.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            // Chat in-app (Pusher cloud, terpisah dari Reverb). order.id
            // wajib > 0; kalau 0 (backend tidak kirim) tombol disable.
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
            onPressed: () => _telepon(context),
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
    );
  }
}

/// Nota rincian pesanan — tampil di atas banner PIN supaya pelanggan bisa
/// cek barang (termasuk varian per item) sebelum kasih PIN ke mitra.
/// Expand/collapse, default terbuka. Cuma tampil kalau order punya item
/// jastip produk (`items.isNotEmpty`) — order bidding biasa tanpa item
/// tidak render section ini sama sekali (lihat pemanggil).
class _RincianPesananCard extends StatefulWidget {
  final List<_ItemVm> items;
  final int ongkir;
  const _RincianPesananCard({required this.items, required this.ongkir});

  @override
  State<_RincianPesananCard> createState() => _RincianPesananCardState();
}

class _RincianPesananCardState extends State<_RincianPesananCard> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final totalProduk = widget.items.fold<int>(
      0,
      (sum, it) =>
          sum +
          ((it.harga +
                      it.varians.fold<double>(0, (s, v) => s + v.tambahHarga)) *
                  it.qty)
              .round(),
    );
    final grandTotal = totalProduk + widget.ongkir;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(
                    Icons.receipt_long_rounded,
                    color: AppColors.navy,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Rincian Pesanan',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.navy,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < widget.items.length; i++) ...[
                    if (i > 0) const SizedBox(height: 14),
                    _RincianItemRow(item: widget.items[i]),
                  ],
                  const Divider(height: 28),
                  _RincianTotalRow(label: 'Total Produk', value: totalProduk),
                  const SizedBox(height: 6),
                  _RincianTotalRow(label: 'Ongkir', value: widget.ongkir),
                  const SizedBox(height: 10),
                  _RincianTotalRow(
                    label: 'Grand Total',
                    value: grandTotal,
                    emphasize: true,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RincianItemRow extends StatelessWidget {
  final _ItemVm item;
  const _RincianItemRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final subtotal = _JastipOrderScreenState._itemSubtotal(item);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                item.nama,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyDark,
                ),
              ),
            ),
            Text(
              '×${item.qty}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.slate600,
              ),
            ),
          ],
        ),
        for (final v in item.varians)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              v.tambahHarga > 0
                  ? '${v.namaGroup}: ${v.label} (+${_JastipOrderScreenState._rupiahFormat(v.tambahHarga.round())})'
                  : '${v.namaGroup}: ${v.label}',
              style: const TextStyle(fontSize: 12, color: AppColors.slate600),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Subtotal: ${_JastipOrderScreenState._rupiahFormat(subtotal)}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.slate800,
            ),
          ),
        ),
      ],
    );
  }
}

class _RincianTotalRow extends StatelessWidget {
  final String label;
  final int value;
  final bool emphasize;
  const _RincianTotalRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: emphasize ? 14 : 13,
            fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
            color: emphasize ? AppColors.navy : AppColors.slate600,
          ),
        ),
        Text(
          _JastipOrderScreenState._rupiahFormat(value),
          style: TextStyle(
            fontSize: emphasize ? 16 : 13,
            fontWeight: emphasize ? FontWeight.w800 : FontWeight.w700,
            color: emphasize ? AppColors.navy : AppColors.navyDark,
          ),
        ),
      ],
    );
  }
}

/// Info "kurir membawa N pesanan sekaligus" — HANYA tampil kalau N > 1.
///
/// Kurir boleh menerima beberapa pesanan dari toko yang SAMA lalu mengantar
/// satu per satu (multi-order satu toko). Tanpa info ini pelanggan yang
/// diantar belakangan melihat kurirnya menjauh/memutar di peta dan mengira
/// pesanannya diabaikan — sumber komplain yang gampang dicegah.
///
/// SENGAJA tidak menyebut nomor antrean: kurir bebas memilih urutan antar
/// sesuai kondisi jalan, jadi nomor apa pun yang dijanjikan pasti sering
/// meleset dan justru memperburuk kepercayaan.
class _MultiPesananNotice extends StatelessWidget {
  final int jumlah;
  const _MultiPesananNotice({required this.jumlah});

  @override
  Widget build(BuildContext context) {
    if (jumlah <= 1) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.delivery_dining_rounded,
            color: AppColors.navy,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Kurir membawa $jumlah pesanan sekaligus dan mengantar '
              'satu per satu. Rutenya bisa terlihat memutar.',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.navyDark,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Case-28 — progres kurir keliling warung, sisi PELANGGAN.
///
/// Hanya tampil kalau pesanan diambil dari LEBIH DARI SATU warung. Untuk
/// order 1 warung (mayoritas), widget ini otomatis tidak menampilkan apa
/// pun supaya layar tidak jadi ramai tanpa alasan.
class _ProgresTitikJemput extends StatelessWidget {
  final List<JastipTitikJemput>? titik;
  const _ProgresTitikJemput({required this.titik});

  @override
  Widget build(BuildContext context) {
    final t = titik ?? const <JastipTitikJemput>[];
    if (t.length < 2) return const SizedBox.shrink();

    final sudah = t.where((e) => e.sudahMampir).length;
    final tuntas = sudah == t.length;

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.navyDark.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.navyDark.withValues(alpha: 0.10)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.storefront_rounded,
                  size: 17,
                  color: AppColors.navyDark,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tuntas
                        ? 'Semua barang sudah diambil'
                        : 'Diambil dari ${t.length} warung',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate800,
                    ),
                  ),
                ),
                Text(
                  '$sudah/${t.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: tuntas ? AppColors.success : AppColors.navyDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final e in t)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      e.sudahMampir
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 15,
                      color: e.sudahMampir
                          ? AppColors.success
                          : AppColors.slate400,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        e.label,
                        style: TextStyle(
                          fontSize: 12,
                          color: e.sudahMampir
                              ? AppColors.slate400
                              : AppColors.slate800,
                          fontWeight: e.sudahMampir
                              ? FontWeight.w500
                              : FontWeight.w600,
                          decoration: e.sudahMampir
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: AppColors.slate400,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Case-19 — banner ajuan koreksi harga 1 item dari kurir yang lagi
/// belanja. BEDA dari pola case-32 (Jastip Custom, `matched_screen.dart`
/// `_buildKoreksiBanner`): PUNYA tombol Tolak eksplisit (case-19 §3
/// mensyaratkan approve/reject per item, bukan cuma diam/kunci).
class _KoreksiHargaBanner extends StatelessWidget {
  final JastipItemRef item;
  final bool busy;
  final VoidCallback onKunci;
  final VoidCallback onTolak;

  const _KoreksiHargaBanner({
    required this.item,
    required this.busy,
    required this.onKunci,
    required this.onTolak,
  });

  static String _rupiah(int amount) {
    final s = amount.toString();
    final buf = StringBuffer('Rp ');
    final mod = s.length % 3;
    for (int i = 0; i < s.length; i++) {
      if (i != 0 && (i - mod) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final hargaBaru = item.hargaAjuan ?? item.harga;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: Colors.orange,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Kurir ajukan harga baru untuk "${item.nama}"',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${_rupiah(item.harga)} → ${_rupiah(hargaBaru)}  (×${item.qty})',
            style: const TextStyle(fontSize: 13, color: AppColors.slate600),
          ),
          const SizedBox(height: 2),
          const Text(
            'Diam saja = otomatis disepakati dalam 60 detik.',
            style: TextStyle(fontSize: 11, color: AppColors.slate400),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : onTolak,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                  ),
                  child: const Text('Tolak'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: busy ? null : onKunci,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                  ),
                  child: const Text('Kunci Harga Ini'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CancelButton extends StatelessWidget {
  final bool loading;
  final VoidCallback onTap;
  const _CancelButton({required this.loading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: loading ? null : onTap,
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.danger),
        foregroundColor: AppColors.danger,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: loading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.danger,
              ),
            )
          : const Text(
              'Batalkan Order',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
    );
  }
}

// ─── Internal VM ─────────────────────────────────────────────────────────────

class _ItemVm {
  final String nama;
  final int harga;
  final int qty;
  final List<_VarianVm> varians;
  const _ItemVm({
    required this.nama,
    required this.harga,
    required this.qty,
    this.varians = const [],
  });
}

/// Snapshot 1 varian terpilih dalam item order (nama grup + nama pilihan +
/// tambahan harga), dari field `varians` di `jastip_items` (backend
/// BiddingPresenter::order() — sama shape yang sudah diekspos ke mitra).
class _VarianVm {
  final String namaGroup;
  final String namaVarian;
  final String? subopsi;
  final double tambahHarga;
  const _VarianVm({
    required this.namaGroup,
    required this.namaVarian,
    this.subopsi,
    this.tambahHarga = 0,
  });

  /// "Saos (2 sendok)" kalau ada snapshot sub-opsi.
  String get label => subopsi == null ? namaVarian : '$namaVarian ($subopsi)';
}
