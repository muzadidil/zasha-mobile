import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/errors/api_exception.dart';
import '../../../shared/providers/auth_provider.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../theme/colors.dart';
import 'profile_provider.dart';

class AkunScreen extends ConsumerWidget {
  const AkunScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final profile = ref.watch(profileProvider);
    final nama = profile.namaOverride ?? user?.nama ?? 'Calon Pelanggan';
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
                    avatarPath: profile.avatarPath,
                    avatarBytes: profile.avatarBytes,
                    avatarUrl: user?.avatarUrl,
                    onTapAvatar: () => _showAvatarSheet(context, ref),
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
                                onTap: () => context.push('/akun/info'),
                              ),
                              _MenuItem(
                                icon: Icons.location_on_outlined,
                                label: 'Alamat Tersimpan',
                                onTap: () => context.push('/akun/alamat'),
                              ),
                              _MenuItem(
                                icon: Icons.chat_outlined,
                                label: 'Verifikasi WhatsApp',
                                badge: _MenuBadge.verified('Terverifikasi'),
                                onTap: () =>
                                    context.push('/akun/verifikasi-wa'),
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
                                onTap: () => context.push('/akun/rating'),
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
                                onTap: () =>
                                    context.push('/bantuan/cara-kerja'),
                              ),
                              _MenuItem(
                                icon: Icons.quiz_outlined,
                                label: 'FAQ',
                                onTap: () => context.push('/bantuan/faq'),
                              ),
                              _MenuItem(
                                icon: Icons.support_agent_outlined,
                                label: 'Kontak Customer Service',
                                onTap: () => context.push('/bantuan/cs'),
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
                                onTap: () => context.push('/lapor/abuse'),
                              ),
                              _MenuItem(
                                icon: Icons.bug_report_outlined,
                                label: 'Laporkan Bug',
                                danger: true,
                                onTap: () => context.push('/lapor/bug'),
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

  Future<void> _showAvatarSheet(BuildContext context, WidgetRef ref) async {
    final hasAvatar = ref.read(profileProvider).avatarPath != null;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.only(top: 12, bottom: 16),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.slate200,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Foto Profil',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _AvatarOption(
                  icon: Icons.photo_camera_outlined,
                  label: 'Ambil Foto (Kamera)',
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await _pickImage(context, ref, ImageSource.camera);
                  },
                ),
                _AvatarOption(
                  icon: Icons.photo_library_outlined,
                  label: 'Pilih dari Galeri',
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await _pickImage(context, ref, ImageSource.gallery);
                  },
                ),
                if (hasAvatar)
                  _AvatarOption(
                    icon: Icons.delete_outline_rounded,
                    label: 'Hapus Foto',
                    danger: true,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      ref.read(profileProvider.notifier).clearAvatar();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Foto profil dihapus'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickImage(
    BuildContext context,
    WidgetRef ref,
    ImageSource source,
  ) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (picked == null || !context.mounted) return;
      // Web tidak support Image.file → harus pakai bytes.
      // Mobile bisa pakai path (lebih hemat memory).
      final profileNotifier = ref.read(profileProvider.notifier);
      final bytes = await picked.readAsBytes();
      if (!context.mounted) return;
      // 1. Optimistic UI: tampil local dulu biar gak nunggu round-trip.
      if (kIsWeb) {
        profileNotifier.setAvatarBytes(bytes);
      } else {
        profileNotifier.setAvatarPath(picked.path);
      }
      // 2. Upload ke server. Sukses → update authProvider.user supaya
      //    avatar_url kebawa setelah logout/login. Gagal → snackbar
      //    error, biarkan local tetap (user bisa retry).
      try {
        final updatedUser = await ref
            .read(authRepositoryProvider)
            .uploadAvatar(bytes: bytes, filename: picked.name);
        if (!context.mounted) return;
        ref.read(authProvider.notifier).setUser(updatedUser);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Foto profil diperbarui'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } on ApiException catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal ambil foto: ${e.toString().split("\n").first}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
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
  final String? avatarPath;
  final Uint8List? avatarBytes;
  // URL avatar dari server (user.avatarUrl, hasil hydrate /v1/pelanggan/profile).
  // Chain: bytes → path → URL → initial. URL ditaruh setelah local supaya
  // crop hasil ImagePicker (yang baru dipilih, belum upload) tetap muncul
  // sebelum sync server selesai.
  final String? avatarUrl;
  final VoidCallback onTapAvatar;

  const _ProfileHeader({
    required this.nama,
    required this.hp,
    required this.initial,
    required this.onTapAvatar,
    this.avatarPath,
    this.avatarBytes,
    this.avatarUrl,
  });

  Widget _buildAvatarImage() {
    if (avatarBytes != null) {
      return Image.memory(
        avatarBytes!,
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _initialText(),
      );
    }
    if (avatarPath != null) {
      return Image.file(
        File(avatarPath!),
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _initialText(),
      );
    }
    if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      return Image.network(
        avatarUrl!,
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _initialText(),
      );
    }
    return _initialText();
  }

  Widget _initialText() {
    return Text(
      initial,
      style: const TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w900,
        color: AppColors.navy,
      ),
    );
  }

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
                  GestureDetector(
                    onTap: onTapAvatar,
                    behavior: HitTestBehavior.opaque,
                    child: Stack(
                      clipBehavior: Clip.none,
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
                          child: (avatarBytes != null || avatarPath != null)
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: _buildAvatarImage(),
                                )
                              : _buildAvatarImage(),
                        ),
                        Positioned(
                          bottom: -2,
                          right: -2,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: AppColors.gold,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppColors.navy,
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.camera_alt_rounded,
                              color: AppColors.navy,
                              size: 12,
                            ),
                          ),
                        ),
                      ],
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

class _AvatarOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  const _AvatarOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = danger ? AppColors.danger : AppColors.slate800;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: fg, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: fg,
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
