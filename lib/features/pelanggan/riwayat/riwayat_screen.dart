import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../shared/widgets/order_card.dart';
import '../../../shared/widgets/screen_header.dart';
import '../../../theme/colors.dart';

enum _RiwayatFilter { semua, mencari, aktif, selesai }

class RiwayatScreen extends StatefulWidget {
  const RiwayatScreen({super.key});

  @override
  State<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends State<RiwayatScreen> {
  _RiwayatFilter _filter = _RiwayatFilter.semua;

  static const _orders = [
    OrderCardData(
      id: 'ZS12345',
      emoji: '🛵',
      judul: 'Beli rokok + nasi padang',
      budget: 50000,
      waktu: '2 menit lalu',
      status: OrderCardStatus.mencari,
    ),
    OrderCardData(
      id: 'ZS12344',
      emoji: '🔧',
      judul: 'Servis AC bocor',
      budget: 250000,
      waktu: '1 jam lalu',
      status: OrderCardStatus.diambil,
      zashaNama: 'Mas Anto',
    ),
    OrderCardData(
      id: 'ZS12343',
      emoji: '🧺',
      judul: 'Antar laundry kiloan',
      budget: 35000,
      waktu: 'Kemarin',
      status: OrderCardStatus.selesai,
      zashaNama: 'Pak Joko',
    ),
    OrderCardData(
      id: 'ZS12342',
      emoji: '💻',
      judul: 'Install ulang Windows',
      budget: 150000,
      waktu: '3 hari lalu',
      status: OrderCardStatus.selesai,
      zashaNama: 'Mbak Sari',
    ),
    OrderCardData(
      id: 'ZS12341',
      emoji: '🛵',
      judul: 'Beli obat di apotek',
      budget: 30000,
      waktu: '5 hari lalu',
      status: OrderCardStatus.dibatalkan,
    ),
  ];

  List<OrderCardData> get _filtered {
    switch (_filter) {
      case _RiwayatFilter.semua:
        return _orders;
      case _RiwayatFilter.mencari:
        return _orders
            .where((o) => o.status == OrderCardStatus.mencari)
            .toList();
      case _RiwayatFilter.aktif:
        return _orders
            .where((o) => o.status == OrderCardStatus.diambil)
            .toList();
      case _RiwayatFilter.selesai:
        return _orders
            .where((o) =>
                o.status == OrderCardStatus.selesai ||
                o.status == OrderCardStatus.dibatalkan)
            .toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          const ScreenHeader(
            title: 'Riwayat Order',
            subtitle: 'Order kamu, dari yang baru sampai lama',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in _RiwayatFilter.values) ...[
                    _FilterPill(
                      label: _filterLabel(f),
                      active: _filter == f,
                      count: _countFor(f),
                      onTap: () => setState(() => _filter = f),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const _EmptyRiwayat()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final order = list[i];
                      final canOrderLagi =
                          order.status == OrderCardStatus.selesai ||
                              order.status == OrderCardStatus.dibatalkan;
                      return OrderCard(
                        data: order,
                        onTap: () => context.push('/order-detail'),
                        onLongPress: () => _openActionSheet(order),
                        onOrderLagi: canOrderLagi
                            ? () => _orderLagi(order)
                            : null,
                      );
                    },
                  ),
          ),
          const BottomNav(activeIndex: 1),
        ],
      ),
    );
  }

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

  Future<void> _openActionSheet(OrderCardData order) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _ActionSheet(
        order: order,
        onLihatDetail: () {
          Navigator.of(sheetCtx).pop();
          context.push('/order-detail');
        },
        onOrderLagi: order.status == OrderCardStatus.selesai ||
                order.status == OrderCardStatus.dibatalkan
            ? () {
                Navigator.of(sheetCtx).pop();
                _orderLagi(order);
              }
            : null,
        onSalinId: () async {
          Navigator.of(sheetCtx).pop();
          await Clipboard.setData(ClipboardData(text: order.id));
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('ID order disalin: ${order.id}'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
        onLapor: () {
          Navigator.of(sheetCtx).pop();
          context.push('/lapor/abuse');
        },
        onHapus: order.status == OrderCardStatus.selesai ||
                order.status == OrderCardStatus.dibatalkan
            ? () async {
                Navigator.of(sheetCtx).pop();
                await _confirmHapus(order);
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

  int _countFor(_RiwayatFilter f) {
    switch (f) {
      case _RiwayatFilter.semua:
        return _orders.length;
      case _RiwayatFilter.mencari:
        return _orders
            .where((o) => o.status == OrderCardStatus.mencari)
            .length;
      case _RiwayatFilter.aktif:
        return _orders
            .where((o) => o.status == OrderCardStatus.diambil)
            .length;
      case _RiwayatFilter.selesai:
        return _orders
            .where((o) =>
                o.status == OrderCardStatus.selesai ||
                o.status == OrderCardStatus.dibatalkan)
            .length;
    }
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
