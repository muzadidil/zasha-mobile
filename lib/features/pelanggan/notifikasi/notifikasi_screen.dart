import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/api_exception.dart';
import '../../../shared/widgets/back_exit_guard.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../shared/widgets/screen_header.dart';
import '../../../theme/colors.dart';
import 'data/notification_repository.dart';
import 'domain/notification.dart';

/// Tag visual untuk styling tile — di-derive dari `NotifItem.type` (string
/// backend). Bukan domain — cuma UI hint.
enum _NotifVisual { orderTaken, status, sistem, promo }

_NotifVisual _visualFromType(String type) {
  switch (type.toLowerCase()) {
    case 'order_taken':
    case 'order_matched':
    case 'bidding_taken':
      return _NotifVisual.orderTaken;
    case 'order_done':
    case 'order_selesai':
    case 'status':
    case 'status_changed':
      return _NotifVisual.status;
    case 'promo':
      return _NotifVisual.promo;
    case 'sistem':
    case 'system':
    default:
      return _NotifVisual.sistem;
  }
}

String _formatRelativeTime(DateTime t) {
  final diff = DateTime.now().difference(t);
  if (diff.inMinutes < 1) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  return '${(diff.inDays / 7).floor()} minggu lalu';
}

class NotifikasiScreen extends ConsumerStatefulWidget {
  const NotifikasiScreen({super.key});

  @override
  ConsumerState<NotifikasiScreen> createState() => _NotifikasiScreenState();
}

class _NotifikasiScreenState extends ConsumerState<NotifikasiScreen> {
  bool _markingAll = false;
  bool _deletingAllRead = false;

  /// Set UUID notif yang sudah swipe-dismiss tapi belum ke-confirm hapus
  /// di backend (atau sudah hapus tapi refetch provider belum selesai).
  /// Filter di build supaya item langsung hilang dari tree SYNCHRONOUS
  /// pas onDismissed fire — kalau tunggu `ref.invalidate` (async refetch),
  /// Dismissible state=dismissed tapi data masih ada → assertion
  /// "A dismissed Dismissible widget is still part of the tree".
  final Set<String> _pendingDeleteIds = <String>{};

