import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../shared/widgets/order_card.dart';
import '../../../shared/widgets/screen_header.dart';
import '../../../theme/colors.dart';
import '../order/data/bidding_repository.dart';
import '../order/domain/bidding_order.dart';

enum _RiwayatFilter { semua, mencari, aktif, selesai }

class RiwayatScreen extends ConsumerStatefulWidget {
  const RiwayatScreen({super.key});

  @override
  ConsumerState<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends ConsumerState<RiwayatScreen> {
  _RiwayatFilter _filter = _RiwayatFilter.semua;

  // ── BiddingOrder → OrderCardData mapping ──────────────────────────────
  // Phase 1: cuma list. UUID dipakai sebagai source-of-truth; OrderCard
  // tampilin "shortcode" 8 char pertama biar readable.
  OrderCardData _toCardData(BiddingOrder o) {
    return OrderCardData(
      id: _shortId(o.uuid),
      emoji: _emojiOf(o),
      judul: _judulOf(o),
      budget: o.hargaSepakat ?? o.hargaAjuan,
      waktu: _formatRelative(o.createdAt),
      status: _mapStatus(o.status),
      zashaNama: o.zasha?.nama,
    );
  }

  static String _shortId(String uuid) {
    final clean = uuid.replaceAll('-', '');
    if (clean.length < 8) return clean.toUpperCase();
    return clean.substring(0, 8).toUpperCase();
  }

  static String _emojiOf(BiddingOrder o) {
    final icon = o.kategori.icon;
    if (icon != null && icon.trim().isNotEmpty) return icon;
    return '📦';
  }

  static String _judulOf(BiddingOrder o) {
    final t = o.title?.trim();
    if (t != null && t.isNotEmpty) return t;
    final d = o.deskripsi?.trim();
    if (d != null && d.isNotEmpty) {
      return d.length <= 60 ? d : '${d.substring(0, 60)}…';
    }
    return o.kategori.nama;
  }

  static OrderCardStatus _mapStatus(String status) {
    switch (status) {
      case BiddingOrder.statusMencari:
      case BiddingOrder.statusNego:
      case BiddingOrder.statusPending:
        return OrderCardStatus.mencari;
      case BiddingOrder.statusSepakat:
      case BiddingOrder.statusBerjalan:
        return OrderCardStatus.diambil;
      case BiddingOrder.statusSelesai:
        return OrderCardStatus.selesai;
      case BiddingOrder.statusBatal:
      case BiddingOrder.statusExpired:
        return OrderCardStatus.dibatalkan;
      default:
        return OrderCardStatus.mencari;
    }
  }

  static String _formatRelative(DateTime? dt) {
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

  bool _matchesFilter(OrderCardStatus s) {
    switch (_filter) {
      case _RiwayatFilter.semua:
        return true;
      case _RiwayatFilter.mencari:
        return s == OrderCardStatus.mencari;
      case _RiwayatFilter.aktif:
        return s == OrderCardStatus.diambil;
      case _RiwayatFilter.selesai:
        return s == OrderCardStatus.selesai ||
            s == OrderCardStatus.dibatalkan;
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final asyncPage = ref.watch(pelangganOrdersProvider);
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          const ScreenHeader(
            title: 'Riwayat Order',
            subtitle: 'Order kamu, dari yang baru sampai lama',
          ),
          // Filter pills — count diisi 0 saat loading/error supaya tidak
          // misleading. Saat data ada, count beneran dari payload.
          _buildFilterRow(asyncPage),
          Expanded(
            child: asyncPage.when(
              loading: () => const _LoadingRiwayat(),
              error: (e, _) => _ErrorRiwayat(
                message: e.toString(),
                onRetry: () => ref.invalidate(pelangganOrdersProvider),
              ),
              data: (page) => _buildList(page.orders),
            ),
          ),
          const BottomNav(activeIndex: 1),
        ],
      ),
    );
  }

