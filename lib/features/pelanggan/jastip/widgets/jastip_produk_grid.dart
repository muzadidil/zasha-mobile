import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';
import '../state/jastip_cart_notifier.dart';
import 'jastip_format.dart';
import 'ongkir_sash_badge.dart';

/// Jumlah kolom grid produk — 2 kolom tetap (semua ukuran HP). Card lebih
/// lebar sehingga harga tidak terpotong dan gambar lebih jelas.
int jastipGridCrossAxisCount(double screenWidth) => 2;

/// Rasio sel grid untuk [JastipProdukTile] — foto square + info 2 baris
/// nama + harga + meta. Dipakai beranda & detail toko supaya konsisten.
const double jastipGridChildAspectRatio = 0.68;

/// Kartu produk modern gaya grocery app:
///  - foto square, badge diskon merah di kiri-atas foto
///  - stok habis → foto grayscale + overlay label
///  - nama 2 baris (bold), harga menonjol, "Terjual N" (data nyata)
///  - tombol + gold besar menimpa sudut foto (tap target lega)
class JastipProdukTile extends ConsumerWidget {
  final JastipProduk produk;
  final VoidCallback onTap;
  const JastipProdukTile({
    super.key,
    required this.produk,
    required this.onTap,
  });

  /// Coba tambah produk ke cart. Kalau cross-toko, tampilkan dialog confirm
  /// dan panggil `replaceWith` kalau user setuju. SnackBar success di akhir
  /// supaya user dapet feedback (cart icon di AppBar juga update via watch).
  Future<void> _tryAddToCart(
    BuildContext context,
    WidgetRef ref,
    JastipProduk produk,
  ) async {
    final cart = ref.read(jastipCartProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    try {
      cart.addItem(produk);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('"${produk.nama}" ditambahkan ke keranjang'),
          duration: const Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on CrossTokoError catch (e) {
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ganti toko?'),
          content: Text(
            'Keranjang kamu berisi produk dari "${e.tokoAktif.namaToko}". '
            'Tambah produk dari "${e.tokoBaru.namaToko}" akan mengganti '
            'isi keranjang.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('Ganti'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      cart.replaceWith(produk);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Keranjang diganti ke ${e.tokoBaru.namaToko}'),
          duration: const Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal: $e'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isHabis = produk.stok <= 0;
    // Toko/warung asal produk sedang tutup — backend sudah resolve status
    // EFEKTIF (warung kalau ada, fallback toko). Default true (buka) kalau
    // field belum ke-load, biar tidak salah nge-grey produk saat loading.
    final isTutup = produk.toko?.sedangBuka == false;
    final isUnavailable = isHabis || isTutup;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.07),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Foto + overlay ──────────────────────────────────────
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(18),
                    ),
                    child: OngkirSashBadge(
                      label: produk.ongkirBadgeLabel,
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: isUnavailable
                            // Habis/tutup → foto grayscale, lebih jelas dari badge kecil.
                            ? ColorFiltered(
                                colorFilter: const ColorFilter.matrix(<double>[
                                  0.2126, 0.7152, 0.0722, 0, 0,
                                  0.2126, 0.7152, 0.0722, 0, 0,
                                  0.2126, 0.7152, 0.0722, 0, 0,
                                  0, 0, 0, 1, 0,
                                ]),
                                child: _ProdukImage(url: produk.foto),
                              )
                            : _ProdukImage(url: produk.foto),
                      ),
                    ),
                  ),
                  // Badge diskon — kiri-atas foto, merah solid.
                  if (produk.hasPromo && !isUnavailable)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.danger,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.danger.withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          '-${(((produk.harga - produk.hargaFinal) / produk.harga) * 100).round()}%',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  // Overlay "Stok Habis" / "Tutup" — pita tengah foto. Habis
                  // menang kalau dua-duanya (lebih spesifik ke produk itu).
                  if (isUnavailable)
                    Positioned.fill(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.slate800.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            isHabis ? 'Stok Habis' : 'Tutup',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Tombol + gold — menimpa tepi bawah-kanan foto (setengah
                  // keluar), tap target 34px, gaya GoFood/Tokopedia.
                  Positioned(
                    right: 8,
                    bottom: -16,
                    child: _AddToCartBubble(
                      enabled: !isUnavailable,
                      onTap: () => _tryAddToCart(context, ref, produk),
                    ),
                  ),
                ],
              ),
              // ── Info ────────────────────────────────────────────────
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(11, 8, 11, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Nama — 2 baris, tegas. Sisakan ruang kanan untuk
                      // tombol + yang menjorok dari foto.
                      Padding(
                        padding: const EdgeInsets.only(right: 30),
                        child: Text(
                          produk.nama,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.slate800,
                            height: 1.25,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      _PriceBlock(produk: produk),
                      if (produk.terjual > 0) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.local_fire_department_rounded,
                              size: 11,
                              color: AppColors.warning,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              'Terjual ${produk.terjual}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.slate400,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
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

/// Harga card. Promo → harga lama dicoret kecil di atas, harga final navy
/// besar di bawah. Tanpa promo → harga normal navy besar.
class _PriceBlock extends StatelessWidget {
  final JastipProduk produk;
  const _PriceBlock({required this.produk});

  @override
  Widget build(BuildContext context) {
    if (produk.hasPromo) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatRupiah(produk.harga),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: AppColors.slate400,
              decoration: TextDecoration.lineThrough,
              decorationColor: AppColors.slate400,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 1),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              formatRupiah(produk.hargaFinal),
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
                letterSpacing: -0.2,
                height: 1.1,
              ),
            ),
          ),
        ],
      );
    }
    return FittedBox(
      alignment: Alignment.centerLeft,
      fit: BoxFit.scaleDown,
      child: Text(
        formatRupiah(produk.harga),
        style: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w800,
          color: AppColors.navy,
          letterSpacing: -0.2,
          height: 1.1,
        ),
      ),
    );
  }
}

/// Tombol + bulat gold yang menjorok dari sudut foto. Gold solid + shadow
/// saat enabled; abu saat stok habis.
class _AddToCartBubble extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;
  const _AddToCartBubble({required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled ? AppColors.gold : AppColors.slate200,
      shape: const CircleBorder(),
      elevation: 0,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: AppColors.goldDark.withValues(alpha: 0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Icon(
            Icons.add_rounded,
            size: 20,
            color: enabled ? AppColors.navyDark : AppColors.slate400,
          ),
        ),
      ),
    );
  }
}

/// Image untuk card grid — square placeholder, tanpa border radius (parent
/// ClipRRect handle top-only radius).
class _ProdukImage extends StatelessWidget {
  final String? url;
  const _ProdukImage({required this.url});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: AppColors.slate100,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_outlined,
        size: 28,
        color: AppColors.slate400,
      ),
    );
    if (url == null || url!.isEmpty) return placeholder;
    // Decode seukuran sel grid (~(lebar layar-pad)/cols × DPR), bukan
    // full-res. Grid infinite-scroll = layar paling berat foto; tanpa ini
    // tiap foto produk (1000-2000px) di-decode penuh untuk sel kecil → jank
    // + memori (penyebab utama "lemot"). Byte-cap global di main.dart nutup
    // sisanya.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final cols = jastipGridCrossAxisCount(screenW);
    final hPad = screenW * 0.04;
    final cacheW = (((screenW - hPad * 2 - (cols - 1) * 8) / cols) * dpr)
        .round();
    return CachedNetworkImage(
      imageUrl: url!,
      fit: BoxFit.cover,
      memCacheWidth: cacheW > 0 ? cacheW : null,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }
}
