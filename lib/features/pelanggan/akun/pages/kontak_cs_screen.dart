import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';

class KontakCsScreen extends StatelessWidget {
  const KontakCsScreen({super.key});

  static const _waNumber = '0822-3245-8226';
  static const _email = 'cs@zasha.online';
  static const _telepon = '(0341) 555-0123';
  static const _jamOps = 'Senin–Sabtu, 08.00–20.00 WIB';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          const ScreenHeader(
            title: 'Kontak Customer Service',
            subtitle: 'Tim Zasha siap bantu kamu',
            showBack: true,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        color: AppColors.goldDark,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Jam Operasional: ',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.slate600,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          _jamOps,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _ContactCard(
                  icon: Icons.chat_rounded,
                  label: 'WhatsApp',
                  value: _waNumber,
                  bg: const Color(0xFF25D366),
                  highlight: true,
                  cta: 'Chat',
                  onTap: () => _openWhatsApp(context),
                  onLongPress: () => _copy(context, _waNumber),
                ),
                const SizedBox(height: 10),
                _ContactCard(
                  icon: Icons.email_rounded,
                  label: 'Email',
                  value: _email,
                  bg: AppColors.info,
                  cta: 'Kirim',
                  onTap: () => _openEmail(context),
                  onLongPress: () => _copy(context, _email),
                ),
                const SizedBox(height: 10),
                _ContactCard(
                  icon: Icons.call_rounded,
                  label: 'Telepon',
                  value: _telepon,
                  bg: AppColors.navy,
                  cta: 'Telepon',
                  onTap: () => _openDialer(context),
                  onLongPress: () => _copy(context, _telepon),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 18,
                        color: AppColors.navy,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Untuk laporan pelanggaran pakai menu "Laporkan Penyalahgunaan". Untuk bug aplikasi pakai "Laporkan Bug".',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.slate600,
                            height: 1.5,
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

  // Normalisasi nomor WA: hapus karakter non-digit, ganti leading 0 → 62.
  String _normalizeWa(String raw) {
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('0')) digits = '62${digits.substring(1)}';
    if (digits.startsWith('+')) digits = digits.substring(1);
    return digits;
  }

  Future<void> _openWhatsApp(BuildContext context) async {
    final number = _normalizeWa(_waNumber);
    final uri = Uri.parse(
      'https://wa.me/$number?text=${Uri.encodeComponent("Halo CS Zasha, saya butuh bantuan terkait...")}',
    );
    await _launchOrFallback(
      context,
      uri,
      fallback: 'Tidak bisa membuka WhatsApp. Nomor disalin: $_waNumber',
      copyOnFail: _waNumber,
    );
  }

  Future<void> _openEmail(BuildContext context) async {
    final uri = Uri(
      scheme: 'mailto',
      path: _email,
      query: Uri.encodeFull('subject=Bantuan Zasha&body=Halo CS,\n\n'),
    );
    await _launchOrFallback(
      context,
      uri,
      fallback: 'Tidak ada aplikasi email. Email disalin: $_email',
      copyOnFail: _email,
    );
  }

  Future<void> _openDialer(BuildContext context) async {
    final digits = _telepon.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri(scheme: 'tel', path: digits);
    await _launchOrFallback(
      context,
      uri,
      fallback: 'Tidak bisa membuka dialer. Nomor disalin: $_telepon',
      copyOnFail: _telepon,
    );
  }

  Future<void> _launchOrFallback(
    BuildContext context,
    Uri uri, {
    required String fallback,
    required String copyOnFail,
  }) async {
    try {
      final ok =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        await Clipboard.setData(ClipboardData(text: copyOnFail));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(fallback),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (!context.mounted) return;
      await Clipboard.setData(ClipboardData(text: copyOnFail));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(fallback),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _copy(BuildContext context, String value) {
    Clipboard.setData(ClipboardData(text: value));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Disalin: $value'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color bg;
  final String cta;
  final bool highlight;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _ContactCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.bg,
    required this.cta,
    required this.onTap,
    required this.onLongPress,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: highlight
                  ? bg.withValues(alpha: 0.4)
                  : AppColors.slate200,
              width: highlight ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate600,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: bg.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  cta,
                  style: TextStyle(
                    color: bg,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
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
