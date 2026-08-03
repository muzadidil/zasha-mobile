import 'dart:io';
import 'dart:typed_data';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../theme/colors.dart';
import '../../../shared/providers/auth_provider.dart';
import '../../../shared/widgets/back_exit_guard.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../akun/profile_provider.dart';
import '../akun/data/alamat_repository.dart';
import '../notifikasi/data/notification_repository.dart';
import '../jastip/domain/jastip_models.dart';
import '../jastip/state/jastip_beranda_notifier.dart';
import '../../../core/errors/api_exception.dart';
import 'categories.dart';
import 'data/kategori_repository.dart';
import 'domain/kategori.dart';
import 'data/home_stats_repository.dart';
import 'domain/home_stats.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BackExitGuard(
      isHome: true,
      child: Scaffold(
        backgroundColor: AppColors.bgWash,
        body: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _HeroHeader(),
                  Transform.translate(
                    offset: const Offset(0, -40),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: _PromoBanner(),
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -24),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          _JastipBanner(),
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
      ),
    );
  }
}

// ============================================================
// HERO HEADER
// ============================================================

/// Self-healing hero header.
///
/// Watches authProvider + profileProvider langsung. Kalau `state.user == null`
/// (mis. splash hydrate fail silent → user masuk home tanpa data), header:
/// 1. Tampil skeleton placeholder (gray circle + gray bar) untuk avatar+nama.
/// 2. Trigger `hydrateFromServer()` SEKALI di post-frame.
/// 3. Pas sukses → `state.user` ke-set → rebuild → render normal.
/// 4. Pas gagal → flag `_hydrateAttempted=true` → fallback ke "Pelanggan"
///    (perilaku sebelumnya). Tidak looping.
///
/// State retry adalah local untuk widget ini saja (max 1x per header mount).
/// Tidak nyentuh AuthNotifier internal — cuma panggil method publik yang ada.
class _HeroHeader extends ConsumerStatefulWidget {
  const _HeroHeader();

  @override
  ConsumerState<_HeroHeader> createState() => _HeroHeaderState();
}

class _HeroHeaderState extends ConsumerState<_HeroHeader> {
  bool _hydrateAttempted = false;
  bool _hydrateInFlight = false;

