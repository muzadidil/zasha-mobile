import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/errors/user_friendly_error.dart';
import '../../../shared/widgets/back_exit_guard.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../shared/widgets/screen_header.dart';
import '../../../theme/colors.dart';
import '../dashboard/domain/kategori.dart';
import '../order/data/bidding_repository.dart';
import '../order/domain/bidding_order.dart';

enum _RiwayatFilter { semua, mencari, aktif, selesai }

/// 7-status canonical untuk badge warna + filter mapping. Sumber:
/// BiddingOrder.status* constants.
enum _StatusKind { mencari, nego, sepakat, berjalan, selesai, batal, expired }

_StatusKind _kindOf(String raw) {
  switch (raw) {
    case BiddingOrder.statusMencari:
    case BiddingOrder.statusPending:
      return _StatusKind.mencari;
    case BiddingOrder.statusNego:
      return _StatusKind.nego;
    case BiddingOrder.statusSepakat:
      return _StatusKind.sepakat;
    case BiddingOrder.statusBerjalan:
      return _StatusKind.berjalan;
    case BiddingOrder.statusSelesai:
      return _StatusKind.selesai;
    case BiddingOrder.statusBatal:
      return _StatusKind.batal;
    case BiddingOrder.statusExpired:
      return _StatusKind.expired;
    default:
      return _StatusKind.mencari;
  }
}

({Color bg, Color fg, String label}) _badgeStyle(_StatusKind k) {
  switch (k) {
    case _StatusKind.mencari:
      return (
        bg: AppColors.info.withValues(alpha: 0.12),
        fg: AppColors.info,
        label: 'Mencari',
      );
    case _StatusKind.nego:
      return (
        bg: const Color(0xFFFFF3CD),
        fg: const Color(0xFF92561C),
        label: 'Negosiasi',
      );
    case _StatusKind.sepakat:
      return (
        bg: AppColors.gold.withValues(alpha: 0.20),
        fg: AppColors.goldDark,
        label: 'Sepakat',
      );
    case _StatusKind.berjalan:
      return (
        bg: const Color(0xFFFFEDD5),
        fg: const Color(0xFFC2410C),
        label: 'Berjalan',
      );
    case _StatusKind.selesai:
      return (
        bg: AppColors.success.withValues(alpha: 0.15),
        fg: AppColors.success,
        label: 'Selesai',
      );
    case _StatusKind.batal:
      return (
        bg: AppColors.danger.withValues(alpha: 0.12),
        fg: AppColors.danger,
        label: 'Batal',
      );
    case _StatusKind.expired:
      return (
        bg: AppColors.slate200.withValues(alpha: 0.6),
        fg: AppColors.slate600,
        label: 'Expired',
      );
  }
}

bool _statusMatchesFilter(_RiwayatFilter f, _StatusKind k) {
  switch (f) {
    case _RiwayatFilter.semua:
      return true;
    case _RiwayatFilter.mencari:
      return k == _StatusKind.mencari || k == _StatusKind.nego;
    case _RiwayatFilter.aktif:
      return k == _StatusKind.sepakat || k == _StatusKind.berjalan;
    case _RiwayatFilter.selesai:
      return k == _StatusKind.selesai ||
          k == _StatusKind.batal ||
          k == _StatusKind.expired;
  }
}

// ─── Date helpers ─────────────────────────────────────────────────────────

const _monthsIndo = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

const _dayNamesIndo = [
  'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu',
];

String _dayHeaderLabel(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final orderDay = DateTime(date.year, date.month, date.day);
  final diff = today.difference(orderDay).inDays;
  if (diff == 0) return 'Hari ini';
  if (diff == 1) return 'Kemarin';
  final month = _monthsIndo[date.month - 1];
  if (diff < 7) {
    final dayName = _dayNamesIndo[date.weekday - 1];
    return '$dayName · ${date.day} $month';
  }
  if (date.year == now.year) return '${date.day} $month';
  return '${date.day} $month ${date.year}';
}

String _formatRelative(DateTime? dt) {
  if (dt == null) return '-';
  final diff = DateTime.now().difference(dt);
  if (diff.isNegative || diff.inSeconds < 60) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays == 1) return 'Kemarin';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  final dd = dt.day.toString().padLeft(2, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  return '$dd/$mm';
}

