import 'package:cached_network_image/cached_network_image.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';
import 'jastip_format.dart';

/// Promo banner carousel — auto-play (carousel_slider) wide-banner (foto
/// kiri + info kanan) dengan page-indicator dots manual di bawah. Data &
/// navigasi sama dgn list produk (push ke detail produk).
class JastipPromoCarousel extends StatefulWidget {
  final List<JastipProduk> items;
  const JastipPromoCarousel({super.key, required this.items});

  @override
  State<JastipPromoCarousel> createState() => _JastipPromoCarouselState();
}

class _JastipPromoCarouselState extends State<JastipPromoCarousel> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4, height: 18,
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Promo Pilihan',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          CarouselSlider.builder(
            itemCount: items.length,
            itemBuilder: (_, i, _) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _PromoCard(
                produk: items[i],
                onTap: () =>
                    GoRouter.of(context).push('/jastip/produk/${items[i].id}'),
              ),
            ),
            options: CarouselOptions(
              height: 130,
              viewportFraction: 0.9,
              enableInfiniteScroll: items.length > 1,
              autoPlay: items.length > 1,
              autoPlayInterval: const Duration(seconds: 4),
              onPageChanged: (i, _) => setState(() => _page = i),
            ),
          ),
          if (items.length > 1) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < items.length; i++)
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
      ),
    );
  }
}

/// Banner promo lebar — foto kiri (square) + nama/harga kanan. Rounded besar
/// + shadow halus. Tap → detail produk.
class _PromoCard extends StatelessWidget {
  final JastipProduk produk;
  final VoidCallback onTap;
  const _PromoCard({required this.produk, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              _SquareImage(url: produk.foto, side: 110),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'PROMO',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.goldDark,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      produk.nama,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (produk.hasPromo)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            formatRupiah(produk.hargaFinal),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: AppColors.navy,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            formatRupiah(produk.harga),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: AppColors.slate400,
                              decoration: TextDecoration.lineThrough,
                              decorationColor: AppColors.slate400,
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        formatRupiah(produk.harga),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.navy,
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

class _SquareImage extends StatelessWidget {
  final String? url;
  final double side;
  const _SquareImage({required this.url, required this.side});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: side,
      height: side,
      decoration: BoxDecoration(
        color: AppColors.slate100,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined,
          size: side * 0.4, color: AppColors.slate400),
    );
    if (url == null || url!.isEmpty) return placeholder;
    final cacheW = (side * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: CachedNetworkImage(
        imageUrl: url!,
        width: side,
        height: side,
        fit: BoxFit.cover,
        memCacheWidth: cacheW > 0 ? cacheW : null,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}
