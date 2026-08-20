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
import 'widgets/jastip_category_row.dart';
import 'widgets/jastip_produk_grid.dart';
import 'widgets/jastip_warung_search_bar.dart';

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
/// Beda dari [DetailTokoScreen]: warung TIDAK punya `tarif_per_km` —
/// tapi SEJAK case-17 (21 Agustus 2026) warung PUNYA `deskripsi` dan
/// `sampul` (cover) sendiri, terpisah dari toko manapun (tidak fallback).
/// Foto profil (`foto`) tetap fallback ke foto toko owner seperti sebelumnya.
class DetailWarungScreen extends ConsumerStatefulWidget {
  final int warungId;
  const DetailWarungScreen({super.key, required this.warungId});

  @override
  ConsumerState<DetailWarungScreen> createState() =>
      _DetailWarungScreenState();
}

class _DetailWarungScreenState extends ConsumerState<DetailWarungScreen> {
  // Kategori aktif — null = semua produk warung (fitur lanjutan case-6,
  // 17 Agustus 2026). Filter kategori server-side re-fetch, lihat
  // jastipWarungDetailProvider.
  JastipKategoriItem? _kategoriAktif;
  // Merek aktif — null = semua merek (diskusi lanjutan case-6).
  JastipMerekItem? _merekAktif;
  // Search dalam warung (diskusi lanjutan case-6) — autocomplete, TIDAK
  // ada rentang harga (khusus beranda).
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  bool _hanyaPromo = false;
  bool _hanyaTersedia = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = (
      id: widget.warungId,
      kategoriId: _kategoriAktif?.id,
      merekId: _merekAktif?.id,
      query: _query,
      hanyaPromo: _hanyaPromo,
      hanyaTersedia: _hanyaTersedia,
    );
    final async = ref.watch(jastipWarungDetailProvider(key));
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
          onRetry: () => ref.invalidate(jastipWarungDetailProvider(key)),
        ),
        data: (result) => _WarungBody(
          warungId: widget.warungId,
          warung: result.warung,
          produks: result.produks,
          kategoriAktif: _kategoriAktif,
          onKategori: (k) => setState(() => _kategoriAktif = k),
          merekAktif: _merekAktif,
          onMerek: (m) => setState(() => _merekAktif = m),
          searchCtrl: _searchCtrl,
          onSearchSubmit: (q) => setState(() => _query = q),
          onSearchClear: () => setState(() => _query = ''),
          hanyaPromo: _hanyaPromo,
          hanyaTersedia: _hanyaTersedia,
          onTogglePromo: () => setState(() => _hanyaPromo = !_hanyaPromo),
          onToggleTersedia: () =>
              setState(() => _hanyaTersedia = !_hanyaTersedia),
        ),
      ),
    );
  }
}

/// Toggle "cuma promo"/"cuma tersedia" (diskusi lanjutan case-6, 17
/// Agustus 2026) — chip sederhana, berdampingan (bukan radio, bisa dua2nya
/// aktif sekaligus).
class _FilterToggleRow extends StatelessWidget {
  final bool hanyaPromo;
  final bool hanyaTersedia;
  final VoidCallback onTogglePromo;
  final VoidCallback onToggleTersedia;
  const _FilterToggleRow({
    required this.hanyaPromo,
    required this.hanyaTersedia,
    required this.onTogglePromo,
    required this.onToggleTersedia,
  });

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 0),
      child: Row(
        children: [
          _ToggleChip(
            label: 'Promo',
            icon: Icons.local_offer_rounded,
            active: hanyaPromo,
            onTap: onTogglePromo,
          ),
          const SizedBox(width: 8),
          _ToggleChip(
            label: 'Tersedia',
            icon: Icons.check_circle_rounded,
            active: hanyaTersedia,
            onTap: onToggleTersedia,
          ),
        ],
      ),
    );
  }
}

