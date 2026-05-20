import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../theme/colors.dart';

class ScreenHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool showBack;
  final VoidCallback? onBack;
  final bool transparent;
  final Widget? trailing;
  final List<Widget>? actions;

  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showBack = false,
    this.onBack,
    this.transparent = false,
    this.trailing,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final fg = transparent ? AppColors.slate800 : Colors.white;
    final subFg = transparent ? AppColors.slate600 : Colors.white70;
    return Container(
      padding: const EdgeInsets.only(top: 48, left: 16, right: 16, bottom: 18),
      decoration: transparent
          ? const BoxDecoration(color: AppColors.bgWash)
          : const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.navy, AppColors.navyDark],
              ),
            ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (!transparent)
            Positioned(
              top: -50,
              right: -50,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.gold.withValues(alpha: 0.16),
                      AppColors.gold.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showBack)
                Padding(
                  padding: const EdgeInsets.only(right: 8, top: 2),
                  child: _RoundIcon(
                    icon: Icons.arrow_back,
                    bg: transparent
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.12),
                    fg: fg,
                    onTap: onBack ?? () => context.canPop()
                        ? context.pop()
                        : context.go('/home'),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: fg,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            color: subFg,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              ?trailing,
              ...?actions,
            ],
          ),
        ],
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  const _RoundIcon({
    required this.icon,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, color: fg, size: 20),
        ),
      ),
    );
  }
}
