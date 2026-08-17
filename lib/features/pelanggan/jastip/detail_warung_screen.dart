import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/errors/user_friendly_error.dart';
import '../../../theme/colors.dart';
import 'domain/jastip_models.dart';
import 'state/jastip_beranda_notifier.dart';
import 'widgets/cart_app_bar_action.dart';
import 'widgets/jastip_produk_grid.dart';

/// Layar detail WARUNG (lokasi fisik) — info warung (foto owner + nama +
/// alamat) + grid produk GABUNGAN. Tap produk → /jastip/produk/:id.
///
/// GANTI [DetailTokoScreen] di beranda (case-6,
/// solution_and_problem/case-6-warung-vs-toko-tampilan-pelanggan.md di
/// repo backend zasha-app): warung fisik bisa "digabung-jualan" banyak
/// mitra sekaligus — produk yang tampil di sini SUDAH gabungan semua toko
/// yang gabung jualan (`JastipWarung::produks()` backend, bukan logic
/// client), TIDAK ada UI pemisah "produk dari mitra X vs Y" sesuai
/// keputusan desain case-6.
///
/// Beda dari [DetailTokoScreen]: warung TIDAK punya `tarif_per_km`,
/// `deskripsi`, `foto_cover` sendiri (bukan konsepnya) — header lebih
/// ringkas (navy polos, foto = fallback foto toko owner dari backend).
class DetailWarungScreen extends ConsumerWidget {
  final int warungId;
  const DetailWarungScreen({super.key, required this.warungId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(jastipWarungDetailProvider(warungId));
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
          'Detail Warung',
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
        loading: () => const _WarungSkeleton(),
        error: (e, _) => _WarungError(
          message: e is ApiException ? e.message : userFriendlyError(e),
          onRetry: () => ref.invalidate(jastipWarungDetailProvider(warungId)),
        ),
        data: (result) => _WarungBody(
          warung: result.warung,
          produks: result.produks,
        ),
      ),
    );
  }
}

class _WarungBody extends StatelessWidget {
  final JastipWarungRingkas warung;
  final List<JastipProduk> produks;
  const _WarungBody({required this.warung, required this.produks});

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
        _WarungHeroHeader(warung: warung),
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
            // Grid 2-kolom per section — pakai kartu shared JastipProdukTile
            // (sama dengan beranda) supaya konsisten satu gaya.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 18,
                  crossAxisSpacing: 12,
                  childAspectRatio: jastipGridChildAspectRatio,
                ),
                itemCount: entry.value.length,
                itemBuilder: (_, i) {
                  final p = entry.value[i];
                  return JastipProdukTile(
                    produk: p,
                    onTap: () => context.push('/jastip/produk/${p.id}'),
                  );
                },
              ),
            ),
          ],
        const SizedBox(height: 8),
      ],
    );
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

class _WarungHeroHeader extends StatelessWidget {
  final JastipWarungRingkas warung;
  const _WarungHeroHeader({required this.warung});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: AppColors.navy),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 72, height: 72,
                child: warung.foto != null
                    ? CachedNetworkImage(
                        imageUrl: warung.foto!,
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
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          warung.nama,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.2,
                          ),
                        ),
                      ),
                      if (!warung.sedangBuka) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Tutup',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (warung.alamat != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.place_outlined,
                            size: 13, color: Colors.white70),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            warung.alamat!,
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

class _WarungSkeleton extends StatelessWidget {
  const _WarungSkeleton();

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

class _WarungError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _WarungError({required this.message, required this.onRetry});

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
              'Gagal memuat warung',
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
        'Warung ini belum punya produk yang tersedia.',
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
