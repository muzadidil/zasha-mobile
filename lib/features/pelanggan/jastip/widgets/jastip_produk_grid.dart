import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';
import '../state/jastip_cart_notifier.dart';
import '../state/jastip_grid_density_provider.dart';
import 'jastip_format.dart';
import 'ongkir_sash_badge.dart';

/// Rasio sel grid untuk [JastipProdukTile] mode 2-kolom — foto square +
/// info 2 baris nama + harga + meta.
///
/// Dipakai layar yang kolomnya MEMANG tetap 2 (mis. detail toko). Beranda
/// TIDAK pakai konstanta ini lagi sejak case-5 — di sana kolom & rasio
/// ikut pilihan user, baca dari [JastipGridDensity].
const double jastipGridChildAspectRatio = 0.68;

/// Threshold "TERLARIS" (sub-tugas 5.5) — pakai `produk.terjual` yang SUDAH
/// ADA (field yang sama dipakai baris "Terjual N"), tanpa endpoint/kolom
/// backend baru. Angka absolut sederhana dulu (bukan top-N per halaman) —
/// cukup untuk MVP, bisa dinaikkan ke ranking backend kalau user minta.
const int jastipBestSellerThreshold = 50;

/// Kartu produk modern gaya grocery app:
///  - foto square, badge diskon merah di kiri-atas foto
///  - stok habis → foto grayscale + overlay label
///  - nama 2 baris (bold), harga menonjol, "Terjual N" (data nyata)
///  - tombol + gold besar menimpa sudut foto (tap target lega)
///
/// [compact] = mode grid padat (4 kolom, lihat [JastipGridDensity]): font,
/// padding, dan tombol + dikecilkan, baris "Terjual" disembunyikan — kartu
/// cuma ~separuh lebar, tanpa penyesuaian ini nama/harga terpotong.
class JastipProdukTile extends ConsumerWidget {
  final JastipProduk produk;
  final VoidCallback onTap;
  final bool compact;
  const JastipProdukTile({
    super.key,
    required this.produk,
    required this.onTap,
    this.compact = false,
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
    // Mode padat: sudut & bayangan sedikit lebih rapat supaya kartu kecil
    // tidak kelihatan "gemuk" dan grid terbaca sebagai satu kesatuan.
    final radius = compact ? 14.0 : 18.0;
    final cols = compact ? 4 : 2;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Ink(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(radius),
            // Border eksplisit selain shadow — shadow tipis (alpha 0.07)
            // gampang "hilang" di atas background senada (slate100/bg
            // terang), kartu jadi terasa "menyatu" tanpa batas jelas
            // (laporan user, case-5 sub-tugas 5.5). Mode padat sedikit
            // lebih tipis supaya tidak berlebihan di kartu kecil.
            border: Border.all(
              color: AppColors.slate200,
              width: compact ? 0.75 : 1,
            ),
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
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(radius),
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
                                child: _ProdukImage(url: produk.foto, cols: cols),
                              )
                            : _ProdukImage(url: produk.foto, cols: cols),
                      ),
                    ),
                  ),
                  // Badge diskon — kiri-atas foto, merah solid.
                  if (produk.hasPromo && !isUnavailable)
                    Positioned(
                      top: compact ? 5 : 8,
                      left: compact ? 5 : 8,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 5 : 7,
                          vertical: compact ? 2 : 3,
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
                          style: TextStyle(
                            fontSize: compact ? 8.5 : 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  // Badge Terlaris — kanan-atas foto (badge diskon sudah
                  // pakai kiri-atas, supaya tidak tabrakan kalau produk promo
                  // DAN best-seller sekaligus). Gold, bukan merah — merah
                  // sudah dipakai diskon, warna beda = makna beda.
                  if (produk.terjual >= jastipBestSellerThreshold &&
                      !isUnavailable)
                    Positioned(
                      top: compact ? 5 : 8,
                      right: compact ? 5 : 8,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 5 : 7,
                          vertical: compact ? 2 : 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.goldDark.withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          'TERLARIS',
                          style: TextStyle(
                            fontSize: compact ? 7.5 : 9,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navyDark,
                            letterSpacing: 0.1,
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
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 7 : 12,
                            vertical: compact ? 3 : 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.slate800.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            isHabis ? 'Stok Habis' : 'Tutup',
                            style: TextStyle(
                              fontSize: compact ? 8.5 : 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Tombol + gold — menimpa tepi bawah-kanan foto (setengah
                  // keluar), tap target 34px, gaya GoFood/Tokopedia. Mode
                  // padat: 26px — masih ke-tap dengan nyaman, tapi tidak
                  // menelan kartu yang lebarnya cuma ~separuh.
                  Positioned(
                    right: compact ? 5 : 8,
                    bottom: compact ? -12 : -16,
                    child: _AddToCartBubble(
                      enabled: !isUnavailable,
                      compact: compact,
                      onTap: () => _tryAddToCart(context, ref, produk),
                    ),
                  ),
                ],
              ),
              // ── Info ────────────────────────────────────────────────
              Flexible(
                child: Padding(
                  padding: compact
                      ? const EdgeInsets.fromLTRB(7, 6, 7, 7)
                      : const EdgeInsets.fromLTRB(11, 8, 11, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Nama — 2 baris, tegas. Sisakan ruang kanan untuk
                      // tombol + yang menjorok dari foto.
                      Padding(
                        padding: EdgeInsets.only(right: compact ? 20 : 30),
                        child: Text(
                          produk.nama,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 10 : 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.slate800,
                            height: 1.25,
                          ),
                        ),
                      ),
                      SizedBox(height: compact ? 3 : 6),
                      _PriceBlock(produk: produk, compact: compact),
                      // "Terjual N" disembunyikan di mode padat — tidak ada
                      // ruang vertikal tersisa, dan nama+harga lebih penting.
                      if (produk.terjual > 0 && !compact) ...[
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
  final bool compact;
  const _PriceBlock({required this.produk, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final hargaSize = compact ? 12.0 : 14.5;
    if (produk.hasPromo) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatRupiah(produk.harga),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 8.5 : 10,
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
              style: TextStyle(
                fontSize: hargaSize,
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
        style: TextStyle(
          fontSize: hargaSize,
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
  final bool compact;
  final VoidCallback onTap;
  const _AddToCartBubble({
    required this.enabled,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = compact ? 26.0 : 34.0;
    return Material(
      color: enabled ? AppColors.gold : AppColors.slate200,
      shape: const CircleBorder(),
      elevation: 0,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: const CircleBorder(),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: compact ? 1.5 : 2),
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
            size: compact ? 16 : 20,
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

  /// Jumlah kolom grid tempat kartu ini dirender — dipakai menghitung
  /// ukuran decode. Sejak case-5 kolom bisa 2 atau 4 (pilihan user), jadi
  /// TIDAK boleh hardcode lagi: 4 kolom = sel separuh lebar = decode
  /// separuh, hemat memori dua kali lipat.
  final int cols;
  const _ProdukImage({required this.url, required this.cols});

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
