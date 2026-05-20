import 'package:flutter/material.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';

class CaraKerjaScreen extends StatelessWidget {
  const CaraKerjaScreen({super.key});

  static const _steps = [
    (
      '1',
      'Posting Kebutuhan',
      'Pilih kategori, tulis detail, set budget. Bebas — beli, antar, atau jasa apapun.',
      Icons.edit_note_rounded,
    ),
    (
      '2',
      'Zasha Ambil Order',
      'Zasha terdekat lihat ordermu. Yang sanggup tap "Ambil" — first come first serve.',
      Icons.handshake_rounded,
    ),
    (
      '3',
      'Selesai & Beri Rating',
      'Bayar langsung ke Zasha setelah selesai. Kasih rating biar komunitas terjaga.',
      Icons.star_rate_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          const ScreenHeader(
            title: 'Cara Kerja Zasha',
            subtitle: '3 langkah sederhana',
            showBack: true,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (int i = 0; i < _steps.length; i++) ...[
                  _StepCard(
                    number: _steps[i].$1,
                    title: _steps[i].$2,
                    body: _steps[i].$3,
                    icon: _steps[i].$4,
                  ),
                  if (i < _steps.length - 1) const _Connector(),
                ],
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lightbulb_outline,
                        color: AppColors.goldDark,
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Zasha hanya aggregator — pembayaran langsung ke Zasha, tanpa lewat platform. Kami tidak ikut campur transaksi.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.slate800,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final String number;
  final String title;
  final String body;
  final IconData icon;

  const _StepCard({
    required this.number,
    required this.title,
    required this.body,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.navy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              Icon(icon, color: AppColors.navy, size: 24),
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    number,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.slate600,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Connector extends StatelessWidget {
  const _Connector();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(left: 36, top: 4, bottom: 4),
      child: SizedBox(
        height: 18,
        child: VerticalDivider(
          color: AppColors.slate200,
          thickness: 2,
        ),
      ),
    );
  }
}