  Future<void> _onTapItem(NotifItem item) async {
    if (item.read) return;
    try {
      await ref.read(notificationsRepositoryProvider).markRead(item.id);
      if (!mounted) return;
      ref.invalidate(notificationsListProvider);
      ref.invalidate(unreadCountProvider);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _markAllRead() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try {
      await ref.read(notificationsRepositoryProvider).markAllRead();
      if (!mounted) return;
      ref.invalidate(notificationsListProvider);
      ref.invalidate(unreadCountProvider);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _onRefresh() async {
    ref.invalidate(notificationsListProvider);
    ref.invalidate(unreadCountProvider);
    // Tunggu fetch baru selesai supaya RefreshIndicator gak nutup prematurely.
    await ref.read(notificationsListProvider.future);
  }

  /// Hapus 1 notif (swipe-to-dismiss). Backend privacy guard di server.
  /// Invalidate list + unread count setelah sukses supaya state ter-sync.
  /// Flow:
  /// 1. SYNC: add ID ke `_pendingDeleteIds` + setState → item hilang dari
  ///    list di build berikutnya (filter sebelum render). Cegah assertion
  ///    "dismissed widget still in tree".
  /// 2. ASYNC: POST DELETE ke backend.
  /// 3a. Success: invalidate provider, tunggu refetch selesai, baru remove
  ///     dari pending set (kalau dibuang duluan, item sempet flash muncul
  ///     lagi pas list lama masih cached).
  /// 3b. Fail: remove dari pending set (item muncul lagi) + SnackBar.
  Future<void> _deleteOne(NotifItem item) async {
    // Guard: id kosong = parser gak nemu field UUID di payload backend
    // (field beda nama / missing). Kirim DELETE /notifications/ → backend
    // 404. Stop di sini + force refetch (list lama mungkin masih cached).
    if (item.id.isEmpty) {
      ref.invalidate(notificationsListProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Notif ini tidak punya ID valid — tidak bisa dihapus. '
            'Coba refresh halaman.',
          ),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _pendingDeleteIds.add(item.id));
    try {
      await ref.read(notificationsRepositoryProvider).deleteOne(item.id);
      if (!mounted) return;
      ref.invalidate(notificationsListProvider);
      ref.invalidate(unreadCountProvider);
      await ref.read(notificationsListProvider.future);
      if (!mounted) return;
      setState(() => _pendingDeleteIds.remove(item.id));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _pendingDeleteIds.remove(item.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _pendingDeleteIds.remove(item.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal menghapus notifikasi.'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Hapus SEMUA notif yang sudah dibaca. Tampilkan confirmation dialog
  /// sebelum eksekusi — gak ada undo di backend.
  Future<void> _deleteAllRead() async {
    if (_deletingAllRead) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus notif yang sudah dibaca?'),
        content: const Text(
          'Semua notifikasi yang sudah kamu baca akan dihapus permanen. '
          'Notifikasi yang belum dibaca tetap ada.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _deletingAllRead = true);
    try {
      final count = await ref
          .read(notificationsRepositoryProvider)
          .deleteAllRead();
      if (!mounted) return;
      ref.invalidate(notificationsListProvider);
      ref.invalidate(unreadCountProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? '$count notif dihapus.'
                : 'Tidak ada notif terbaca untuk dihapus.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _deletingAllRead = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncList = ref.watch(notificationsListProvider);
    final asyncUnread = ref.watch(unreadCountProvider);

    final unread = asyncUnread.maybeWhen(data: (n) => n, orElse: () => 0);
    final totalItems = asyncList.maybeWhen(
      data: (items) => items.length,
      orElse: () => 0,
    );
    final hasReadItems = totalItems > unread;
    final subtitle = unread > 0
        ? '$unread notifikasi belum dibaca'
        : 'Semua sudah dibaca';

    return BackExitGuard(
      isHome: false,
      child: Scaffold(
        backgroundColor: AppColors.bgWash,
        body: Column(
          children: [
            ScreenHeader(
              title: 'Notifikasi',
              subtitle: subtitle,
              trailing: (unread > 0 || hasReadItems)
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (unread > 0)
                          _HeaderPill(
                            label: 'Tandai dibaca',
                            loading: _markingAll,
                            onTap: _markingAll ? null : _markAllRead,
                          ),
                        if (unread > 0 && hasReadItems)
                          const SizedBox(width: 6),
                        if (hasReadItems)
                          _HeaderIconButton(
                            icon: Icons.delete_sweep_outlined,
                            tooltip: 'Hapus yang sudah dibaca',
                            loading: _deletingAllRead,
                            onTap: _deletingAllRead ? null : _deleteAllRead,
                          ),
                      ],
                    )
                  : null,
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _onRefresh,
                child: asyncList.when(
                  loading: () => const _NotifListSkeleton(),
                  error: (e, _) => _NotifListError(
                    message: e is ApiException
                        ? e.message
                        : 'Gagal memuat notifikasi.',
                    onRetry: () => ref.invalidate(notificationsListProvider),
                  ),
                  data: (raw) {
                    // Filter SYNC item yang sedang dihapus — supaya
                    // Dismissible-nya hilang dari tree segera setelah
                    // onDismissed fire, sebelum provider refetch selesai.
                    final items = _pendingDeleteIds.isEmpty
                        ? raw
                        : raw
                            .where((i) => !_pendingDeleteIds.contains(i.id))
                            .toList(growable: false);
                    if (items.isEmpty) {
                      // RefreshIndicator butuh scrollable supaya bisa di-swipe
                      // walaupun lagi empty.
                      return ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 80),
                          _EmptyNotif(),
                        ],
                      );
                    }
                    return ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final item = items[i];
                        // Skip Dismissible kalau id kosong (parser gak
                        // dapat field UUID dari backend). Tanpa skip:
                        // (a) ValueKey('notif-') duplikat kalau ada >=2,
                        //     trigger "Duplicate GlobalKey" assertion;
                        // (b) swipe akan POST DELETE /notifications/ → 404.
                        if (item.id.isEmpty) {
                          return _NotifTile(
                            item: item,
                            onTap: () => _onTapItem(item),
                          );
                        }
                        return Dismissible(
                          // key WAJIB stable + unik — pakai UUID backend
                          // supaya state animasi dismiss bener saat list
                          // di-rebuild dari ref.invalidate.
                          key: ValueKey('notif-${item.id}'),
                          // Cuma swipe kiri (kanan-ke-kiri) = pattern umum
                          // hapus di Gmail/WA. Swipe kanan reserved.
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20),
                            decoration: BoxDecoration(
                              color: AppColors.danger,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.delete_outline,
                                    color: Colors.white, size: 20),
                                SizedBox(width: 6),
                                Text(
                                  'Hapus',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          onDismissed: (_) => _deleteOne(item),
                          child: _NotifTile(
                            item: item,
                            onTap: () => _onTapItem(item),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            const BottomNav(activeIndex: 2),
          ],
        ),
      ),
    );
  }
}

// ── Header trailing buttons ─────────────────────────────────────────────

class _HeaderPill extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onTap;

  const _HeaderPill({
    required this.label,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: loading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool loading;
  final VoidCallback? onTap;

  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Tooltip(
          message: tooltip,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: loading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(icon, color: Colors.white, size: 16),
          ),
        ),
      ),
    );
  }
}

class _NotifTile extends StatelessWidget {
  final NotifItem item;
  final VoidCallback onTap;

  const _NotifTile({required this.item, required this.onTap});

  ({IconData icon, Color bg, Color fg}) get _iconStyle {
    switch (_visualFromType(item.type)) {
      case _NotifVisual.orderTaken:
        return (
          icon: Icons.handshake_rounded,
          bg: AppColors.info.withValues(alpha: 0.15),
          fg: AppColors.info,
        );
      case _NotifVisual.status:
        return (
          icon: Icons.check_circle_rounded,
          bg: AppColors.success.withValues(alpha: 0.15),
          fg: AppColors.success,
        );
      case _NotifVisual.sistem:
        return (
          icon: Icons.info_outline_rounded,
          bg: AppColors.navy.withValues(alpha: 0.1),
          fg: AppColors.navy,
        );
      case _NotifVisual.promo:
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
    final unread = !item.read;
    final title = item.title?.trim().isNotEmpty == true
        ? item.title!
        : '(Tanpa judul)';
    final body = item.body?.trim().isNotEmpty == true ? item.body! : null;
    return Material(
      color: unread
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
              color: unread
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
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate800,
                            ),
                          ),
                        ),
                        if (unread)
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
                    if (body != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.slate600,
                          height: 1.4,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      _formatRelativeTime(item.createdAt),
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

class _NotifListSkeleton extends StatelessWidget {
  const _NotifListSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      itemCount: 5,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, _) => Container(
        height: 76,
        decoration: BoxDecoration(
          color: AppColors.slate50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.slate200),
        ),
      ),
    );
  }
}

class _NotifListError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _NotifListError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.danger.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border:
                Border.all(color: AppColors.danger.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline,
                  color: AppColors.danger, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.slate800,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: onRetry,
                child: const Text(
                  'Coba lagi',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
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
              'Notif bakal muncul di sini saat ada tawaran mitra, '
              'order kamu deal, atau ada info penting dari Zasha.',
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
