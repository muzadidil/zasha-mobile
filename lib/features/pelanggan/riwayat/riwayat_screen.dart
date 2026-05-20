import 'package:flutter/material.dart';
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
                    itemBuilder: (_, i) => OrderCard(
                      data: list[i],
                      onTap: () => context.go('/order-detail'),
                    ),
                  ),
          ),
          const BottomNav(activeIndex: 1),
        ],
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
