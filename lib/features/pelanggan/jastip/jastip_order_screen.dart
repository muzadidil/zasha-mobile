import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/errors/user_friendly_error.dart';
import '../../../core/realtime/pusher_service.dart';
import '../../../shared/constants/dark_map_style.dart';
import '../../../shared/constants/neon_route_style.dart';
import '../../../shared/constants/zasha_marker_icon.dart';
import '../../../theme/colors.dart';
import '../../../shared/providers/auth_provider.dart';
import '../order/data/bidding_repository.dart';
import '../order/data/route_repository.dart';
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
      final stream =
          await PusherService.instance.subscribeOrder(widget.uuid);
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
        // Retry sekali setelah delay singkat — absorb race read-after-write
        // (PIN bisa belum ter-persist saat event sampai). TIDAK ada loop
        // polling lagi, tapi tetap penuhi janji teks _PinUnavailableNotice
        // ("akan otomatis diperbarui") kalau fetch pertama dapat PIN null.
        _fetchStatus();
        Future<void>.delayed(const Duration(seconds: 2), () {
          if (mounted && _order?.pin == null) _fetchStatus();
        });
      case OrderBerjalanEvent():
        _fetchStatus();
      default:
        break;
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
      await ref.read(biddingRepositoryProvider).rateOrder(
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
        title: const Text('Batalkan order?',
            style: TextStyle(fontWeight: FontWeight.w700)),
        content: const Text('Order yang dibatalkan tidak bisa dipulihkan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tidak'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, batalkan',
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: AppColors.danger,
        behavior: SnackBarBehavior.floating,
      ));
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
        title: const Text('Order Jastip',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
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
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: _rejecting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.danger),
                      )
                    : const Text('Tolak',
                        style: TextStyle(fontWeight: FontWeight.w700)),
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
                      borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: _accepting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Terima Ongkir',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _cancelling ? null : _batalkan,
            child: const Text('Batalkan order',
                style: TextStyle(color: AppColors.slate400, fontSize: 12)),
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
              const Icon(Icons.local_shipping_rounded,
                  color: AppColors.gold, size: 18),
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
              Text(ongkirLabel,
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.slate600)),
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
                const Text('Harga produk',
                    style: TextStyle(fontSize: 13, color: AppColors.slate600)),
                Text(_rupiahFormat(produkTotal),
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.slate600)),
              ],
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyDark)),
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

  // PIN tetap WAJIB tampil di status berjalan — mitra baru minta PIN ke
  // pelanggan saat serah barang DI status ini (sesuai flow jastip:
  // sepakat → [Proses Belanja] → berjalan → [mitra minta PIN] → selesai).
  // Backend OrderApiController::buildOrderPayload() sudah include field
  // `pin` untuk status sepakat DAN berjalan — lihat perubahan terkait.
  List<Widget> _berjalanContent(BiddingOrder order) {
    final pin = order.pin;
    final hasPinData = pin != null && pin.isNotEmpty;

    return [
      _JastipTimeline(status: order.status),
      const SizedBox(height: 24),
      Center(
        child: Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: AppColors.navyDark.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.shopping_bag_rounded,
              color: AppColors.navyDark, size: 44),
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
      if (hasPinData) _PinBanner(pin: pin) else const _PinUnavailableNotice(),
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
    final pin = order.pin;
    final hasPinData = pin != null && pin.isNotEmpty;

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
          child: const Icon(Icons.check_circle_rounded,
              color: AppColors.success, size: 44),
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
      if (hasPinData) _PinBanner(pin: pin) else const _PinUnavailableNotice(),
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
            child: const Icon(Icons.star_rounded,
                color: AppColors.gold, size: 44),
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
              onTap: () => setState(() => _bintang = i + 1),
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
        const SizedBox(height: 20),
        TextField(
          controller: _komentarCtrl,
          maxLines: 3,
          maxLength: 500,
          decoration: InputDecoration(
            hintText: 'Komentar (opsional)',
            hintStyle:
                TextStyle(color: AppColors.slate400.withValues(alpha: 0.7)),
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
          Text(_ratingError!,
              style: const TextStyle(color: AppColors.danger, fontSize: 12)),
        ],
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: (_bintang == 0 || _submittingRating) ? null : _submitRating,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.navyDark,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            elevation: 0,
          ),
          child: _submittingRating
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Text('Kirim Rating',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)),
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
            const Icon(Icons.favorite_rounded,
                color: AppColors.danger, size: 64),
            const SizedBox(height: 16),
            const Text(
              'Terima kasih!',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navyDark),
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
                    horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Kembali ke Beranda',
                  style: TextStyle(fontWeight: FontWeight.w700)),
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
              const Icon(Icons.cancel_rounded,
                  color: AppColors.danger, size: 64),
              const SizedBox(height: 16),
              Text(
                order.status == 'expired'
                    ? 'Order expired'
                    : 'Order dibatalkan',
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark),
              ),
              if (order.batalReason != null &&
                  order.batalReason!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  order.batalReason!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.slate600, fontSize: 13),
                ),
              ],
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: () => context.go('/jastip'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navyDark,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 32, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Pesan lagi',
                    style: TextStyle(fontWeight: FontWeight.w700)),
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
            const Icon(Icons.cloud_off_rounded,
                color: AppColors.slate400, size: 48),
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
                    borderRadius: BorderRadius.circular(12)),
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
              Icon(Icons.shopping_bag_rounded,
                  color: AppColors.navyDark, size: 16),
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
            ...items.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item.qty}× ${item.nama}',
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.navyDark),
                        ),
                      ),
                      Text(
                        _rupiahFormat(item.harga * item.qty),
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.slate600),
                      ),
                    ],
                  ),
                ))
          else if (order.deskripsi != null && order.deskripsi!.isNotEmpty)
            Text(
              order.deskripsi!,
              style: const TextStyle(
                  fontSize: 13, color: AppColors.slate600),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          if (order.alamat.isNotEmpty) ...[
            const Divider(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.location_on_rounded,
                    color: AppColors.slate400, size: 14),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    order.alamat,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.slate600),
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
      icon: const Icon(Icons.picture_as_pdf_outlined,
          size: 18, color: AppColors.gold),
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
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
            .map((m) => _ItemVm(
                  nama: (m['nama'] as String?) ??
                      (m['name'] as String?) ??
                      '—',
                  harga: (m['harga'] as num?)?.toInt() ??
                      (m['price'] as num?)?.toInt() ??
                      0,
                  qty: (m['qty'] as num?)?.toInt() ?? 1,
                  varians: (m['varians'] is List)
                      ? (m['varians'] as List)
                          .whereType<Map<String, dynamic>>()
                          .map((v) => _VarianVm(
                                namaGroup: (v['nama_group'] as String?) ?? '',
                                namaVarian: (v['nama_varian'] as String?) ?? '',
                                subopsi: v['subopsi'] as String?,
                                tambahHarga:
                                    (v['tambah_harga'] as num?)?.toDouble() ??
                                        0,
                              ))
                          .toList()
                      : const [],
                ))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  int? _extractProdukTotal(BiddingOrder order) {
    final items = _extractItems(order);
    if (items.isEmpty) return null;
    return items.fold<int>(0, (sum, i) => sum + i.harga * i.qty);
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

/// Peta full-screen di belakang sheet — marker toko (oranye, dari
/// `order.jastipToko`), pelanggan (merah, `order.lokasiLat/lokasiLng` —
/// selalu ada), dan mitra (kuning, `order.mitraLocation`, cuma kalau mitra
/// sudah bergerak). Rute OSRM: mitra→pelanggan kalau mitra sudah ada
/// (leg toko sudah lewat), atau toko→pelanggan sebagai preview kalau
/// belum ada mitra — `RouteRepository.getRoute` cuma terima 2 titik (lihat
/// `../order/data/route_repository.dart`), sama yang dipakai
/// `matched_screen.dart`. Throttle refetch rute: copy pola
/// `matched_screen._maybeUpdateRoute` (≥100m ATAU ≥20 detik).
class _JastipCustomerMap extends ConsumerStatefulWidget {
  final BiddingOrder order;
  const _JastipCustomerMap({required this.order});

  @override
  ConsumerState<_JastipCustomerMap> createState() =>
      _JastipCustomerMapState();
}

class _JastipCustomerMapState extends ConsumerState<_JastipCustomerMap> {
  gmaps.GoogleMapController? _mapCtrl;
  List<LatLng>? _routePoints;
  LatLng? _lastRouteFrom;
  DateTime? _lastRouteAt;
  bool _routeFetching = false;
  bool _fitDone = false;
  gmaps.BitmapDescriptor? _pelangganIcon;

  static const Distance _distance = Distance();
  static const double _routeRecalcMinMeters = 100;
  static const Duration _routeRecalcMinInterval = Duration(seconds: 20);

  gmaps.LatLng get _pelangganPos =>
      gmaps.LatLng(widget.order.lokasiLat, widget.order.lokasiLng);

  gmaps.LatLng? get _tokoPos {
    final toko = widget.order.jastipToko;
    if (toko == null) return null;
    return gmaps.LatLng(toko.lat, toko.lng);
  }

  gmaps.LatLng? get _mitraPos {
    final loc = widget.order.mitraLocation;
    if (loc == null) return null;
    return gmaps.LatLng(loc.lat, loc.lng);
  }

  @override
  void initState() {
    super.initState();
    _maybeUpdateRoute();
    zashaDestinationMarkerIcon().then((icon) {
      if (mounted) setState(() => _pelangganIcon = icon);
    });
  }

  @override
  void didUpdateWidget(covariant _JastipCustomerMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeUpdateRoute();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeFitBounds());
  }

  Future<void> _maybeUpdateRoute() async {
    if (_routeFetching) return;
    final mitra = _mitraPos;
    final toko = _tokoPos;
    final fromGmaps = mitra ?? toko;
    if (fromGmaps == null) return;
    final from = LatLng(fromGmaps.latitude, fromGmaps.longitude);
    final pelanggan = LatLng(_pelangganPos.latitude, _pelangganPos.longitude);

    final lastFrom = _lastRouteFrom;
    final lastAt = _lastRouteAt;
    if (lastFrom != null && lastAt != null) {
      final moved = _distance.as(LengthUnit.Meter, lastFrom, from);
      final elapsed = DateTime.now().difference(lastAt);
      if (moved < _routeRecalcMinMeters && elapsed < _routeRecalcMinInterval) {
        return;
      }
    }

    _routeFetching = true;
    final points =
        await ref.read(routeRepositoryProvider).getRoute(from, pelanggan);
    if (!mounted) {
      _routeFetching = false;
      return;
    }
    setState(() {
      _routePoints = points;
      _lastRouteFrom = from;
      _lastRouteAt = DateTime.now();
      _routeFetching = false;
    });
  }

  /// Fit-bounds sekali di awal (toko/mitra + pelanggan) supaya semua titik
  /// yang tersedia kelihatan saat peta pertama render.
  Future<void> _maybeFitBounds() async {
    if (_fitDone) return;
    final ctrl = _mapCtrl;
    if (ctrl == null) return;
    final points = <gmaps.LatLng>[
      _pelangganPos,
      ?_tokoPos,
      ?_mitraPos,
    ];
    if (points.length < 2) return;
    _fitDone = true;
    double minLat = points.first.latitude, maxLat = points.first.latitude;
    double minLng = points.first.longitude, maxLng = points.first.longitude;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    await ctrl.animateCamera(
      gmaps.CameraUpdate.newLatLngBounds(
        gmaps.LatLngBounds(
          southwest: gmaps.LatLng(minLat, minLng),
          northeast: gmaps.LatLng(maxLat, maxLng),
        ),
        56,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pelanggan = _pelangganPos;
    final toko = _tokoPos;
    final mitra = _mitraPos;
    final bottomPad = MediaQuery.sizeOf(context).height * 0.40;

    final markers = <gmaps.Marker>{
      gmaps.Marker(
        markerId: const gmaps.MarkerId('pelanggan'),
        position: pelanggan,
        icon: _pelangganIcon ??
            gmaps.BitmapDescriptor.defaultMarkerWithHue(
              gmaps.BitmapDescriptor.hueRed,
            ),
        infoWindow: const gmaps.InfoWindow(title: 'Lokasi kamu'),
      ),
      if (toko != null)
        gmaps.Marker(
          markerId: const gmaps.MarkerId('toko'),
          position: toko,
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueOrange,
          ),
          infoWindow: const gmaps.InfoWindow(title: 'Toko'),
        ),
      if (mitra != null)
        gmaps.Marker(
          markerId: const gmaps.MarkerId('mitra'),
          position: mitra,
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueYellow,
          ),
          infoWindow: const gmaps.InfoWindow(title: 'Mitra'),
        ),
    };

    final route = _routePoints;
    final polylines = <gmaps.Polyline>{
      if (route != null && route.length >= 2)
        ...buildNeonPolyline(
          id: 'rute',
          points: [
            for (final p in route) gmaps.LatLng(p.latitude, p.longitude),
          ],
          baseWidth: 5,
        )
      else if (mitra != null)
        gmaps.Polyline(
          polylineId: const gmaps.PolylineId('rute-lurus'),
          points: [mitra, pelanggan],
          width: 3,
          color: neonRouteColor.withValues(alpha: 0.6),
          patterns: [gmaps.PatternItem.dash(24), gmaps.PatternItem.gap(12)],
        )
      else if (toko != null)
        gmaps.Polyline(
          polylineId: const gmaps.PolylineId('rute-lurus'),
          points: [toko, pelanggan],
          width: 3,
          color: neonRouteColor.withValues(alpha: 0.6),
          patterns: [gmaps.PatternItem.dash(24), gmaps.PatternItem.gap(12)],
        ),
    };

    return gmaps.GoogleMap(
      initialCameraPosition: gmaps.CameraPosition(
        target: toko ?? pelanggan,
        zoom: 14,
      ),
      style: darkMapStyle,
      onMapCreated: (c) {
        _mapCtrl = c;
        _maybeFitBounds();
      },
      padding: EdgeInsets.only(bottom: bottomPad),
      markers: markers,
      polylines: polylines,
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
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
    (label: 'Hubungi\nToko',  statuses: ['mencari']),
    (label: 'Nego\nOngkir',   statuses: ['nego']),
    (label: 'Diambil',        statuses: ['sepakat']),
    (label: 'Diproses',       statuses: ['berjalan']),
    (label: 'Selesai',        statuses: ['selesai']),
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
              done: i < active ||
                  (i == active && active == _stages.length - 1),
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
                      color: i < active
                          ? AppColors.navy
                          : AppColors.slate200,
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
                ? const Icon(Icons.check_rounded,
                    size: 14, color: Colors.white)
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
    _scale = Tween<double>(begin: 0.85, end: 1.15).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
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
        child: const Icon(Icons.phone_in_talk_rounded,
            color: AppColors.navyDark, size: 44),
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Nomor mitra belum tersedia.'),
      ));
      return;
    }
    final uri = Uri.parse('tel:$hp');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Tidak bisa membuka aplikasi telepon.'),
      ));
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
                      it.varians.fold<double>(
                          0, (s, v) => s + v.tambahHarga)) *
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
                  const Icon(Icons.receipt_long_rounded,
                      color: AppColors.navy, size: 18),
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
                  _RincianTotalRow(
                    label: 'Total Produk',
                    value: totalProduk,
                  ),
                  const SizedBox(height: 6),
                  _RincianTotalRow(
                    label: 'Ongkir',
                    value: widget.ongkir,
                  ),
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
    final tambahHargaVarian =
        item.varians.fold<double>(0, (s, v) => s + v.tambahHarga);
    final subtotal =
        ((item.harga + tambahHargaVarian) * item.qty).round();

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

// PIN banner — identik dengan MatchedScreen
class _PinBanner extends StatelessWidget {
  final String pin;
  const _PinBanner({required this.pin});

  @override
  Widget build(BuildContext context) {
    return Container(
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
                      fontSize: 11, color: Color(0xFF4B5680)),
                ),
              ],
            ),
          ),
          Text(
            pin,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: AppColors.navyDark,
              letterSpacing: 4,
            ),
          ),
        ],
      ),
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
          const Icon(Icons.delivery_dining_rounded,
              color: AppColors.navy, size: 20),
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

class _PinUnavailableNotice extends StatelessWidget {
  const _PinUnavailableNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.slate100,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.slate200),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline_rounded,
              color: AppColors.slate400, size: 18),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'PIN belum tersedia. Halaman akan otomatis diperbarui.',
              style: TextStyle(fontSize: 12, color: AppColors.slate600),
            ),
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
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: loading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppColors.danger),
            )
          : const Text('Batalkan Order',
              style: TextStyle(fontWeight: FontWeight.w700)),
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