class _ToggleChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _ToggleChip({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(100),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? AppColors.gold.withValues(alpha: 0.15) : Colors.white,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: active ? AppColors.gold : AppColors.slate200,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 14,
                color: active ? AppColors.goldDark : AppColors.slate400),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: active ? AppColors.goldDark : AppColors.slate600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WarungBody extends ConsumerWidget {
  final int warungId;
  final JastipWarungRingkas warung;
  final List<JastipProduk> produks;
  final JastipKategoriItem? kategoriAktif;
  final ValueChanged<JastipKategoriItem?> onKategori;
  final JastipMerekItem? merekAktif;
  final ValueChanged<JastipMerekItem?> onMerek;
  final TextEditingController searchCtrl;
  final ValueChanged<String> onSearchSubmit;
  final VoidCallback onSearchClear;
  final bool hanyaPromo;
  final bool hanyaTersedia;
  final VoidCallback onTogglePromo;
  final VoidCallback onToggleTersedia;
  const _WarungBody({
    required this.warungId,
    required this.warung,
    required this.produks,
    required this.kategoriAktif,
    required this.onKategori,
    required this.merekAktif,
    required this.onMerek,
    required this.searchCtrl,
    required this.onSearchSubmit,
    required this.onSearchClear,
    required this.hanyaPromo,
    required this.hanyaTersedia,
    required this.onTogglePromo,
    required this.onToggleTersedia,
  });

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
  Widget build(BuildContext context, WidgetRef ref) {
    final grouped = _groupByKategori(produks);
    final mereks =
        ref.watch(jastipWarungMerekListProvider(warungId)).value ??
            const <JastipMerekItem>[];

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (warung.sampul != null) _WarungSampul(url: warung.sampul!),
        _WarungHeroHeader(warung: warung),
        if (warung.deskripsi != null) _WarungDeskripsi(teks: warung.deskripsi!),
        // Pencarian + filter DI BAWAH header warung (nama/alamat/foto) —
        // sebelumnya dipasang di luar area scroll, jadi tampil duluan
        // sebelum pelanggan tahu ini warung apa. Laporan user 18 Agustus 2026.
        JastipWarungSearchBar(
          warungId: warungId,
          controller: searchCtrl,
          onChanged: (_) {},
          onSubmit: onSearchSubmit,
          onClear: onSearchClear,
        ),
        _FilterToggleRow(
          hanyaPromo: hanyaPromo,
          hanyaTersedia: hanyaTersedia,
          onTogglePromo: onTogglePromo,
          onToggleTersedia: onToggleTersedia,
        ),
        JastipCategoryRow(
          warungId: warungId,
          active: kategoriAktif,
          onKategori: onKategori,
        ),
        if (mereks.isNotEmpty)
          _MerekRow(mereks: mereks, active: merekAktif, onMerek: onMerek),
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

/// Baris merek TERFILTER & SELECTABLE (diskusi lanjutan case-6, 17 Agustus
/// 2026) — beda dari [JastipBrandRow] beranda (murni display, tidak bisa
/// difilter): tap merek → filter produk warung ke merek itu (server-side).
class _MerekRow extends StatelessWidget {
  final List<JastipMerekItem> mereks;
  final JastipMerekItem? active;
  final ValueChanged<JastipMerekItem?> onMerek;
  const _MerekRow({required this.mereks, required this.active, required this.onMerek});

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 10, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(right: hPad),
            child: const Text(
              'Merek',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.navyDark,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.only(right: hPad),
              itemCount: mereks.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final m = mereks[i];
                final isActive = active?.id == m.id;
                return InkWell(
                  onTap: () => onMerek(isActive ? null : m),
                  borderRadius: BorderRadius.circular(100),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isActive ? AppColors.navy : Colors.white,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                        color: isActive ? AppColors.navy : AppColors.slate200,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      m.nama,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isActive ? Colors.white : AppColors.slate600,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Sampul/cover warung (case-17) — header besar gambar di atas
/// [_WarungHeroHeader], gaya cover Facebook/Instagram. Hanya dirender kalau
/// warung.sampul != null (caller sudah cek).
class _WarungSampul extends StatelessWidget {
  final String url;
  const _WarungSampul({required this.url});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 160,
      width: double.infinity,
      child: CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        placeholder: (_, _) => Container(color: AppColors.slate200),
        errorWidget: (_, _, _) => Container(color: AppColors.slate200),
      ),
    );
  }
}

/// Blok teks deskripsi warung (case-17) — di bawah header nama/alamat.
/// Hanya dirender kalau warung.deskripsi != null (caller sudah cek).
class _WarungDeskripsi extends StatelessWidget {
  final String teks;
  const _WarungDeskripsi({required this.teks});

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 0),
      child: Text(
        teks,
        style: const TextStyle(
          fontSize: 12.5,
          color: AppColors.slate600,
          height: 1.4,
        ),
      ),
    );
  }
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
