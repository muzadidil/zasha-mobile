import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';

enum LaporKind { abuse, bug }

/// Placeholder layar laporan. Form submit lama cuma snackbar palsu
/// (no backend endpoint) — dihapus supaya gak kasih false trust.
/// Sementara user diarahkan ke CS via WhatsApp lewat layar Kontak CS.
class LaporFormScreen extends StatelessWidget {
  final LaporKind kind;

  const LaporFormScreen({super.key, required this.kind});

  bool get _isAbuse => kind == LaporKind.abuse;

  String get _title => _isAbuse ? 'Laporkan Penyalahgunaan' : 'Laporkan Bug';

  String get _subtitle =>
      _isAbuse ? 'Status fitur lapor' : 'Status fitur lapor bug';

  String get _ctaContext => _isAbuse
      ? 'Sambil menunggu, kalau ada kejadian mendesak (penipuan, pelecehan, dll), hubungi CS lewat WhatsApp — kami investigasi langsung.'
      : 'Sambil menunggu, kalau ketemu bug yang ganggu pemakaian, share lewat WhatsApp CS — sertakan screenshot kalau bisa.';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          ScreenHeader(
            title: _title,
            subtitle: _subtitle,
            showBack: true,
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: AppColors.navy.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.support_agent_rounded,
                        size: 44,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Fitur lapor lagi disiapkan',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sementara hubungi CS lewat WhatsApp.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.slate600.withValues(alpha: 0.9),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _ctaContext,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.slate400.withValues(alpha: 0.9),
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            context.pushReplacement('/bantuan/cs'),
                        icon: const Icon(Icons.chat_rounded, size: 18),
                        label: const Text('Hubungi CS'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: AppColors.navyDark,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                          elevation: 4,
                          shadowColor: AppColors.gold.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
