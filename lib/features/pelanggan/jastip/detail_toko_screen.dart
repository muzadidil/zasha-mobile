import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/errors/user_friendly_error.dart';
import '../../../theme/colors.dart';
import 'domain/jastip_models.dart';
import 'state/jastip_beranda_notifier.dart';
import 'state/jastip_cart_notifier.dart';
import 'widgets/cart_app_bar_action.dart';

/// Layar detail toko — info toko (foto + nama + alamat + tarif) +
/// grid produk toko itu. Tap produk → /jastip/produk/:id (detail produk).
///
/// Backend response punya `produks` array (item tanpa nested `toko`).
/// Untuk add-to-cart, kita reconstruct toko reference dari `tokoDetail.toko`
/// supaya `JastipCartNotifier.addItem` dapat dapet toko-nya (produk dari
/// backend tokoDetail toko=null kalau langsung dipake).
class DetailTokoScreen extends ConsumerWidget {
  final int tokoId;
  const DetailTokoScreen({super.key, required this.tokoId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(jastipTokoDetailProvider(tokoId));
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/jastip'),
        ),
        title: const Text(
          'Detail Toko',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 16,
          ),
        ),
        actions: const [
          CartAppBarAction(),
          SizedBox(width: 4),
        ],
      ),
      body: async.when(
        loading: () => const _TokoSkeleton(),
        error: (e, _) => _TokoError(
          message: e is ApiException ? e.message : userFriendlyError(e),
          onRetry: () => ref.invalidate(jastipTokoDetailProvider(tokoId)),
        ),
        data: (result) => _TokoBody(
          toko: result.toko,
          produks: result.produks,
        ),
      ),
    );
  }
}

class _TokoBody extends StatelessWidget {
  final JastipToko toko;
  final List<JastipProduk> produks;
  const _TokoBody({required this.toko, required this.produks});

  // Kelompokkan produk per kategori. 'lainnya' sebagai fallback.
  // Urutan: alfabetis dengan 'lainnya' selalu paling akhir.
  Map<String, List<JastipProduk>> _groupByKategori(List<JastipProduk> list) {
    final map = <String, List<JastipProduk>>{};
    for (final p in list) {
      final key = p.kategori.trim().isEmpty ? 'lainnya' : p.kategori;
      (map[key] ??= []).add(p);
    }
    final sorted = map.keys.toList()
      ..sort((a, b) {
        if (a == 'lainnya') return 1;
        if (b == 'lainnya') return -1;
        return a.compareTo(b);
      });
    return {for (final k in sorted) k: map[k]!};
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _groupByKategori(produks);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _TokoHeroHeader(toko: toko),
        const SizedBox(height: 12),
        if (produks.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 24, 16, 24),
            child: _EmptyProduks(),
          )
        else
          for (final entry in grouped.entries) ...[
            // Section header — label kategori kapital
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  Container(
                    width: 4, height: 16,
                    decoration: BoxDecoration(
                      color: AppColors.gold,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _capitalize(entry.key),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate800,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '(${entry.value.length})',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.slate400,
                    ),
                  ),
                ],
              ),
            ),
            // Grid 2-kolom per section, spacing lega
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.78,
                ),
                itemCount: entry.value.length,
                itemBuilder: (_, i) => _ProdukMiniCard(
                  produk: _withToko(entry.value[i], toko),
                ),
              ),
            ),
          ],
        const SizedBox(height: 8),
      ],
    );
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  /// Reconstruct produk dgn `toko` field di-set ke `parentToko`. Backend
  /// tokoDetail.produks gak include `toko` per item — re-attach supaya
  /// cart notifier (yg butuh `produk.toko` untuk constraint 1-toko-per-cart)
  /// gak crash.
  JastipProduk _withToko(JastipProduk p, JastipToko parentToko) {
    if (p.toko != null) return p;
    return JastipProduk(
      id: p.id,
      nama: p.nama,
      harga: p.harga,
      foto: p.foto,
      kategori: p.kategori,
      deskripsi: p.deskripsi,
      isTersedia: p.isTersedia,
      stok: p.stok,
      terjual: p.terjual,
      hargaPromo: p.hargaPromo,
      biayaAdmin: p.biayaAdmin,
      toko: parentToko,
    );
  }
}

class _TokoHeroHeader extends StatelessWidget {
  final JastipToko toko;
  const _TokoHeroHeader({required this.toko});

