import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../theme/colors.dart';
import '../../../shared/providers/auth_provider.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../akun/profile_provider.dart';
import '../akun/data/alamat_repository.dart';
import '../../../core/errors/api_exception.dart';
import 'categories.dart';
import 'data/kategori_repository.dart';
import 'data/home_stats_repository.dart';
import 'domain/home_stats.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final profile = ref.watch(profileProvider);
    final nama = profile.namaOverride ?? user?.nama ?? 'Pelanggan';
    final avatarUrl = user?.avatarUrl;
    final avatarLocalPath = profile.avatarPath;
    final avatarLocalBytes = profile.avatarBytes;

    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HeroHeader(
                  nama: nama,
                  avatarUrl: avatarUrl,
                  avatarLocalPath: avatarLocalPath,
                  avatarLocalBytes: avatarLocalBytes,
                ),
                Transform.translate(
                  offset: const Offset(0, -40),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: _PostCtaCard(),
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -24),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        _WelcomeBonusBanner(),
                        SizedBox(height: 24),
                        _CategoryGrid(),
                        SizedBox(height: 24),
                        _FeaturedStrip(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: BottomNav(activeIndex: 0),
          ),
          Positioned(
            right: 20,
            bottom: 90,
            child: _Fab(onTap: () => context.push('/form')),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// HERO HEADER
// ============================================================

class _HeroHeader extends StatelessWidget {
  final String nama;
  final String? avatarUrl;
  final String? avatarLocalPath;
  final Uint8List? avatarLocalBytes;

  const _HeroHeader({
    required this.nama,
    this.avatarUrl,
    this.avatarLocalPath,
    this.avatarLocalBytes,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 52, left: 20, right: 20, bottom: 76),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0.0, 0.6, 1.0],
          colors: [
            AppColors.navy,
            AppColors.navyDark,
            AppColors.navyDeepest,
          ],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Mesh blob top-right
          Positioned(
            top: -80,
            right: -80,
            child: Container(
              width: 260,
              height: 260,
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
          // Mesh blob bottom-left
          Positioned(
            bottom: -60,
            left: -50,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.gold.withValues(alpha: 0.10),
                    AppColors.gold.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          // Content
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HeroTopRow(
                nama: nama,
                avatarUrl: avatarUrl,
                avatarLocalPath: avatarLocalPath,
                avatarLocalBytes: avatarLocalBytes,
              ),
              const SizedBox(height: 16),
              const _LocationPill(),
              const SizedBox(height: 20),
              const _Headline(),
              const SizedBox(height: 18),
              const _StatChips(),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroTopRow extends StatelessWidget {
  final String nama;
  final String? avatarUrl;
  final String? avatarLocalPath;
  final Uint8List? avatarLocalBytes;

  const _HeroTopRow({
    required this.nama,
    this.avatarUrl,
    this.avatarLocalPath,
    this.avatarLocalBytes,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          onTap: () => context.go('/akun'),
          behavior: HitTestBehavior.opaque,
          child: _Avatar(
            nama: nama,
            url: avatarUrl,
            localPath: avatarLocalPath,
            localBytes: avatarLocalBytes,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: () => context.go('/akun'),
            behavior: HitTestBehavior.opaque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Halo,',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '$nama 👋',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        _BellButton(),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  final String nama;
  final String? url;
  final String? localPath;
  final Uint8List? localBytes;

  const _Avatar({
    required this.nama,
    this.url,
    this.localPath,
    this.localBytes,
  });

  Widget _picture(String initial) {
    // Prioritas: bytes (web-safe) → file path (mobile) → URL → initial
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
      return Image.network(
        url!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _initialFallback(initial),
      );
    }
    return _initialFallback(initial);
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
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.3),
            blurRadius: 8,
          ),
        ],
      ),
      child: ClipOval(
        child: _picture(initial),
      ),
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

class _BellButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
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
              // Dot indicator dihapus sampai ada API unread count.
              // Sebelumnya hardcoded selalu nyala = misleading user.
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationPill extends ConsumerWidget {
  const _LocationPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Pill location ambil label dari alamat default user. Kalau belum ada
    // alamat tersimpan (atau lagi loading/error), tampil "Set lokasi" yang
    // tap-nya tetap ke /akun/alamat supaya user bisa tambah.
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.place, color: AppColors.gold, size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down,
                color: Colors.white.withValues(alpha: 0.7),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Headline extends StatelessWidget {
  const _Headline();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: RichText(
            text: const TextSpan(
              style: TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
              children: [
                TextSpan(text: 'Butuh apa aja, '),
                TextSpan(
                  text: 'Zasha',
                  style: TextStyle(color: AppColors.gold),
                ),
                TextSpan(
                  text: ' aja.',
                  style: TextStyle(color: AppColors.gold),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Icon(Icons.auto_awesome, color: AppColors.gold, size: 24),
        ),
      ],
    );
  }
}

class _StatChips extends ConsumerWidget {
  const _StatChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(homeStatsProvider);
    final kategoriList = ref.watch(kategoriListProvider);

    final mitraValue = stats.maybeWhen(
      data: (s) => s.mitraAktif.toString(),
      orElse: () => '—',
    );
    final kategoriValue = kategoriList.maybeWhen(
      data: (list) => list.length.toString(),
      orElse: () => '—',
    );
    final terdaftarValue = stats.maybeWhen(
      data: (s) => s.totalTerdaftar.toString(),
      orElse: () => '—',
    );

    return Row(
      children: [
        Expanded(child: _StatChip(value: mitraValue, label: 'Zasha aktif')),
        const SizedBox(width: 8),
        Expanded(child: _StatChip(value: kategoriValue, label: 'Kategori')),
        const SizedBox(width: 8),
        Expanded(
          child: _StatChip(value: terdaftarValue, label: 'Zasha terdaftar'),
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final String value;
  final String label;

  const _StatChip({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: AppColors.gold,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ============================================================
// POST CTA CARD
// ============================================================

class _PostCtaCard extends StatelessWidget {
  const _PostCtaCard();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      elevation: 0,
      child: InkWell(
        onTap: () => context.push('/form'),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.15),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.navy, AppColors.navyDark],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.add,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: AppColors.gold,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 10,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Posting Order Baru',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Atur sendiri budget & kebutuhanmu',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.slate600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.bgWash,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.chevron_right,
                  color: AppColors.navy,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// WELCOME BONUS BANNER
// ============================================================

class _WelcomeBonusBanner extends StatelessWidget {
  const _WelcomeBonusBanner();

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(20),
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push('/jadi-zasha'),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.gold, AppColors.goldDark],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AppColors.gold.withValues(alpha: 0.3),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: Text('🎁', style: TextStyle(fontSize: 26)),
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WELCOME BONUS',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Saldo Rp 25.000',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Jadi Zasha → kerja fleksibel',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: Colors.white,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// KATEGORI GRID
// ============================================================

class _CategoryGrid extends ConsumerWidget {
  const _CategoryGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncList = ref.watch(kategoriListProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Mau bantuan apa?',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate800,
                ),
              ),
              GestureDetector(
                onTap: () => context.push('/category-picker'),
                child: const Text(
                  'Semua',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        asyncList.when(
          loading: () => const _CategoryGridSkeleton(),
          error: (e, _) => _CategoryGridError(
            message: e is ApiException ? e.message : 'Gagal memuat kategori.',
            onRetry: () => ref.invalidate(kategoriListProvider),
          ),
          data: (list) {
            if (list.isEmpty) {
              return const _CategoryGridError(
                message: 'Belum ada kategori tersedia.',
                onRetry: null,
              );
            }
            final items = list.take(8).toList(growable: false);
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.85,
              children: [
                for (int i = 0; i < items.length; i++)
                  _CategoryTile(category: items[i], indexEven: i.isEven),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CategoryGridSkeleton extends StatelessWidget {
  const _CategoryGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 4,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.85,
      children: List.generate(
        8,
        (_) => Container(
          decoration: BoxDecoration(
            color: AppColors.slate50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.slate200),
          ),
        ),
      ),
    );
  }
}

class _CategoryGridError extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const _CategoryGridError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.slate800,
                height: 1.4,
              ),
            ),
          ),
          if (onRetry != null) ...[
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
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final Kategori category;
  final bool indexEven;

  const _CategoryTile({required this.category, required this.indexEven});

  @override
  Widget build(BuildContext context) {
    final tint = indexEven ? AppColors.navy : AppColors.gold;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => context.push('/form?kategori=${category.slug}'),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tint.withValues(alpha: 0.18)),
            color: tint.withValues(alpha: 0.04),
          ),
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(category.icon, size: 28, color: AppColors.navy),
              const SizedBox(height: 6),
              Text(
                category.nama,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.slate800,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// FEATURED STRIP
// ============================================================

class _FeaturedStrip extends ConsumerWidget {
  const _FeaturedStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(homeStatsProvider);

    return stats.when(
      loading: () => const _FeaturedStripShell(child: _FeaturedSkeleton()),
      error: (_, _) => const SizedBox.shrink(),
      data: (s) {
        if (s.orderanTerbaru.isEmpty) {
          return const _FeaturedStripShell(child: _FeaturedEmpty());
        }
        return _FeaturedStripShell(
          child: Column(
            children: [
              for (int i = 0; i < s.orderanTerbaru.length; i++) ...[
                _FeaturedRow(order: s.orderanTerbaru[i]),
                if (i < s.orderanTerbaru.length - 1) ...[
                  const SizedBox(height: 10),
                  Divider(
                    color: Colors.white.withValues(alpha: 0.1),
                    height: 1,
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _FeaturedStripShell extends StatelessWidget {
  final Widget child;

  const _FeaturedStripShell({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(100),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
            ),
            child: const Text(
              'Orderan Terbaru',
              style: TextStyle(
                color: AppColors.gold,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Aktivitas terbaru',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _FeaturedRow extends ConsumerWidget {
  final OrderTerbaru order;

  const _FeaturedRow({required this.order});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final displayTitle = (order.title != null && order.title!.isNotEmpty)
        ? order.title!
        : _kategoriLabel(order.kategori);
    final relativeTime = _formatRelativeTime(order.createdAt);
    final emoji = _kategoriEmoji(order.kategori);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () => _openPostOrder(context, ref),
        borderRadius: BorderRadius.circular(10),
        splashColor: Colors.white.withValues(alpha: 0.08),
        highlightColor: Colors.white.withValues(alpha: 0.04),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(emoji, style: const TextStyle(fontSize: 20)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_kategoriLabel(order.kategori)} · $relativeTime',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 11,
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

  void _openPostOrder(BuildContext context, WidgetRef ref) {
    final list = ref.read(kategoriListProvider).asData?.value ?? const [];
    final raw = order.kategori.trim();
    final needle = raw.toLowerCase();
    final matches = list.where(
      (k) =>
          k.slug.toLowerCase() == needle ||
          k.nama.toLowerCase() == needle,
    );
    final slug = matches.isNotEmpty ? matches.first.slug : null;
    if (slug != null && slug.isNotEmpty) {
      context.push('/form?kategori=$slug');
    } else {
      context.push('/form');
    }
  }
}

class _FeaturedSkeleton extends StatelessWidget {
  const _FeaturedSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(3, (i) {
        return Padding(
          padding: EdgeInsets.only(bottom: i < 2 ? 18 : 0),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 12,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 10,
                      width: 120,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 56,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _FeaturedEmpty extends StatelessWidget {
  const _FeaturedEmpty();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        'Belum ada aktivitas',
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.7),
          fontSize: 12,
        ),
      ),
    );
  }
}

String _formatRelativeTime(DateTime when) {
  final diff = DateTime.now().difference(when);
  if (diff.inSeconds < 60) return 'baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  final weeks = (diff.inDays / 7).floor();
  if (weeks < 5) return '$weeks mgg lalu';
  final months = (diff.inDays / 30).floor();
  if (months < 12) return '$months bln lalu';
  return '${(diff.inDays / 365).floor()} thn lalu';
}

String _kategoriLabel(String slug) {
  const map = {
    'pindahan': 'Pindahan',
    'tukang_bangunan': 'Tukang Bangunan',
    'bersih_rumah': 'Bersih Rumah',
    'jasa_coding': 'Jasa Coding',
    'jasa_desain': 'Jasa Desain',
    'jasa_tulis': 'Jasa Tulis',
    'servis_hp_laptop': 'Servis HP/Laptop',
    'servis_elektronik': 'Servis Elektronik',
    'pijat': 'Pijat',
    'lainnya': 'Lainnya',
  };
  return map[slug] ?? (slug.isEmpty ? 'Lainnya' : slug);
}

String _kategoriEmoji(String slug) {
  const map = {
    'pindahan': '📦',
    'tukang_bangunan': '🔨',
    'bersih_rumah': '🧹',
    'jasa_coding': '💻',
    'jasa_desain': '🎨',
    'jasa_tulis': '✍️',
    'servis_hp_laptop': '📱',
    'servis_elektronik': '🔌',
    'pijat': '💆',
    'lainnya': '✨',
  };
  return map[slug] ?? '✨';
}


// ============================================================
// FAB
// ============================================================

class _Fab extends StatelessWidget {
  final VoidCallback onTap;

  const _Fab({required this.onTap});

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
