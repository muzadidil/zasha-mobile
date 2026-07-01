import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';
import '../state/jastip_cart_notifier.dart';
import 'jastip_format.dart';

/// Jumlah kolom grid produk — 2 kolom tetap (semua ukuran HP). Card lebih
/// lebar sehingga harga tidak terpotong dan gambar lebih jelas.
int jastipGridCrossAxisCount(double screenWidth) => 2;

/// Produk card (grid responsive: foto + nama + harga) — compact. Konten:
/// foto square (overlay badge Habis + tombol add-to-cart), nama 1-baris,
/// harga (+ %diskon kalau promo).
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
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.slate100),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Foto square + overlay (badge Habis kiri-atas, tombol
              // add-to-cart kanan-atas).
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(12),
                    ),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: _ProdukImage(url: produk.foto),
                    ),
                  ),
                  if (isHabis)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.danger,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Habis',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: _AddToCartBubble(
                      enabled: !isHabis,
                      onTap: () => _tryAddToCart(context, ref, produk),
                    ),
                  ),
                ],
              ),
              // Info — Flexible + mainAxisSize.min: backstop kalau tinggi
              // card kurang, teks shrink/ellipsis bukan overflow.
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        produk.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.slate600,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _PriceBlock(produk: produk),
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

/// Harga card. Promo → harga lama dicoret (abu) + %diskon (merah) di baris
/// atas, harga baru (navy bold) di baris bawah. Tanpa promo → harga normal
/// navy bold. %diskon dihitung dari data (harga vs hargaFinal), bukan dummy.
class _PriceBlock extends StatelessWidget {
  final JastipProduk produk;
  const _PriceBlock({required this.produk});

  @override
  Widget build(BuildContext context) {
    if (produk.hasPromo) {
      final pct =
          (((produk.harga - produk.hargaFinal) / produk.harga) * 100).round();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  formatRupiah(produk.harga),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: AppColors.slate400,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: AppColors.slate400,
                    height: 1,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 1,
                ),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '-$pct%',
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    // Brief minta merah #DC2626, tapi aturan "pakai
                    // AppColors, jangan warna baru" → pakai AppColors.danger.
                    color: AppColors.danger,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              formatRupiah(produk.hargaFinal),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
                height: 1,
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
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: AppColors.navy,
          height: 1,
        ),
      ),
    );
  }
}

/// Circular icon button overlay di pojok kanan-atas foto. Gold filled saat
/// enabled; abu-abu saat habis. Compact untuk grid.
class _AddToCartBubble extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;
  const _AddToCartBubble({required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bg = enabled ? AppColors.gold : AppColors.slate200;
    final fg = enabled ? AppColors.navyDark : AppColors.slate400;
    return Material(
      color: bg,
      shape: const CircleBorder(),
      elevation: enabled ? 2 : 0,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(Icons.add_shopping_cart_rounded, size: 14, color: fg),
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
