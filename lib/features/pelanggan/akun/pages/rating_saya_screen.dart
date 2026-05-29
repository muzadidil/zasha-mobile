import 'package:flutter/material.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';

/// Layar "Rating Saya Beri" untuk pelanggan. Sebelumnya 3 item dummy
/// (Anto/Joko/Sari) — dihapus. Backend endpoint untuk ratings-given belum
/// ada, jadi sementara tampil empty state. Saat backend siap, wire dengan
/// pattern provider yang sama dengan riwayat/notifikasi.
class RatingSayaScreen extends StatelessWidget {
  const RatingSayaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          const ScreenHeader(
            title: 'Rating Saya Beri',
            subtitle: 'Riwayat rating ke mitra',
            showBack: true,
          ),
          const Expanded(child: _EmptyRating()),
        ],
      ),
    );
  }
}

class _EmptyRating extends StatelessWidget {
  const _EmptyRating();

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
              child: const Icon(
                Icons.star_outline_rounded,
                size: 40,
                color: AppColors.gold,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Belum ada rating diberi',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Rating kamu kasih ke mitra muncul di sini.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