String _formatRp(int v) {
  final s = v.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    final fromEnd = s.length - i;
    buf.write(s[i]);
    if (fromEnd > 1 && (fromEnd - 1) % 3 == 0) buf.write('.');
  }
  return 'Rp $buf';
}

String _shortId(String uuid) {
  final clean = uuid.replaceAll('-', '');
  if (clean.length < 8) return clean.toUpperCase();
  return clean.substring(0, 8).toUpperCase();
}


// ─── Flat row union (header / tile / footer) ──────────────────────────────

sealed class _Row {
  const _Row();
}

class _HeaderRow extends _Row {
  final DateTime day;
  const _HeaderRow(this.day);
}

class _TileRow extends _Row {
  final BiddingOrder order;
  const _TileRow(this.order);
}

class _LoadMoreRow extends _Row {
  const _LoadMoreRow();
}

// ─── Screen ───────────────────────────────────────────────────────────────

class RiwayatScreen extends ConsumerStatefulWidget {
  const RiwayatScreen({super.key});

  @override
  ConsumerState<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends ConsumerState<RiwayatScreen> {
  _RiwayatFilter _filter = _RiwayatFilter.semua;

  /// List akumulasi (page 1 + page lain hasil load-more). Null = belum sync
  /// dari first fetch (UI tampil loading dari provider).
  List<BiddingOrder>? _orders;
  int _currentPage = 1;
  int _lastPage = 1;
  bool _loadingMore = false;

  /// Guard supaya redirect ke /form cuma dipicu SEKALI per buka layar ini
  /// (bukan berulang tiap kali provider re-emit, mis. abis pull-to-refresh).
  bool _redirectedToActive = false;

  bool _hasActiveOrder(List<BiddingOrder> orders) {
    for (final o in orders) {
      final k = _kindOf(o.status);
      if (k == _StatusKind.mencari ||
          k == _StatusKind.nego ||
          k == _StatusKind.sepakat ||
          k == _StatusKind.berjalan) {
        return true;
      }
    }
    return false;
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    if (_currentPage >= _lastPage) return;
    setState(() => _loadingMore = true);
    try {
      final next = _currentPage + 1;
      final page = await ref
          .read(biddingRepositoryProvider)
          .getPelangganOrders(page: next);
      if (!mounted) return;
      setState(() {
        _orders = [...?_orders, ...page.orders];
        _currentPage = page.currentPage;
        _lastPage = page.lastPage;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFriendlyError(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _onRefresh() async {
    // Reset accumulator. ref.listen di build akan sync ulang dari page 1
    // setelah invalidate selesai.
    setState(() {
      _orders = null;
      _currentPage = 1;
      _lastPage = 1;
    });
    ref.invalidate(pelangganOrdersProvider);
    await ref.read(pelangganOrdersProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    // Sync page 1 → local accumulator. ref.listen menjamin update saat
    // provider resolve / refresh.
    ref.listen<AsyncValue<PelangganOrdersPage>>(
      pelangganOrdersProvider,
      (_, next) {
        next.whenData((page) {
          // Hanya sync kalau accumulator masih kosong ATAU current page = 1
          // (mis. setelah refresh). Subsequent load-more append manual.
          if (_orders == null || page.currentPage == 1) {
            setState(() {
              _orders = page.orders;
              _currentPage = page.currentPage;
              _lastPage = page.lastPage;
            });
          }
        });
      },
    );

    final asyncPage = ref.watch(pelangganOrdersProvider);

    // Riwayat = pengganti "halaman aktif" lama. Selama pelanggan masih
    // punya order aktif (mencari/nego/sepakat/berjalan), tab ini redirect
    // ke /form (OrderFlowScreen resume order itu sendiri) — list riwayat
    // baru ditampilkan kalau TIDAK ada order aktif. Guard `_orders != null`
    // supaya redirect cuma dievaluasi setelah data benar-benar ada (bukan
    // saat masih loading/error), dan `_hasActiveOrder` dicek dari page 1
    // (order aktif — kalau ada — pasti order pelanggan yang paling baru,
    // sesuai aturan bisnis 1-order-aktif-per-pelanggan + urutan terbaru
    // dulu dari backend).
    final orders = _orders;
    if (orders != null && _hasActiveOrder(orders)) {
      if (!_redirectedToActive) {
        _redirectedToActive = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.go('/form');
        });
      }
      return const _RedirectingToActiveOrder();
    }

    return BackExitGuard(
      isHome: false,
      child: Scaffold(
        backgroundColor: AppColors.bgWash,
        body: Column(
          children: [
            const ScreenHeader(
              title: 'Riwayat Order',
              subtitle: 'Order kamu, dari yang baru sampai lama',
            ),
            _buildFilterRow(_orders),
            Expanded(
              child: asyncPage.when(
                loading: () => _orders == null
                    ? const _LoadingRiwayat()
                    : _buildList(_orders!),
                error: (e, _) => _orders == null
                    ? _ErrorRiwayat(
                        message: userFriendlyError(e),
                        onRetry: () => ref.invalidate(pelangganOrdersProvider),
                      )
                    : _buildList(_orders!),
                data: (_) => _buildList(_orders ?? const []),
              ),
            ),
            const BottomNav(activeIndex: 1),
          ],
        ),
      ),
    );
  }

  // ── Filter pills ──────────────────────────────────────────────────────
  Widget _buildFilterRow(List<BiddingOrder>? orders) {
    final list = orders ?? const <BiddingOrder>[];
    int countFor(_RiwayatFilter f) {
      if (f == _RiwayatFilter.semua) return list.length;
      return list
          .where((o) => _statusMatchesFilter(f, _kindOf(o.status)))
          .length;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final f in _RiwayatFilter.values) ...[
              _FilterPill(
                label: _filterLabel(f),
                active: _filter == f,
                count: countFor(f),
                onTap: () => setState(() => _filter = f),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }

  // ── List builder (group by day + flat rows) ───────────────────────────
  Widget _buildList(List<BiddingOrder> orders) {
    final rows = _buildRows(orders);
    return RefreshIndicator(
      color: AppColors.navy,
      onRefresh: _onRefresh,
      child: rows.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [SizedBox(height: 80), _EmptyRiwayat()],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final row = rows[i];
                switch (row) {
                  case _HeaderRow(:final day):
                    return _DayHeader(label: _dayHeaderLabel(day));
                  case _TileRow(:final order):
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _RiwayatTile(
                        order: order,
                        onTap: () => _onTapCard(order),
                        onLongPress: () => _openActionSheet(order),
                        onOrderLagi: () => _orderLagi(order),
                      ),
                    );
                  case _LoadMoreRow():
                    return _LoadMoreButton(
                      busy: _loadingMore,
                      onTap: _loadMore,
                    );
                }
              },
            ),
    );
  }

  List<_Row> _buildRows(List<BiddingOrder> orders) {
    // Group by local day. Group internal sudah desc (urutan dari API), antar
    // group sort desc by day.
    final byDay = <DateTime, List<BiddingOrder>>{};
    for (final o in orders) {
      final dt = o.createdAt ?? DateTime.now();
      final key = DateTime(dt.year, dt.month, dt.day);
      byDay.putIfAbsent(key, () => []).add(o);
    }
    final dayKeys = byDay.keys.toList()..sort((a, b) => b.compareTo(a));

    final rows = <_Row>[];
    for (final key in dayKeys) {
      final filtered = byDay[key]!
          .where((o) => _statusMatchesFilter(_filter, _kindOf(o.status)))
          .toList();
      if (filtered.isEmpty) continue;
      rows.add(_HeaderRow(key));
      for (final o in filtered) {
        rows.add(_TileRow(o));
      }
    }
    if (_currentPage < _lastPage && rows.isNotEmpty) {
      rows.add(const _LoadMoreRow());
    }
    return rows;
  }

  // ── Actions ───────────────────────────────────────────────────────────

  void _onTapCard(BiddingOrder o) {
    // Routing per status (order biasa):
    //   mencari / nego / sepakat / berjalan (masih AKTIF) → /form
    //     (OrderFlowScreen — layar induk peta + sheet). Flow screen cek &
    //     resume order aktifnya sendiri saat dibuka, jadi cukup push polos
    //     tanpa extra. Desain "halaman aktif redirect ke papan": layar
    //     terpisah hanya untuk order yang sudah tutup.
    //   selesai → /orders/matched (MatchedScreen — rating).
    //   batal / expired → /orders/detail (read-only + opsi order-lagi).
    // BiddingOrder di-pass via state.extra — object berat, gak realistic
    // di-encode lewat path/query.
    //
    // Jastip → JastipOrderScreen untuk SEMUA status (layar itu handle
    // mencari/nego/sepakat/berjalan/selesai/batal). Pembeda jastip: item
    // rincian bawa key produk (nama/harga/qty/produk_id). `rincian is List`
    // SAJA salah — order biasa pun bisa punya rincian List berupa tabel biaya
    // {keterangan, nominal} → akan salah-rute ke layar jastip.
    final rincian = o.rincian;
    final isJastip = rincian is List &&
        rincian.any((e) =>
            e is Map &&
            (e.containsKey('produk_id') ||
                e.containsKey('qty') ||
                e.containsKey('nama') ||
                e.containsKey('harga')));
    if (isJastip) {
      context.push('/jastip/order/${o.uuid}');
      return;
    }

    final kind = _kindOf(o.status);
    final isStillActive = kind == _StatusKind.mencari ||
        kind == _StatusKind.nego ||
        kind == _StatusKind.sepakat ||
        kind == _StatusKind.berjalan;
    if (isStillActive) {
      context.push('/form');
      return;
    }
    final route =
        kind == _StatusKind.selesai ? '/orders/matched' : '/orders/detail';
    context.push(route, extra: o);
  }

  void _orderLagi(BiddingOrder o) {
    final mitra = o.zasha?.nama ?? 'Zasha';
    final judul = _titleOf(o);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.refresh_rounded, color: AppColors.gold, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Order lagi ke $mitra: $judul',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1500),
      ),
    );
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) context.push('/form');
    });
  }

  Future<void> _openActionSheet(BiddingOrder o) async {
    final kind = _kindOf(o.status);
    final canOrderLagi = kind == _StatusKind.selesai ||
        kind == _StatusKind.batal ||
        kind == _StatusKind.expired;
    // Backend BiddingService::batal allow status mencari/nego/sepakat.
    // Berjalan (PIN udah konfirmasi) — gak bisa batal, cuma selesai.
    //
    // Tombol batal disembunyikan sementara (semua kategori order) —
    // keputusan 7 Agustus 2026, lihat prompts/hapus-tombol-batal-order.md.
    // Backend tetap hidup.
    final canCancel = AppConfig.tampilkanTombolBatalOrder &&
        (kind == _StatusKind.mencari ||
            kind == _StatusKind.nego ||
            kind == _StatusKind.sepakat);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _ActionSheet(
        judul: _titleOf(o),
        iconKategori: iconForKategori(nama: o.kategori.nama),
        idShort: _shortId(o.uuid),
        onLihatDetail: () {
          Navigator.of(sheetCtx).pop();
          _onTapCard(o);
        },
        onOrderLagi: canOrderLagi
            ? () {
                Navigator.of(sheetCtx).pop();
                _orderLagi(o);
              }
            : null,
        onSalinId: () async {
          Navigator.of(sheetCtx).pop();
          await Clipboard.setData(ClipboardData(text: o.uuid));
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('UUID order disalin: ${o.uuid}'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
        onLapor: () {
          Navigator.of(sheetCtx).pop();
          context.push('/lapor/abuse');
        },
        onBatal: canCancel
            ? () {
                Navigator.of(sheetCtx).pop();
                _confirmCancel(o);
              }
            : null,
        // onHapus disable total: endpoint hapus belum ada. Beda fitur dgn
        // onBatal — batal = ubah status order ke 'batal'; hapus = soft-delete
        // dari riwayat (belum di-implement backend).
        onHapus: null,
      ),
    );
  }

  Future<void> _confirmCancel(BiddingOrder o) async {
    final judul = _titleOf(o);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan order?'),
        content: Text(
          'Yakin batalkan order ini? "$judul" akan jadi status batal.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Tidak'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!mounted) return;
    try {
      await ref.read(biddingRepositoryProvider).cancelOrder(
            o.uuid,
            'Dibatalkan dari Riwayat',
          );
      if (!mounted) return;
      // Reset accumulator supaya ref.listen sync ulang dari page 1 (status
      // order yg baru di-batal akan ikut ke-update dari fetch terbaru).
      setState(() {
        _orders = null;
        _currentPage = 1;
        _lastPage = 1;
      });
      ref.invalidate(pelangganOrdersProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Order dibatalkan'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  String _filterLabel(_RiwayatFilter f) {
    switch (f) {
      case _RiwayatFilter.semua:
        return 'Semua';
      case _RiwayatFilter.mencari:
        return 'Mencari';
      case _RiwayatFilter.aktif:
        return 'Aktif';
      case _RiwayatFilter.selesai:
        return 'Selesai';
    }
  }

  static String _titleOf(BiddingOrder o) {
    final t = o.title?.trim();
    if (t != null && t.isNotEmpty) return t;
    final d = o.deskripsi?.trim();
    if (d != null && d.isNotEmpty) {
      return d.length <= 60 ? d : '${d.substring(0, 60)}…';
    }
    return o.kategori.nama;
  }
}

// ─── Day header ───────────────────────────────────────────────────────────

class _DayHeader extends StatelessWidget {
  final String label;
  const _DayHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6, left: 2),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(
              color: AppColors.gold,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.slate600,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Rich tile ────────────────────────────────────────────────────────────

class _RiwayatTile extends StatelessWidget {
  final BiddingOrder order;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onOrderLagi;

  const _RiwayatTile({
    required this.order,
    required this.onTap,
    required this.onLongPress,
    required this.onOrderLagi,
  });

  @override
  Widget build(BuildContext context) {
    final kind = _kindOf(order.status);
    final badge = _badgeStyle(kind);
    final title = _titleOf(order);
    final iconKategori = iconForKategori(nama: order.kategori.nama);
    final mitraNama = order.zasha?.nama;
    final isAccepted = kind == _StatusKind.sepakat ||
        kind == _StatusKind.berjalan ||
        kind == _StatusKind.selesai;
    final useSepakat = isAccepted && order.hargaSepakat != null;
    final hargaValue = useSepakat ? order.hargaSepakat! : order.hargaAjuan;
    final hargaLabel = useSepakat ? 'Deal' : 'Tawaran';

    final canOrderLagi = kind == _StatusKind.selesai ||
        kind == _StatusKind.batal ||
        kind == _StatusKind.expired;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.navy.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Icon(iconKategori,
                        size: 22, color: AppColors.navy),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Flexible(
                              child: _KategoriChip(label: order.kategori.nama),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '· ${_formatRelative(order.createdAt)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.slate400,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: badge.bg,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      badge.label,
                      style: TextStyle(
                        color: badge.fg,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.navy.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.payments_outlined,
                          size: 14,
                          color: AppColors.navy,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _formatRp(hargaValue),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          hargaLabel,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy.withValues(alpha: 0.6),
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (mitraNama != null && mitraNama.trim().isNotEmpty)
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.person_outline,
                            size: 14,
                            color: AppColors.slate600,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              mitraNama,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.slate600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    const Spacer(),
                  if (canOrderLagi)
                    _OrderLagiPill(onTap: onOrderLagi)
                  else
                    const Icon(
                      Icons.chevron_right,
                      color: AppColors.slate400,
                      size: 20,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _titleOf(BiddingOrder o) {
    final t = o.title?.trim();
    if (t != null && t.isNotEmpty) return t;
    final d = o.deskripsi?.trim();
    if (d != null && d.isNotEmpty) {
      return d.length <= 60 ? d : '${d.substring(0, 60)}…';
    }
    return o.kategori.nama;
  }
}

class _KategoriChip extends StatelessWidget {
  final String label;
  const _KategoriChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: AppColors.navy,
        ),
      ),
    );
  }
}

class _OrderLagiPill extends StatelessWidget {
  final VoidCallback onTap;
  const _OrderLagiPill({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.gold.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(100),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            border:
                Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.refresh_rounded,
                  size: 14, color: AppColors.goldDark),
              SizedBox(width: 4),
              Text(
                'Order Lagi',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.goldDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Load more button ─────────────────────────────────────────────────────

class _LoadMoreButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onTap;

  const _LoadMoreButton({required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: busy ? null : onTap,
          icon: busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.navy,
                  ),
                )
              : const Icon(Icons.expand_more, size: 18),
          label: Text(busy ? 'Memuat…' : 'Tampilkan lebih banyak'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.navy,
            side: const BorderSide(color: AppColors.slate200),
            backgroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

// ─── States ──────────────────────────────────────────────────────────────

/// Placeholder saat tab Riwayat mendeteksi order aktif & redirect ke /form.
/// Sengaja tanpa BottomNav — transisi ini sebentar (<1 frame biasanya),
/// dan layar tujuan (OrderFlowScreen) bukan bagian dari bottom-nav shell.
class _RedirectingToActiveOrder extends StatelessWidget {
  const _RedirectingToActiveOrder();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.navy),
            SizedBox(height: 14),
            Text(
              'Kamu masih punya order aktif…',
              style: TextStyle(fontSize: 13, color: AppColors.slate600),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingRiwayat extends StatelessWidget {
  const _LoadingRiwayat();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: AppColors.navy),
          SizedBox(height: 14),
          Text(
            'Memuat riwayat…',
            style: TextStyle(fontSize: 13, color: AppColors.slate600),
          ),
        ],
      ),
    );
  }
}

class _ErrorRiwayat extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorRiwayat({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                color: AppColors.danger, size: 48),
            const SizedBox(height: 14),
            const Text(
              'Gagal memuat riwayat',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message.replaceFirst('Exception: ', ''),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Coba lagi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool active;
  final int count;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.active,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? AppColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: active ? AppColors.navy : AppColors.slate200,
            ),
          ),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : AppColors.slate800,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: active
                      ? AppColors.gold
                      : AppColors.navy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: active ? AppColors.navy : AppColors.slate600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyRiwayat extends StatelessWidget {
  const _EmptyRiwayat();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: const Text('📭', style: TextStyle(fontSize: 36)),
            ),
            const SizedBox(height: 14),
            const Text(
              'Belum ada order',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Coba posting order pertamamu dari halaman Home.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.slate600),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: () => context.go('/home'),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Posting Order'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Action sheet (UI minor: hapus tetap hidden) ─────────────────────────

class _ActionSheet extends StatelessWidget {
  final String judul;
  final IconData iconKategori;
  final String idShort;
  final VoidCallback onLihatDetail;
  final VoidCallback? onOrderLagi;
  final VoidCallback onSalinId;
  final VoidCallback onLapor;
  final VoidCallback? onBatal;
  final VoidCallback? onHapus;

  const _ActionSheet({
    required this.judul,
    required this.iconKategori,
    required this.idShort,
    required this.onLihatDetail,
    required this.onOrderLagi,
    required this.onSalinId,
    required this.onLapor,
    required this.onBatal,
    required this.onHapus,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.only(top: 12, bottom: 16),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.slate200,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.navy.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Icon(iconKategori,
                        size: 20, color: AppColors.navy),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          judul,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate800,
                          ),
                        ),
                        Text(
                          'ID $idShort',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.slate400,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Divider(height: 16),
            _ActionRow(
              icon: Icons.visibility_outlined,
              label: 'Lihat Detail',
              onTap: onLihatDetail,
            ),
            if (onOrderLagi != null)
              _ActionRow(
                icon: Icons.refresh_rounded,
                label: 'Order Lagi',
                hint: 'Posting ulang form polos',
                color: AppColors.goldDark,
                onTap: onOrderLagi!,
              ),
            _ActionRow(
              icon: Icons.copy_rounded,
              label: 'Salin ID Order',
              onTap: onSalinId,
            ),
            _ActionRow(
              icon: Icons.flag_outlined,
              label: 'Laporkan Order',
              color: AppColors.danger,
              onTap: onLapor,
            ),
            if (onBatal != null || onHapus != null) ...[
              const Divider(height: 16),
              if (onBatal != null)
                _ActionRow(
                  icon: Icons.cancel_outlined,
                  label: 'Batalkan Order',
                  hint: 'Order belum diambil mitra — bisa dibatalkan',
                  color: AppColors.danger,
                  onTap: onBatal!,
                ),
              if (onHapus != null)
                _ActionRow(
                  icon: Icons.delete_outline_rounded,
                  label: 'Hapus dari Riwayat',
                  color: AppColors.danger,
                  onTap: onHapus!,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? hint;
  final Color? color;
  final VoidCallback onTap;

  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.hint,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final fg = color ?? AppColors.slate800;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: fg, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                    if (hint != null)
                      Text(
                        hint!,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.slate400,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
