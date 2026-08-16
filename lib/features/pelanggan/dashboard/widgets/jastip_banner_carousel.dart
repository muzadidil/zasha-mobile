// hide Banner — Material punya widget bawaan bernama sama (debug ribbon),
// tidak dipakai di app ini; nama itu dipakai domain model banner carousel
// beranda (lihat domain/banner.dart) supaya lebih deskriptif dari
// "PromoSlide"/dll di seluruh call-site.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart' hide Banner;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/colors.dart';
import '../data/banner_repository.dart';
import '../domain/banner.dart';

/// Banner carousel — GET /v1/banners (BannerRepository), dikelola admin via
/// Filament (BannerResource). Tiap slide = 1 gambar UTUH (ilustrasi + teks +
/// badge sudah jadi satu file, didesain admin di luar app) — Flutter cuma
/// menampilkan gambarnya, ganti desain = ganti gambar di Filament, tidak
/// perlu rebuild app (keputusan Muzadidil 4 Agustus 2026).
///
/// SATU SUMBER dipakai DUA tab (sub-tugas 5.6, case-5): tab Home (ganti
/// "Promo Pilihan" yang dulu auto-generate dari `harga_promo`) DAN tab Jasa
/// (`kategori_jasa_screen.dart`, posisi asal widget ini) — diekstrak jadi
/// widget publik di sini supaya tidak ada 2 implementasi banner yang bisa
/// drift. Klik slide → `banner.targetRoute` (toko/produk tertentu, sudah
/// didukung backend, admin isi manual di Filament).
///
/// Fallback ke [JastipBannerFallback] (banner statis, gold gradient) kalau
/// API gagal/list kosong (mis. admin belum sempat upload banner apa pun) —
/// beranda tidak pernah kosong sama sekali.
class JastipBannerCarousel extends ConsumerStatefulWidget {
  const JastipBannerCarousel({super.key});

  @override
  ConsumerState<JastipBannerCarousel> createState() =>
      _JastipBannerCarouselState();
}

class _JastipBannerCarouselState extends ConsumerState<JastipBannerCarousel> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(bannersProvider);
    final banners = async.valueOrNull ?? const [];
    if (banners.isEmpty) return const JastipBannerFallback();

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

/// Fallback statis — dipakai kalau admin belum upload banner apa pun di
/// Filament / GET /v1/banners gagal. Dipakai di KEDUA tab (Home + Jasa).
class JastipBannerFallback extends StatelessWidget {
  const JastipBannerFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(20),
      color: Colors.transparent,
      child: InkWell(
        // Katalog jastip ADALAH beranda (case-5) — pakai .go (tab-switch)
        // bukan .push, supaya tidak menumpuk beranda di atas beranda di
        // navigation stack.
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