  Widget _buildFilterRow(AsyncValue<PelangganOrdersPage> async) {
    final orders = async.value?.orders ?? const <BiddingOrder>[];
    int count(_RiwayatFilter f) {
      if (f == _RiwayatFilter.semua) return orders.length;
      return orders.where((o) => _filterMatches(f, _mapStatus(o.status))).length;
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
                count: count(f),
                onTap: () => setState(() => _filter = f),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }

  static bool _filterMatches(_RiwayatFilter f, OrderCardStatus s) {
    switch (f) {
      case _RiwayatFilter.semua:
        return true;
      case _RiwayatFilter.mencari:
        return s == OrderCardStatus.mencari;
      case _RiwayatFilter.aktif:
        return s == OrderCardStatus.diambil;
      case _RiwayatFilter.selesai:
        return s == OrderCardStatus.selesai ||
            s == OrderCardStatus.dibatalkan;
    }
  }

  Widget _buildList(List<BiddingOrder> orders) {
    final filtered = orders
        .map((o) => (api: o, card: _toCardData(o)))
        .where((p) => _matchesFilter(p.card.status))
        .toList(growable: false);

    return RefreshIndicator(
      color: AppColors.navy,
      onRefresh: () => ref.refresh(pelangganOrdersProvider.future),
      child: filtered.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 80),
                _EmptyRiwayat(),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final pair = filtered[i];
                final canOrderLagi =
                    pair.card.status == OrderCardStatus.selesai ||
                        pair.card.status == OrderCardStatus.dibatalkan;
                return OrderCard(
                  data: pair.card,
                  onTap: () => _onTapCard(pair.api),
                  onLongPress: () => _openActionSheet(pair.api, pair.card),
                  onOrderLagi:
                      canOrderLagi ? () => _orderLagi(pair.card) : null,
                );
              },
            ),
    );
  }

  // ── Actions ───────────────────────────────────────────────────────────

  // Phase 1: layar /order-detail masih mock — jangan navigate ke sana.
  // Tampilkan snackbar info sederhana sampai detail beneran siap.
  void _onTapCard(BiddingOrder o) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Detail order ${_shortId(o.uuid)} — fitur detail segera hadir.',
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1800),
      ),
    );
  }

  // Tetep dipertahankan (per instruksi): tombol "Order Lagi" cuma push form
  // polos + snackbar. Backend pre-fill belum ada.
  void _orderLagi(OrderCardData order) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.refresh_rounded,
                color: AppColors.gold, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Order lagi ke ${order.zashaNama ?? "Zasha"}: ${order.judul}',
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

  Future<void> _openActionSheet(BiddingOrder o, OrderCardData card) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _ActionSheet(
        order: card,
        onLihatDetail: () {
          Navigator.of(sheetCtx).pop();
          _onTapCard(o);
        },
        onOrderLagi: card.status == OrderCardStatus.selesai ||
                card.status == OrderCardStatus.dibatalkan
            ? () {
                Navigator.of(sheetCtx).pop();
                _orderLagi(card);
              }
            : null,
        onSalinId: () async {
          Navigator.of(sheetCtx).pop();
          // Salin UUID asli (bukan shortcode) biar bisa di-trace ke backend.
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
        onHapus: card.status == OrderCardStatus.selesai ||
                card.status == OrderCardStatus.dibatalkan
            ? () async {
                Navigator.of(sheetCtx).pop();
                await _confirmHapus(card);
              }
            : null,
      ),
    );
  }

  Future<void> _confirmHapus(OrderCardData order) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Hapus dari riwayat?'),
        content: Text(
          'Order "${order.judul}" akan dihapus dari riwayatmu. Data order tetap ada di sistem.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    // Phase 1: backend endpoint hapus riwayat belum ada — biarkan dummy
    // snackbar sesuai instruksi.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Order ${order.id} dihapus dari riwayat'),
        behavior: SnackBarBehavior.floating,
      ),
    );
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
}

// ── Loading state ─────────────────────────────────────────────────────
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
            style: TextStyle(
              fontSize: 13,
              color: AppColors.slate600,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Error state ───────────────────────────────────────────────────────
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
            const Icon(
              Icons.cloud_off_rounded,
              color: AppColors.danger,
              size: 48,
            ),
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
              style: TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
              ),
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

class _ActionSheet extends StatelessWidget {
  final OrderCardData order;
  final VoidCallback onLihatDetail;
  final VoidCallback? onOrderLagi;
  final VoidCallback onSalinId;
  final VoidCallback onLapor;
  final VoidCallback? onHapus;

  const _ActionSheet({
    required this.order,
    required this.onLihatDetail,
    required this.onOrderLagi,
    required this.onSalinId,
    required this.onLapor,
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
                      color: AppColors.bgWash,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(order.emoji,
                        style: const TextStyle(fontSize: 22)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.judul,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate800,
                          ),
                        ),
                        Text(
                          'ID ${order.id}',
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
                hint: 'Tag Zasha sama (eksklusif 5 menit)',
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
            if (onHapus != null) ...[
              const Divider(height: 16),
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
