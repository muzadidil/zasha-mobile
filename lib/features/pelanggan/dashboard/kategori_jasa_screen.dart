import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:carousel_slider/carousel_slider.dart';
// hide Banner — Material punya widget bawaan bernama sama (debug ribbon),
// tidak dipakai di app ini; nama itu dipakai domain model banner carousel
// beranda (lihat domain/banner.dart) supaya lebih deskriptif dari
// "PromoSlide"/dll di seluruh call-site.
import 'package:flutter/material.dart' hide Banner;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../theme/colors.dart';
import '../../../shared/providers/auth_provider.dart';
import '../../../shared/widgets/auth_hydrate_gate.dart';
import '../../../shared/widgets/back_exit_guard.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../akun/profile_provider.dart';
import '../../../core/errors/api_exception.dart';
import 'categories.dart';
import 'data/banner_repository.dart';
import 'data/kategori_repository.dart';
import 'domain/banner.dart';
import 'domain/kategori.dart';
import 'data/home_stats_repository.dart';
import 'domain/home_stats.dart';
import 'widgets/home_chrome.dart';

/// Tab "Jasa" — kategori jasa umum + antar-jemput, banner, dan aktivitas
/// order terbaru.
///
/// **Ini isi beranda LAMA** (`home_screen.dart` sebelum case-5), dipindah
/// utuh ke tab sendiri saat beranda dirombak jadi katalog produk gaya
/// Shopee. Tidak ada fitur yang dibuang — cuma pindah rumah, supaya
/// kategori jasa tetap 1 tap dari mana saja dan tidak tenggelam di bawah
/// grid produk beranda yang infinite-scroll (produk tidak pernah "habis",
/// jadi apa pun yang ditaruh di bawahnya praktis tidak akan pernah
/// terjangkau user).
///
/// Kedua [_CategoryGrid] di sini SAMA-SAMA kategori JASA (sumber
/// `kategoriListProvider`), cuma dibedakan `butuhAlamatPickup`:
/// 2-titik (Ojek/Travel/Charter) vs 1-titik (Tukang Bangunan, Bersih
/// Rumah, dst). Kategori PRODUK jastip itu sistem terpisah
/// (`/v1/jastip/kategoris`) dan tinggal di beranda katalog.
class KategoriJasaScreen extends ConsumerWidget {
  const KategoriJasaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BackExitGuard(
      // Bukan tab home lagi — back fisik balik ke /home dulu, tidak exit app.
      isHome: false,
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
                  // Banner Jastip Toko di posisi PALING ATAS, overlap ke
                  // header (card solid + shadow, dirancang utk "melayang"
                  // nutup perbatasan navy/putih) — keputusan Muzadidil 4
                  // Agustus 2026, setelah percobaan taruh grid kategori di
                  // posisi ini bikin batas warna kelihatan berantakan.
                  // Grid kategori Jastip & Umum menyusul DI BAWAH banner,
                  // area putih biasa — tidak ikut overlap.
                  Transform.translate(
                    offset: const Offset(0, -40),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: _JastipBanner(),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        SizedBox(height: 24),
                        // Kategori Jastip/Ojek — tepat di bawah banner.
                        _CategoryGrid(
                          jastip: true,
                          title: 'Jastip & Antar-Jemput',
                        ),
                        SizedBox(height: 24),
                        // Kategori Umum — di bawah Jastip/Ojek.
                        _CategoryGrid(),
                        SizedBox(height: 24),
                        _FeaturedStrip(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Align(
              alignment: Alignment.bottomCenter,
              child: BottomNav(activeIndex: 1),
            ),
            Positioned(
              right: 20,
              bottom: 90,
              child: HomeFab(onTap: () => context.push('/form')),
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

/// Hero header tab Jasa — avatar + sapaan + lokasi + headline + statistik.
///
/// Logic self-healing hydrate (+ penanganan 401 → logout) yang dulu nempel
/// di sini sudah diangkat ke [AuthHydrateGate] saat case-5 (beranda dipecah
/// jadi katalog + tab jasa, dua-duanya butuh logic itu). Perilaku tidak
/// berubah: `isLoading` dari gate → render skeleton avatar+nama, gagal →
/// fallback ke "Pelanggan".
class _HeroHeader extends ConsumerWidget {
  const _HeroHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AuthHydrateGate(
      builder: (context, isLoading) => _HeroHeaderBody(isLoading: isLoading),
    );
  }
}

class _HeroHeaderBody extends ConsumerWidget {
  final bool isLoading;
  const _HeroHeaderBody({required this.isLoading});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final profile = ref.watch(profileProvider);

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
              const HomeLocationPill(),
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
              ? const HomeAvatarSkeleton()
              : HomeAvatar(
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
        const HomeBellButton(),
      ],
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
// JASTIP BANNER (carousel, entry ke katalog jastip)
// ============================================================

/// Banner carousel beranda — GET /v1/banners (BannerRepository), dikelola
/// admin via Filament (BannerResource). Tiap slide = 1 gambar UTUH
/// (ilustrasi + teks + badge sudah jadi satu file, didesain admin di luar
/// app) — Flutter cuma menampilkan gambarnya, ganti desain = ganti gambar
/// di Filament, tidak perlu rebuild app (keputusan Muzadidil 4 Agustus
/// 2026, menggantikan _JastipBanner lama yang hardcode teks/warna).
///
/// Fallback ke _JastipBannerFallback (banner statis lama, gold gradient)
/// kalau API gagal/list kosong (mis. admin belum sempat upload banner
/// apa pun) — beranda tidak pernah kosong sama sekali.
class _JastipBanner extends ConsumerStatefulWidget {
  const _JastipBanner();

  @override
  ConsumerState<_JastipBanner> createState() => _JastipBannerState();
}

class _JastipBannerState extends ConsumerState<_JastipBanner> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(bannersProvider);
    final banners = async.valueOrNull ?? const [];
    if (banners.isEmpty) return const _JastipBannerFallback();

    return Column(
      children: [
        CarouselSlider.builder(
          itemCount: banners.length,
          itemBuilder: (_, i, _) {
            final b = banners[i];
            return _BannerSlide(
              banner: b,
              onTap: b.targetRoute == null
                  ? null
                  : () => context.push(b.targetRoute!),
            );
          },
          options: CarouselOptions(
            aspectRatio: 16 / 6,
            viewportFraction: 1,
            enableInfiniteScroll: banners.length > 1,
            autoPlay: banners.length > 1,
            autoPlayInterval: const Duration(seconds: 5),
            onPageChanged: (i, _) => setState(() => _page = i),
          ),
        ),
        if (banners.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (int i = 0; i < banners.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _page
                        ? AppColors.navy
                        : AppColors.navy.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _BannerSlide extends StatelessWidget {
  final Banner banner;
  final VoidCallback? onTap;
  const _BannerSlide({required this.banner, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(20),
      color: AppColors.slate100,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: CachedNetworkImage(
          imageUrl: banner.gambarUrl,
          fit: BoxFit.cover,
          width: double.infinity,
          placeholder: (_, _) => const SizedBox.expand(),
          errorWidget: (_, _, _) => const SizedBox.expand(
            child: Icon(Icons.image_outlined, color: AppColors.slate400),
          ),
        ),
      ),
    );
  }
}

/// Fallback statis — sama persis desain _JastipBanner lama, dipakai kalau
/// admin belum upload banner apa pun di Filament / GET /v1/banners gagal.
class _JastipBannerFallback extends StatelessWidget {
  const _JastipBannerFallback();

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(20),
      color: Colors.transparent,
      child: InkWell(
        // Katalog jastip sekarang ADALAH beranda (case-5) — pakai .go
        // (tab-switch) bukan .push, supaya tidak menumpuk beranda di atas
        // beranda di navigation stack.
        onTap: () => context.go('/home'),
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

/// Grid kategori beranda — dipasang DUA KALI (keputusan Muzadidil 4 Agustus
/// 2026, selaras dengan pemisahan golongan mitra Umum/Jastip di app mitra):
///  - [jastip]=true: kategori 2-titik (Ojek/Travel/Charter/dst,
///    `kategori.butuhAlamatPickup=true`) — diletakkan di ATAS, gantikan
///    posisi section "Harga Miring" yang dihapus, di bawah banner Jastip
///    Toko.
///  - [jastip]=false (default): kategori 1-titik (Tukang Bangunan, Bersih
///    Rumah, dst) — tetap di posisi lama "Mau bantuan apa?".
/// Sumber data SAMA (`kategoriListProvider`), cuma difilter beda di sisi
/// client — tidak perlu endpoint terpisah, backend sudah kirim
/// `butuh_alamat_pickup` per kategori.
class _CategoryGrid extends ConsumerWidget {
  final bool jastip;
  final String title;
  const _CategoryGrid({this.jastip = false, this.title = 'Mau bantuan apa?'});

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
              Text(
                title,
                style: const TextStyle(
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
          data: (all) {
            final list = all
                .where((k) => k.butuhAlamatPickup == jastip)
                .toList(growable: false);
            if (list.isEmpty) {
              // Section Jastip sengaja HIDE total (bukan tampil pesan
              // kosong) kalau admin belum ada set kategori 2-titik apa pun
              // — section Umum tetap tampil pesan error seperti sebelumnya
              // (list kategori Umum kosong = data benar-benar bermasalah).
              if (jastip) return const SizedBox.shrink();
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