  void _triggerHydrateOnce() {
    if (_hydrateInFlight || _hydrateAttempted) return;
    _hydrateInFlight = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await ref.read(authProvider.notifier).hydrateFromServer();
      } on ApiException catch (e) {
        // Token expired/invalid → logout + balik ke /login. Pindahan dari
        // splash (splash sekarang langsung ke /home tanpa hydrate), jadi ini
        // satu-satunya tempat 401-logout ke-handle sekarang. Error lain
        // (offline / 5xx) → telan, fallback render ke "Pelanggan".
        if (e.statusCode == 401) {
          await ref.read(authProvider.notifier).logout();
          if (!mounted) return;
          context.go('/login');
          return;
        }
      } catch (_) {
        // Telan — fallback render handles UI state.
      }
      if (!mounted) return;
      setState(() {
        _hydrateAttempted = true;
        _hydrateInFlight = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final profile = ref.watch(profileProvider);

    // Skeleton hanya kalau user belum ter-hydrate & belum pernah dicoba.
    // Kalau sudah dicoba dan tetap null → fallback ke "Pelanggan".
    final isLoading = user == null && !_hydrateAttempted;
    if (isLoading) {
      _triggerHydrateOnce();
    }

    final nama = profile.namaOverride ?? user?.nama ?? 'Pelanggan';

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
                avatarUrl: user?.avatarUrl,
                avatarLocalPath: profile.avatarPath,
                avatarLocalBytes: profile.avatarBytes,
                isLoading: isLoading,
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
  // Loading = hydrate /profile lagi jalan. Avatar+nama ganti placeholder
  // gray. Bell + tap area tetap fungsional supaya user gak ke-block.
  final bool isLoading;

  const _HeroTopRow({
    required this.nama,
    this.avatarUrl,
    this.avatarLocalPath,
    this.avatarLocalBytes,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          // .push (bukan .go) — buka /akun sebagai sub-screen dgn back ke
          // home. Tap avatar di hero header BUKAN tab-switch (BottomNav
          // sudah handle itu di Akun tab).
          onTap: () => context.push('/akun'),
          behavior: HitTestBehavior.opaque,
          child: isLoading
              ? const _AvatarSkeleton()
              : _Avatar(
                  nama: nama,
                  url: avatarUrl,
                  localPath: avatarLocalPath,
                  localBytes: avatarLocalBytes,
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: () => context.push('/akun'),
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
                if (isLoading)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    width: 140,
                    height: 16,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  )
                else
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

/// Placeholder bulat gray buat avatar selama hydrate. Sama ukuran +
/// posisi sama _Avatar (44x44) biar layout gak loncat pas swap.
class _AvatarSkeleton extends StatelessWidget {
  const _AvatarSkeleton();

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
      // CachedNetworkImage punya in-memory + disk cache (lewat
      // flutter_cache_manager) + retry pas error transient — jauh lebih
      // tahan flaky network dibanding Image.network bawaan, terutama
      // di Flutter web yang sering re-fetch tiap rebuild.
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
    // Ring abu halus selama avatar di-download. Subtle, gak ngebut
    // (animated spinner di-skip biar gak distracting di header).
    return Container(
      color: Colors.white.withValues(alpha: 0.08),
    );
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

class _BellButton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Badge cuma muncul kalau API sukses balikin count > 0. Loading / error /
    // 0 → badge HIDDEN (no fake indicator).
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
                  child: _UnreadBadge(count: unread),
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
class _UnreadBadge extends StatelessWidget {
  final int count;
  const _UnreadBadge({required this.count});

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
    final sellerCount = ref.watch(sellerAktifCountProvider);

    final mitraValue = stats.maybeWhen(
      data: (s) => s.mitraAktif.toString(),
      orElse: () => '—',
    );
    final kategoriValue = kategoriList.maybeWhen(
      data: (list) => list.length.toString(),
      orElse: () => '—',
    );
    // Seller aktif = jumlah toko unik yang punya produk di katalog jastip
    // (diturunkan client-side dari /v1/jastip/produk — lihat provider).
    final sellerValue = sellerCount.maybeWhen(
      data: (n) => n.toString(),
      orElse: () => '—',
    );

    return Row(
      children: [
        Expanded(child: _StatChip(value: mitraValue, label: 'Zasha aktif')),
        const SizedBox(width: 8),
        Expanded(child: _StatChip(value: kategoriValue, label: 'Kategori')),
        const SizedBox(width: 8),
        Expanded(
          child: _StatChip(value: sellerValue, label: 'Seller aktif'),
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
// PROMO BANNER — dipasang di slot bekas _PostCtaCard. Watch
// `jastipPromoProvider` (fetch GET /v1/jastip/produk/promo, max 10 item).
// Hidden total (SizedBox.shrink) saat error atau empty — biar gak ada
// kotak kosong yg ngeganggu visual hero.
// ============================================================

class _PromoBanner extends ConsumerWidget {
  const _PromoBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(jastipPromoProvider);
    return async.when(
      loading: () => const _PromoBannerSkeleton(),
      // Sembunyikan total saat error / empty — jangan kotak kosong.
      error: (_, _) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();
        return _PromoBannerContent(items: items);
      },
    );
  }
}

class _PromoBannerContent extends StatelessWidget {
  final List<JastipProduk> items;
  const _PromoBannerContent({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 0, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Harga Miring 🔥',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate800,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => context.push('/jastip'),
                  child: const Text(
                    'Lihat semua',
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
          const SizedBox(height: 12),
          SizedBox(
            height: 170,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 14),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _PromoBannerCard(
                produk: items[i],
                onTap: () => context.push('/jastip/produk/${items[i].id}'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PromoBannerCard extends StatelessWidget {
  final JastipProduk produk;
  final VoidCallback onTap;
  const _PromoBannerCard({required this.produk, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Decode foto seukuran tampil (124 logical px × DPR), bukan full-res, biar
    // memori + waktu decode kecil. Global byte-cap di main.dart nutup sisanya.
    final cacheW = (124 * MediaQuery.devicePixelRatioOf(context)).round();
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 140,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.slate200),
          ),
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 124,
                  height: 100,
                  child: produk.foto != null && produk.foto!.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: produk.foto!,
                          fit: BoxFit.cover,
                          memCacheWidth: cacheW,
                          placeholder: (_, _) =>
                              Container(color: AppColors.slate100),
                          errorWidget: (_, _, _) =>
                              const _PromoImageFallback(),
                        )
                      : const _PromoImageFallback(),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                produk.nama,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.slate800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _formatRpHome(produk.harga),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PromoImageFallback extends StatelessWidget {
  const _PromoImageFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.slate100,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_outlined,
        color: AppColors.slate400,
        size: 28,
      ),
    );
  }
}

class _PromoBannerSkeleton extends StatelessWidget {
  const _PromoBannerSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 0, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: AppColors.slate200,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 100,
                  height: 14,
                  decoration: BoxDecoration(
                    color: AppColors.slate100,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 170,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 14),
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, _) => Container(
                width: 140,
                decoration: BoxDecoration(
                  color: AppColors.slate50,
                  border: Border.all(color: AppColors.slate200),
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatRpHome(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return 'Rp ${buf.toString()}';
}

/// Compact counter (mitra/order) supaya angka besar tidak overflow di card
/// kategori 4-kolom. Format Indonesia (koma sebagai pemisah desimal).
/// Spec:
///   < 1000  → literal              (999       → "999")
///   1-9.9k  → "X,Yk" / "Xk"        (1500      → "1,5k", 1000 → "1k")
///   >= 10k  → "XXk" tanpa desimal  (10000     → "10k", 100000 → "100k")
String _formatCompact(int n) {
  if (n < 1000) return n.toString();
  if (n < 10000) {
    final whole = n ~/ 1000;
    final tenths = (n % 1000) ~/ 100;
    return tenths == 0 ? '${whole}k' : '$whole,${tenths}k';
  }
  return '${n ~/ 1000}k';
}

// ============================================================
// JASTIP BANNER (entry ke katalog jastip)
// ============================================================

/// Banner di beranda — ganti dari "Welcome Bonus Rp 25.000" → tombol masuk
/// katalog Jastip. Style sama (gold gradient + ikon navy) supaya footprint
/// visual beranda tidak berubah; cuma copy + onTap yang berbeda.
class _JastipBanner extends StatelessWidget {
  const _JastipBanner();

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(20),
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push('/jastip'),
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
                  child: Icon(
                    Icons.shopping_bag_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BARU',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Jastip Makanan dan Barang',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Belanja tanpa keluar rumah — lihat katalog',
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
            // 4 kolom x 4 baris = 16 kategori, dibulatkan ke kelipatan 4
            // supaya baris terakhir grid selalu penuh — tidak bolong.
            const crossAxisCount = 4;
            const maxRows = 4;
            final itemCount = (maxRows * crossAxisCount).clamp(0, list.length);
            final items = list.take(itemCount).toList(growable: false);
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: 4,
              crossAxisSpacing: 6,
              childAspectRatio: 1.15,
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
      childAspectRatio: 0.75,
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

    // Statistik (mitra/order/harga) TIDAK ditampilkan langsung di card —
    // dulu 2 baris kecil di bawah nama bikin card penuh sesak/berantakan
    // (beda dari Gojek/inDrive: card kategori mereka cuma gambar + label).
    // Sekarang statistik dipindah ke Tooltip, muncul saat pelanggan tahan
    // lama kartunya. Tooltip triggerMode default Flutter = longPress di
    // perangkat sentuh, jadi tidak perlu GestureDetector manual.
    final statsLine = (category.mitraCount > 0 || category.orderCount > 0)
        ? '${_formatCompact(category.mitraCount)} mitra · ${_formatCompact(category.orderCount)} order'
        : null;
    final hargaLine = category.hargaMinimum > 0
        ? 'Mulai ${_formatRpHome(category.hargaMinimum)}'
        : null;
    final tooltipMessage =
        [?statsLine, ?hargaLine].join('\n');

    final card = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push('/form?kategori=${category.slug}'),
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Ikon sekarang berupa kotak solid (rounded square), seperti
            // referensi Before/After — bukan lagi lingkaran/kartu putih
            // dengan border tipis.
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: tint.withValues(alpha: 0.12),
              ),
              alignment: Alignment.center,
              // Gambar upload admin (Filament) mengisi penuh kotak (56) —
              // fallback ikon Material bawaan (size lebih kecil) diatur
              // internal di KategoriIconWidget.
              child: KategoriIconWidget(kategori: category, size: 56, color: tint),
            ),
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
    );

    if (tooltipMessage.isEmpty) return card;
    return Tooltip(message: tooltipMessage, child: card);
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
