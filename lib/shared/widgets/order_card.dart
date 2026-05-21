import 'package:flutter/material.dart';
import '../../theme/colors.dart';

enum OrderCardStatus { mencari, diambil, selesai, dibatalkan }

class OrderCardData {
  final String id;
  final String emoji;
  final String judul;
  final int budget;
  final String waktu;
  final OrderCardStatus status;
  final String? zashaNama;

  const OrderCardData({
    required this.id,
    required this.emoji,
    required this.judul,
    required this.budget,
    required this.waktu,
    required this.status,
    this.zashaNama,
  });
}

class OrderCard extends StatelessWidget {
  final OrderCardData data;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onOrderLagi;

  const OrderCard({
    super.key,
    required this.data,
    required this.onTap,
    this.onLongPress,
    this.onOrderLagi,
  });

  ({Color bg, Color fg, String label}) get _badge {
    switch (data.status) {
      case OrderCardStatus.mencari:
        return (
          bg: AppColors.gold.withValues(alpha: 0.18),
          fg: AppColors.goldDark,
          label: 'Mencari',
        );
      case OrderCardStatus.diambil:
        return (
          bg: AppColors.info.withValues(alpha: 0.15),
          fg: AppColors.info,
          label: 'Aktif',
        );
      case OrderCardStatus.selesai:
        return (
          bg: AppColors.success.withValues(alpha: 0.15),
          fg: AppColors.success,
          label: 'Selesai',
        );
      case OrderCardStatus.dibatalkan:
        return (
          bg: AppColors.danger.withValues(alpha: 0.12),
          fg: AppColors.danger,
          label: 'Batal',
        );
    }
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

  @override
  Widget build(BuildContext context) {
    final badge = _badge;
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
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.bgWash,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child:
                        Text(data.emoji, style: const TextStyle(fontSize: 22)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.judul,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              'ID ${data.id}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppColors.slate400,
                              ),
                            ),
                            const Text(' • ',
                                style: TextStyle(color: AppColors.slate400)),
                            Text(
                              data.waktu,
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.slate400,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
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
                          _formatRp(data.budget),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (data.zashaNama != null)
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
                              data.zashaNama!,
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
                  if (onOrderLagi != null)
                    _OrderLagiButton(onTap: onOrderLagi!)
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
}

class _OrderLagiButton extends StatelessWidget {
  final VoidCallback onTap;

  const _OrderLagiButton({required this.onTap});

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
            border: Border.all(
              color: AppColors.gold.withValues(alpha: 0.4),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.refresh_rounded,
                size: 14,
                color: AppColors.goldDark,
              ),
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
