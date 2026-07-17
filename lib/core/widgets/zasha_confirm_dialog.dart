import 'package:flutter/material.dart';

import '../../theme/colors.dart';

/// Dialog konfirmasi standar Zasha — rounded card dengan ikon, judul,
/// body, tombol Batal (outline) dan Konfirmasi (solid berwarna).
///
/// Return [true] kalau user tekan tombol konfirmasi, [false] kalau batal
/// atau tap di luar dialog.
///
/// Cara pakai:
/// ```dart
/// final ok = await showDialog<bool>(
///   context: context,
///   builder: (_) => ZashaConfirmDialog(
///     icon: Icons.delete_outline_rounded,
///     title: 'Hapus data?',
///     body: 'Data akan dihapus permanen.',
///     confirmLabel: 'Hapus',
///   ),
/// );
/// if (ok == true) { /* aksi */ }
/// ```
class ZashaConfirmDialog extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String body;
  final String cancelLabel;
  final String confirmLabel;
  final Color? confirmColor;

  const ZashaConfirmDialog({
    super.key,
    required this.icon,
    this.iconColor,
    required this.title,
    required this.body,
    this.cancelLabel = 'Batal',
    this.confirmLabel = 'Hapus',
    this.confirmColor,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedIconColor = iconColor ?? Colors.red.shade400;
    final resolvedConfirmColor = confirmColor ?? Colors.red.shade400;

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
                color: resolvedIconColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: resolvedIconColor),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.navyDark,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.slate600,
                      side: const BorderSide(color: AppColors.slate200),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(cancelLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: resolvedConfirmColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(confirmLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
