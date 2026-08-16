import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/pelanggan/notifikasi/data/notification_repository.dart';
import '../../theme/colors.dart';

class BottomNav extends ConsumerWidget {
  final int activeIndex;

  const BottomNav({super.key, required this.activeIndex});

  /// Index tab notifikasi — dipakai untuk attach badge unread di icon-nya.
  /// WAJIB ikut berubah kalau urutan [_items] diubah (sempat 2 sebelum tab
  /// "Jasa" disisipkan di case-5).
  static const int _notifTabIndex = 3;

  static const _items = [
    // "Home" sekarang katalog produk; kategori jasa (ojek/kuli/tukang/dst)
    // pindah ke tab "Jasa" di sebelahnya — lihat case-5.
    _NavItem(icon: Icons.home_rounded, label: 'Home', route: '/home'),
    _NavItem(icon: Icons.grid_view_rounded, label: 'Jasa', route: '/jasa'),
    _NavItem(icon: Icons.history_rounded, label: 'Riwayat', route: '/riwayat'),
    _NavItem(
      icon: Icons.notifications_rounded,
      label: 'Notifikasi',
      route: '/notifikasi',
    ),
    _NavItem(icon: Icons.person_rounded, label: 'Akun', route: '/akun'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Unread count badge. Provider autoDispose — alive selama ada layar yg
    // render BottomNav (home/riwayat/notif/akun). Pertama kali resolved
    // langsung pas user buka app, badge muncul tanpa polling. Pas user buka
    // tab Notifikasi → markRead → ref.invalidate(unreadCountProvider), badge
    // refresh.
    final unread = ref.watch(unreadCountProvider).maybeWhen(
          data: (n) => n,
          orElse: () => 0,
        );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          // Expanded (bukan spaceAround) — sejak jadi 5 tab, label panjang
          // seperti "Notifikasi" bisa overflow di HP sempit kalau tiap
          // tombol pakai lebar intrinsik. Dengan Expanded tiap tab dapat
          // jatah lebar sama dan teks ellipsis kalau benar-benar mepet.
          child: Row(
            children: [
              for (int i = 0; i < _items.length; i++)
                Expanded(
                  child: _NavButton(
                    item: _items[i],
                    active: i == activeIndex,
                    badge: i == _notifTabIndex ? unread : 0,
                    onTap: () {
                      if (i == activeIndex) return;
                      context.go(_items[i].route);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  final String route;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.route,
  });
}

class _NavButton extends StatelessWidget {
  final _NavItem item;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  const _NavButton({
    required this.item,
    required this.active,
    required this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.navy : AppColors.slate400;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Stack: icon + badge overlay di pojok kanan atas. clipBehavior
            // 'none' supaya badge yg overflow batas icon (radius 8 di luar
            // sumbu icon) tetap ke-render.
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(item.icon, color: color, size: 24),
                if (badge > 0)
                  Positioned(
                    right: -6,
                    top: -4,
                    child: _Badge(count: badge),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill merah dgn angka unread. >99 di-cap ke "99+" supaya nggak melar.
class _Badge extends StatelessWidget {
  final int count;
  const _Badge({required this.count});

  @override
  Widget build(BuildContext context) {
    final label = count > 99 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.danger,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }
}
