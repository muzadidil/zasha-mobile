import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../shared/widgets/screen_header.dart';
import '../../../theme/colors.dart';

enum _NotifType { orderTaken, status, sistem, promo }

class _NotifItem {
  final _NotifType type;
  final String title;
  final String body;
  final String time;
  final bool unread;
  final String? route;

  const _NotifItem({
    required this.type,
    required this.title,
    required this.body,
    required this.time,
    this.unread = false,
    this.route,
  });
}

class NotifikasiScreen extends StatefulWidget {
  const NotifikasiScreen({super.key});

  @override
  State<NotifikasiScreen> createState() => _NotifikasiScreenState();
}

class _NotifikasiScreenState extends State<NotifikasiScreen> {
  late List<_NotifItem> _items;

  @override
  void initState() {
    super.initState();
    _items = const [
      _NotifItem(
        type: _NotifType.orderTaken,
        title: 'Pak Joko ambil ordermu',
        body: 'Servis AC bocor · 1.2 km dari kamu',
        time: 'Baru saja',
        unread: true,
        route: '/order-detail',
      ),
      _NotifItem(
        type: _NotifType.status,
        title: 'Order selesai',
        body: 'Beri rating untuk Mas Anto biar Zasha lain tahu',
        time: '2 jam lalu',
        unread: true,
        route: '/order-detail',
      ),
      _NotifItem(
        type: _NotifType.promo,
        title: 'Promo akhir pekan',
        body: 'Posting jastip dapat prioritas Zasha 2x lebih cepat',
        time: 'Kemarin',
      ),
      _NotifItem(
        type: _NotifType.sistem,
        title: 'Selamat datang di Zasha 🎉',
        body: 'Coba posting order pertamamu — Zasha terdekat siap bantu',
        time: '1 hari lalu',
      ),
    ];
  }

  int get _unreadCount => _items.where((n) => n.unread).length;

  void _markAllRead() {
    setState(() {
      _items = [
        for (final n in _items)
          _NotifItem(
            type: n.type,
            title: n.title,
            body: n.body,
            time: n.time,
            unread: false,
            route: n.route,
          ),
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          ScreenHeader(
            title: 'Notifikasi',
            subtitle: _unreadCount > 0
                ? '$_unreadCount notifikasi belum dibaca'
                : 'Semua sudah dibaca',
            trailing: _unreadCount > 0
                ? Material(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap: _markAllRead,
                      borderRadius: BorderRadius.circular(10),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        child: Text(
                          'Tandai dibaca',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  )
                : null,
          ),
          Expanded(
            child: _items.isEmpty
                ? const _EmptyNotif()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => _NotifTile(
                      item: _items[i],
                      onTap: () {
                        setState(() {
                          _items[i] = _NotifItem(
                            type: _items[i].type,
                            title: _items[i].title,
                            body: _items[i].body,
                            time: _items[i].time,
                            unread: false,
                            route: _items[i].route,
                          );
                        });
                        if (_items[i].route != null) {
                          context.go(_items[i].route!);
                        }
                      },
                    ),
                  ),
          ),
          const BottomNav(activeIndex: 2),
        ],
      ),
    );
  }
}

class _NotifTile extends StatelessWidget {
  final _NotifItem item;
  final VoidCallback onTap;

  const _NotifTile({required this.item, required this.onTap});

  ({IconData icon, Color bg, Color fg}) get _iconStyle {
    switch (item.type) {
      case _NotifType.orderTaken:
        return (
          icon: Icons.handshake_rounded,
          bg: AppColors.info.withValues(alpha: 0.15),
          fg: AppColors.info,
        );
      case _NotifType.status:
        return (
          icon: Icons.check_circle_rounded,
          bg: AppColors.success.withValues(alpha: 0.15),
          fg: AppColors.success,
        );
      case _NotifType.sistem:
        return (
          icon: Icons.info_outline_rounded,
          bg: AppColors.navy.withValues(alpha: 0.1),
          fg: AppColors.navy,
        );
      case _NotifType.promo:
        return (
          icon: Icons.local_offer_rounded,
          bg: AppColors.gold.withValues(alpha: 0.2),
          fg: AppColors.goldDark,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _iconStyle;
    return Material(
      color: item.unread
          ? AppColors.gold.withValues(alpha: 0.06)
          : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: item.unread
                  ? AppColors.gold.withValues(alpha: 0.3)
                  : AppColors.slate200,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: s.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(s.icon, color: s.fg, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate800,
                            ),
                          ),
                        ),
                        if (item.unread)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(left: 6),
                            decoration: const BoxDecoration(
                              color: AppColors.gold,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.slate600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.time,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.slate400,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyNotif extends StatelessWidget {
  const _EmptyNotif();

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
              child: const Text('🔔', style: TextStyle(fontSize: 36)),
            ),
            const SizedBox(height: 14),
            const Text(
              'Belum ada notifikasi',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Update order dan info Zasha akan muncul di sini.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
