import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/colors.dart';
import '../../akun/data/alamat_repository.dart';
import '../../notifikasi/data/notification_repository.dart';

/// Elemen "chrome" beranda yang dipakai LEBIH DARI SATU layar tab —
/// diekstrak dari private widget di `home_screen.dart` saat beranda
/// dirombak jadi katalog (case-5).
///
/// Sebelum case-5 semua ini private di `home_screen.dart` karena cuma satu
/// layar yang memakainya. Sekarang beranda (katalog) DAN tab "Jasa"
/// sama-sama butuh avatar/bell/lokasi/FAB — dipublikkan ke sini supaya
/// tidak ada dua salinan yang bisa drift beda perilaku.
///
/// Isi widget TIDAK diubah dari versi lama, cuma dipindah + di-publik-kan.

/// Avatar user 44x44, ring gold. Prioritas sumber gambar:
/// bytes (web-safe) → file path (mobile) → URL → inisial nama.
class HomeAvatar extends StatelessWidget {
  final String nama;
  final String? url;
  final String? localPath;
  final Uint8List? localBytes;

  const HomeAvatar({
    super.key,
    required this.nama,
    this.url,
    this.localPath,
    this.localBytes,
  });

  Widget _picture(String initial) {
    if (localBytes != null) {
      return Image.memory(
        localBytes!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _initialFallback(initial),
      );
    }
    if (localPath != null && localPath!.isNotEmpty) {
      return Image.file(
        File(localPath!),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _initialFallback(initial),
      );
    }
    if (url != null && url!.isNotEmpty) {
      // CachedNetworkImage punya in-memory + disk cache + retry pas error
      // transient — jauh lebih tahan flaky network dibanding Image.network.
      return CachedNetworkImage(
        imageUrl: url!,
        fit: BoxFit.cover,
        placeholder: (_, _) => _placeholderCircle(),
        errorWidget: (_, _, _) => _initialFallback(initial),
      );
    }
    return _initialFallback(initial);
  }

  Widget _placeholderCircle() {
    return Container(color: Colors.white.withValues(alpha: 0.08));
  }

  @override
  Widget build(BuildContext context) {
    final initial = nama.trim().isNotEmpty ? nama.trim()[0].toUpperCase() : '?';
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.6),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(color: AppColors.gold.withValues(alpha: 0.3), blurRadius: 8),
        ],
      ),
      child: ClipOval(child: _picture(initial)),
    );
  }

  Widget _initialFallback(String initial) {
    return Container(
      color: AppColors.navyDark,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Placeholder bulat gray buat avatar selama hydrate. Sama ukuran +
/// posisi sama [HomeAvatar] (44x44) biar layout gak loncat pas swap.
class HomeAvatarSkeleton extends StatelessWidget {
  const HomeAvatarSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.12),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.3),
          width: 2,
        ),
      ),
    );
  }
}

/// Ikon lonceng + badge unread. Badge cuma muncul kalau API sukses
/// balikin count > 0 — loading / error / 0 → badge HIDDEN (no fake
/// indicator).
class HomeBellButton extends ConsumerWidget {
  const HomeBellButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).maybeWhen(
          data: (n) => n,
          orElse: () => 0,
        );
    return Material(
      color: Colors.white.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => context.go('/notifikasi'),
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 42,
          height: 42,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              const Icon(
                Icons.notifications_outlined,
                color: Colors.white,
                size: 22,
              ),
              if (unread > 0)
                Positioned(
                  top: 6,
                  right: 4,
                  child: HomeUnreadBadge(count: unread),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Badge merah-gold di pojok kanan-atas ikon bell. Tampilin angka real
/// sampai 9, lewat itu jadi "9+".
class HomeUnreadBadge extends StatelessWidget {
  final int count;
  const HomeUnreadBadge({super.key, required this.count});

  @override
  Widget build(BuildContext context) {
    final text = count > 9 ? '9+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.gold,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.navy, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: const TextStyle(
          color: AppColors.navyDark,
          fontSize: 9,
          fontWeight: FontWeight.w900,
          height: 1,
        ),
      ),
    );
  }
}

/// Pill lokasi — label dari alamat default user. Kalau belum ada alamat
/// tersimpan (atau lagi loading/error), tampil "Set lokasi" yang tap-nya
/// tetap ke /akun/alamat supaya user bisa tambah.
class HomeLocationPill extends ConsumerWidget {
  /// Versi ringkas untuk top bar katalog (case-5) — font & padding lebih
  /// kecil supaya muat sebaris dengan ikon lain.
  final bool compact;

  const HomeLocationPill({super.key, this.compact = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncAlamats = ref.watch(alamatsProvider);
    final label = asyncAlamats.maybeWhen(
      data: (res) {
        if (res.alamats.isEmpty) return 'Set lokasi';
        final defaults = res.alamats.where((a) => a.isDefault);
        final pick = defaults.isNotEmpty ? defaults.first : res.alamats.first;
        final l = pick.label.trim();
        return l.isEmpty ? 'Set lokasi' : l;
      },
      orElse: () => 'Set lokasi',
    );

    return Material(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(100),
      child: InkWell(
        onTap: () => context.push('/akun/alamat'),
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 6 : 8,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.place,
                color: AppColors.gold,
                size: compact ? 14 : 16,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: compact ? 12 : 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down,
                color: Colors.white.withValues(alpha: 0.7),
                size: compact ? 16 : 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// FAB gold bulat — entry point posting order jasa (`/form`).
class HomeFab extends StatelessWidget {
  final VoidCallback onTap;

  const HomeFab({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(29),
        child: Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.gold, AppColors.goldDark],
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.gold.withValues(alpha: 0.5),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Icon(Icons.add, color: AppColors.navy, size: 30),
        ),
      ),
    );
  }
}
