import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/providers/auth_provider.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../theme/colors.dart';

class AkunScreen extends ConsumerWidget {
  const AkunScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final nama = user?.nama ?? 'Calon Pelanggan';
    final hp = user?.hp ?? '+62 8xx-xxxx-xxxx';
    final initial = nama.isNotEmpty ? nama[0].toUpperCase() : 'P';
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ProfileHeader(
                    nama: nama,
                    hp: hp,
                    initial: initial,
                  ),
                  Transform.translate(
                    offset: const Offset(0, -28),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: [
                          _JadiZashaBanner(
                            onTap: () => context.go('/jadi-zasha'),
                          ),
                          const SizedBox(height: 16),
                          _SectionGroup(
                            title: 'AKUN',
                            items: [
                              _MenuItem(
                                icon: Icons.person_outline,
                                label: 'Info Pribadi',
                                onTap: () => _toast(context, 'Info pribadi'),
                              ),
                              _MenuItem(
                                icon: Icons.location_on_outlined,
                                label: 'Alamat Tersimpan',
                                onTap: () =>
                                    _toast(context, 'Alamat tersimpan'),
                              ),
                              _MenuItem(
                                icon: Icons.chat_outlined,
                                label: 'Verifikasi WhatsApp',
                                badge: _MenuBadge.verified('Terverifikasi'),
                                onTap: () =>
                                    _toast(context, 'WhatsApp sudah verified'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _SectionGroup(
                            title: 'AKTIVITAS',
                            items: [
                              _MenuItem(
                                icon: Icons.history_rounded,
                                label: 'Riwayat Order',
                                onTap: () => context.go('/riwayat'),
                              ),
                              _MenuItem(
                                icon: Icons.notifications_outlined,
                                label: 'Notifikasi',
                                onTap: () => context.go('/notifikasi'),
                              ),
                              _MenuItem(
                                icon: Icons.star_outline_rounded,
                                label: 'Rating Saya Beri',
                                onTap: () => _toast(context, 'Rating diberikan'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _SectionGroup(
                            title: 'BANTUAN',
                            items: [
                              _MenuItem(
                                icon: Icons.help_outline_rounded,
                                label: 'Cara Kerja Zasha',
                                onTap: () => _toast(context, 'Cara kerja'),
                              ),
                              _MenuItem(
                                icon: Icons.quiz_outlined,
                                label: 'FAQ',
                                onTap: () => _toast(context, 'FAQ'),
                              ),
                              _MenuItem(
                                icon: Icons.support_agent_outlined,
                                label: 'Kontak Customer Service',
                                onTap: () => _toast(context, 'Kontak CS'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _SectionGroup(
                            title: 'LAPORAN',
                            items: [
                              _MenuItem(
                                icon: Icons.report_gmailerrorred_rounded,
                                label: 'Laporkan Penyalahgunaan',
                                danger: true,
                                onTap: () => _toast(context, 'Lapor abuse'),
                              ),
                              _MenuItem(
                                icon: Icons.bug_report_outlined,
                                label: 'Laporkan Bug',
                                danger: true,
                                onTap: () => _toast(context, 'Lapor bug'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          _LogoutButton(
                            onTap: () => _confirmLogout(context, ref),
                          ),
                          const SizedBox(height: 22),
                          const _AppFooter(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const BottomNav(activeIndex: 3),
        ],
      ),
    );
  }

  void _toast(BuildContext context, String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label — segera hadir'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Keluar dari Zasha?'),
        content: const Text('Kamu akan diarahkan ke halaman login.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await ref.read(authProvider.notifier).logout();
    if (context.mounted) context.go('/login');
  }
}

// ============================================================
// PROFILE HEADER
// ============================================================

class _ProfileHeader extends StatelessWidget {
  final String nama;
  final String hp;
  final String initial;

  const _ProfileHeader({
    required this.nama,
    required this.hp,
    required this.initial,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 52, left: 20, right: 20, bottom: 56),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.gold.withValues(alpha: 0.18),
                    AppColors.gold.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Akun',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.5),
                        width: 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hp,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.4),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.verified_rounded,
                                color: AppColors.gold,
                                size: 12,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'PELANGGAN VERIFIED',
                                style: TextStyle(
                                  color: AppColors.gold,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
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
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// JADI ZASHA BANNER
// ============================================================

class _JadiZashaBanner extends StatelessWidget {
  final VoidCallback onTap;

  const _JadiZashaBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.gold, AppColors.goldDark],
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppColors.gold.withValues(alpha: 0.3),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.navy.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Text('🎁', style: TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Daftar Jadi Zasha',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Bonus Rp 25.000 + penghasilan tambahan',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.navyDeepest,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.navy),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// SECTION GROUP + MENU ITEM
// ============================================================

class _MenuBadge {
  final String label;
  final Color bg;
  final Color fg;

  const _MenuBadge({
    required this.label,
    required this.bg,
    required this.fg,
  });

  factory _MenuBadge.verified(String label) => _MenuBadge(
        label: label,
        bg: AppColors.success.withValues(alpha: 0.15),
        fg: AppColors.success,
      );
}

class _MenuItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final _MenuBadge? badge;
  final bool danger;

  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
    this.danger = false,
  });
}

class _SectionGroup extends StatelessWidget {
  final String title;
  final List<_MenuItem> items;

  const _SectionGroup({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.slate600,
              letterSpacing: 0.8,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              for (int i = 0; i < items.length; i++) ...[
                _MenuRow(item: items[i]),
                if (i < items.length - 1)
                  const Divider(height: 1, indent: 56, color: AppColors.slate200),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  final _MenuItem item;

  const _MenuRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final fg = item.danger ? AppColors.danger : AppColors.slate800;
    final iconBg = item.danger
        ? AppColors.danger.withValues(alpha: 0.1)
        : AppColors.navy.withValues(alpha: 0.07);
    final iconFg = item.danger ? AppColors.danger : AppColors.navy;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(item.icon, color: iconFg, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
              if (item.badge != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: item.badge!.bg,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    item.badge!.label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: item.badge!.fg,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              const Icon(
                Icons.chevron_right,
                color: AppColors.slate400,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  final VoidCallback onTap;

  const _LogoutButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.logout_rounded, size: 18),
        label: const Text(
          'Keluar',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.danger,
          side: BorderSide(color: AppColors.danger.withValues(alpha: 0.4)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _AppFooter extends StatelessWidget {
  const _AppFooter();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.navy.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(100),
          ),
          child: const Text(
            'ZASHA',
            style: TextStyle(
              color: AppColors.navy,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 3,
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'v1.0.0 · Made in Jember',
          style: TextStyle(
            fontSize: 10,
            color: AppColors.slate400,
          ),
        ),
      ],
    );
  }
}
