import 'package:flutter/material.dart';

import '../../theme/colors.dart';

/// Popup pengumuman admin (maintenance, perbaikan, info penting) — dipicu
/// dari FCM saat `data.type == 'announcement'` (lihat `FcmService`).
/// Info-only, 1 tombol "Tutup" (beda dari `ZashaConfirmDialog` yang 2
/// tombol confirm/cancel — tidak cocok untuk popup info murni).
class AnnouncementDialog extends StatelessWidget {
  final String judul;
  final String deskripsi;

  const AnnouncementDialog({super.key, required this.judul, required this.deskripsi});

  /// Helper — tampilkan dialog ini via [context]. Aman dipanggil dari
  /// handler FCM (root navigator context).
  static Future<void> show(BuildContext context, {required String judul, required String deskripsi}) {
    return showDialog<void>(
      context: context,
      builder: (_) => AnnouncementDialog(judul: judul, deskripsi: deskripsi),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.campaign_rounded, size: 28, color: AppColors.navy),
            ),
            const SizedBox(height: 16),
            Text(
              judul,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              deskripsi,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Tutup', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