  @override
  Widget build(BuildContext context) {
    final alamat = toko.alamatToko ?? toko.alamat;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.navy,
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 72, height: 72,
                  child: toko.foto != null
                      ? CachedNetworkImage(
                          imageUrl: toko.foto!,
                          fit: BoxFit.cover,
                          memCacheWidth:
                              (72 * MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                          placeholder: (_, _) => _fallback(),
                          errorWidget: (_, _, _) => _fallback(),
                        )
                      : _fallback(),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      toko.namaToko,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                    if (alamat != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.place_outlined,
                              size: 13, color: Colors.white70),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              alamat,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (toko.deskripsi != null) ...[
            const SizedBox(height: 10),
            Text(
              toko.deskripsi!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white70,
                height: 1.5,
              ),
            ),
          ],
          if ((toko.tarifPerKm ?? 0) > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.delivery_dining_outlined,
                      size: 14, color: AppColors.gold),
                  const SizedBox(width: 6),
                  Text(
                    'Tarif Rp ${_thousands(toko.tarifPerKm!)} / km',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.gold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _fallback() => Container(
        color: Colors.white.withValues(alpha: 0.12),
        alignment: Alignment.center,
        child: const Icon(Icons.storefront_outlined,
            size: 30, color: Colors.white70),
      );
}

/// Mini card produk di section toko — compact version dari `_ProdukTile`
/// di beranda (foto + nama + harga + tap → detail). Tombol add-to-cart
/// inline supaya user bisa langsung beli dari halaman toko.
class _ProdukMiniCard extends ConsumerWidget {
  final JastipProduk produk;
  const _ProdukMiniCard({required this.produk});

  Future<void> _tryAddToCart(BuildContext context, WidgetRef ref) async {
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
        onTap: () => context.push('/jastip/produk/${produk.id}'),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.slate200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(14),
                    ),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: _miniImage(),
                    ),
                  ),
                  if (isHabis)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.danger,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Habis',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: _MiniAddBubble(
                      enabled: !isHabis,
                      onTap: () => _tryAddToCart(context, ref),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      produk.nama,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (produk.hasPromo) ...[
                      Text(
                        'Rp ${_thousands(produk.harga)}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: AppColors.slate400,
                          decoration: TextDecoration.lineThrough,
                          height: 1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Rp ${_thousands(produk.hargaFinal)}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.danger,
                          height: 1,
                        ),
                      ),
                    ] else
                      Text(
                        'Rp ${_thousands(produk.harga)}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                          height: 1,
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

  Widget _miniImage() {
    final placeholder = Container(
      color: AppColors.slate100,
      alignment: Alignment.center,
      child: const Icon(Icons.image_outlined,
          size: 32, color: AppColors.slate400),
    );
    if (produk.foto == null || produk.foto!.isEmpty) return placeholder;
    // Grid produk: cap decode ~360px (cukup untuk sel grid toko-detail di DPR
    // umum) supaya gak decode full-res. Tanpa context di sini → konstanta.
    return CachedNetworkImage(
      imageUrl: produk.foto!,
      fit: BoxFit.cover,
      memCacheWidth: 360,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }
}

class _MiniAddBubble extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;
  const _MiniAddBubble({required this.enabled, required this.onTap});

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
          padding: const EdgeInsets.all(6),
          child: Icon(Icons.add_shopping_cart_rounded, size: 16, color: fg),
        ),
      ),
    );
  }
}

class _TokoSkeleton extends StatelessWidget {
  const _TokoSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 130,
          color: AppColors.slate200,
        ),
        const SizedBox(height: 16),
        for (final h in const [16.0, 80.0, 80.0])
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Container(
              height: h,
              decoration: BoxDecoration(
                color: AppColors.slate100,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
      ],
    );
  }
}

class _TokoError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _TokoError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                color: AppColors.danger, size: 48),
            const SizedBox(height: 14),
            const Text(
              'Gagal memuat toko',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Coba lagi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyProduks extends StatelessWidget {
  const _EmptyProduks();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: const Text(
        'Toko ini belum punya produk yang tersedia.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          color: AppColors.slate600,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

String _thousands(int v) {
  final s = v.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    final fromEnd = s.length - i;
    buf.write(s[i]);
    if (fromEnd > 1 && (fromEnd - 1) % 3 == 0) buf.write('.');
  }
  return buf.toString();
}
