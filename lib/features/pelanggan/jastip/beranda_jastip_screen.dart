import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/colors.dart';
import 'domain/jastip_models.dart';
import 'state/jastip_beranda_notifier.dart';

/// Beranda jastip — GoFood-style katalog produk per toko.
/// Pola: AppBar + section promo horizontal + chip filter + sort toggle +
/// list produk vertikal (paginated, infinite scroll).
class BerandaJastipScreen extends ConsumerStatefulWidget {
  const BerandaJastipScreen({super.key});

  @override
  ConsumerState<BerandaJastipScreen> createState() =>
      _BerandaJastipScreenState();
}

class _BerandaJastipScreenState extends ConsumerState<BerandaJastipScreen> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Trigger loadMore saat user scroll dekat bawah (sisa 400px). Threshold
  /// kasih buffer biar load udah selesai sebelum user benar-benar mentok.
  void _onScroll() {
    if (!_scroll.hasClients) return;
    final remaining = _scroll.position.maxScrollExtent - _scroll.position.pixels;
    if (remaining < 400) {
      ref.read(jastipBerandaProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(jastipBerandaProvider);

    // Snack error transient.
    ref.listen<JastipBerandaState>(jastipBerandaProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.error!),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
        ref.read(jastipBerandaProvider.notifier).clearError();
      }
    });

    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: const Text(
          'Jastip',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 17,
            letterSpacing: 0.2,
          ),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.navy,
        onRefresh: () => ref.read(jastipBerandaProvider.notifier).refresh(),
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Promo row — render hanya kalau ada item / sedang loading.
            if (state.loadingInitial && state.promo.isEmpty)
              const SliverToBoxAdapter(child: _PromoRowSkeleton())
            else if (state.promo.isNotEmpty)
              SliverToBoxAdapter(child: _PromoRow(items: state.promo)),

            // Search bar — client-side filter atas produk yang udah ke-load.
            // Letakkan di atas filter sticky supaya scroll out bareng promo
            // (gak makan ruang sticky header). Pagination + filter kategori
            // jalan terpisah, search cuma narrow tampilan.
            SliverToBoxAdapter(
              child: _SearchBar(
                controller: _searchCtrl,
                onChanged: (q) => ref
                    .read(jastipBerandaProvider.notifier)
                    .updateSearch(q),
                onClear: () {
                  _searchCtrl.clear();
                  ref.read(jastipBerandaProvider.notifier).updateSearch('');
                },
              ),
            ),

            // Filter section — sticky di atas list (selalu visible).
            SliverPersistentHeader(
              pinned: true,
              delegate: _FilterHeaderDelegate(
                kategori: state.kategori,
                sort: state.sort,
                onKategori: (k) =>
                    ref.read(jastipBerandaProvider.notifier).setKategori(k),
                onToggleSort: () =>
                    ref.read(jastipBerandaProvider.notifier).toggleSort(),
              ),
            ),

            // Produk list — INLINE collection-if (BUKAN Builder wrapper).
            // Builder di dalam `slivers:` silent-fail di Flutter Web karena
            // viewport expect direct Sliver children, bukan StatelessWidget
            // pass-through. Inline if/else guarantee setiap branch produce
            // langsung sebuah Sliver.
            //
            // Pagination loader (`_LoadMoreSpinner`) hanya ditampilkan saat
            // user TIDAK lagi search — biar gak rancu (load page server tapi
            // list ke-filter client mungkin masih kosong).
            if (state.loadingInitial && state.produk.isEmpty)
              const SliverToBoxAdapter(child: _ProdukListSkeleton())
            else if (state.produk.isEmpty)
              const SliverToBoxAdapter(
                // SliverFillRemaining(hasScrollBody: false) + pinned header
                // di atasnya bikin Flutter Web crash layout silent → seluruh
                // viewport blank. SliverToBoxAdapter + SizedBox fixed-height
                // bypass perhitungan "remaining space" yg fragile di Web.
                child: SizedBox(
                  height: 480,
                  child: _EmptyProduk(),
                ),
              )
            else if (state.searchQuery.trim().isNotEmpty &&
                state.filteredProduk.isEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 480,
                  child: _SearchEmpty(query: state.searchQuery.trim()),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                sliver: SliverList.separated(
                  itemCount: state.filteredProduk.length +
                      (state.searchQuery.trim().isEmpty && state.hasMore
                          ? 1
                          : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final filtered = state.filteredProduk;
                    if (i >= filtered.length) {
                      return const _LoadMoreSpinner();
                    }
                    final p = filtered[i];
                    return _ProdukTile(
                      produk: p,
                      onTap: () => context.push('/jastip/produk/${p.id}'),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Promo row (horizontal) ──────────────────────────────────────────────

class _PromoRow extends StatelessWidget {
  final List<JastipProduk> items;
  const _PromoRow({required this.items});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 0, 14),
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
          const SizedBox(height: 10),
          SizedBox(
            // Tinggi card = padding(8) + image(124) + gap(8) + nama(~17) +
            // gap(2) + harga(~17) + padding(8) = ~184. Bump dari 170 ke
            // 188 (margin 4px safety) supaya gak overflow 16 px.
            height: 188,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _PromoCard(
                produk: items[i],
                onTap: () => GoRouter.of(context)
                    .push('/jastip/produk/${items[i].id}'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PromoCard extends StatelessWidget {
  final JastipProduk produk;
  final VoidCallback onTap;
  const _PromoCard({required this.produk, required this.onTap});

  @override
  Widget build(BuildContext context) {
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
              _SquareImage(url: produk.foto, side: 124),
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
                _formatRp(produk.harga),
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

// ── Filter header (sticky) ──────────────────────────────────────────────

class _FilterHeaderDelegate extends SliverPersistentHeaderDelegate {
  final JastipKategori kategori;
  final JastipSortHarga sort;
  final ValueChanged<JastipKategori> onKategori;
  final VoidCallback onToggleSort;

  _FilterHeaderDelegate({
    required this.kategori,
    required this.sort,
    required this.onKategori,
    required this.onToggleSort,
  });

  // WAJIB match exact dgn tinggi widget di build() supaya
  // SliverGeometry valid (layoutExtent ≤ paintExtent). Kalau widget
  // di build() lebih pendek dari extent declared, framework hitung
  // paintExtent = actual rendered height (~38px) tapi layoutExtent =
  // maxExtent (58) → assertion `layoutExtent exceeds paintExtent` →
  // CustomScrollView blank total.
  @override
  double get minExtent => _kExtent;
  @override
  double get maxExtent => _kExtent;
  static const double _kExtent = 58;

  @override
  bool shouldRebuild(covariant _FilterHeaderDelegate oldDelegate) {
    return oldDelegate.kategori != kategori || oldDelegate.sort != sort;
  }

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    // SizedBox(height: _kExtent) paksa child render PERSIS sama dgn
    // declared extent — gak boleh shorter, gak boleh taller. Container
    // di dalamnya bebas pakai padding selama parent SizedBox punya
    // explicit height.
    return SizedBox(
      height: _kExtent,
      child: Container(
        color: AppColors.bgWash,
        padding: const EdgeInsets.fromLTRB(0, 4, 16, 6),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (final k in JastipKategori.values) ...[
                      _KategoriChip(
                        label: k.label,
                        active: kategori == k,
                        onTap: () => onKategori(k),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ),
            _SortToggle(sort: sort, onTap: onToggleSort),
          ],
        ),
      ),
    );
  }
}

class _KategoriChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _KategoriChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? AppColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: active ? AppColors.navy : AppColors.slate200,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active ? Colors.white : AppColors.slate800,
            ),
          ),
        ),
      ),
    );
  }
}

class _SortToggle extends StatelessWidget {
  final JastipSortHarga sort;
  final VoidCallback onTap;
  const _SortToggle({required this.sort, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final asc = sort == JastipSortHarga.hargaAsc;
    return Material(
      color: AppColors.gold.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(100),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: AppColors.gold.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                asc ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                size: 14,
                color: AppColors.goldDark,
              ),
              const SizedBox(width: 4),
              Text(
                sort.label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.goldDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Produk tile (GoFood-style: foto kiri, info kanan) ───────────────────

class _ProdukTile extends StatelessWidget {
  final JastipProduk produk;
  final VoidCallback onTap;
  const _ProdukTile({required this.produk, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.slate200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SquareImage(url: produk.foto, side: 80),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      produk.nama,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatRp(produk.harga),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.storefront_outlined,
                          size: 12,
                          color: AppColors.slate600,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            produk.toko?.namaToko ?? 'Toko',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.slate600,
                            ),
                          ),
                        ),
                        if (!produk.isTersedia)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Habis',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: AppColors.danger,
                              ),
                            ),
                          ),
                      ],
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

// ── Shared image widget ─────────────────────────────────────────────────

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
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: CachedNetworkImage(
        imageUrl: url!,
        width: side,
        height: side,
        fit: BoxFit.cover,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}

// ── Skeleton + empty + loadmore ─────────────────────────────────────────

class _PromoRowSkeleton extends StatelessWidget {
  const _PromoRowSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 0, 14),
      child: SizedBox(
        height: 170,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(right: 16),
          itemCount: 4,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, _) => Container(
            width: 140,
            decoration: BoxDecoration(
              color: AppColors.slate100,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProdukListSkeleton extends StatelessWidget {
  const _ProdukListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      child: Column(
        children: List.generate(
          6,
          (i) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              height: 100,
              decoration: BoxDecoration(
                color: AppColors.slate100,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadMoreSpinner extends StatelessWidget {
  const _LoadMoreSpinner();
  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: SizedBox(
          width: 22, height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.4, color: AppColors.navy,
          ),
        ),
      ),
    );
  }
}

class _EmptyProduk extends StatelessWidget {
  const _EmptyProduk();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 36,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Belum ada produk',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Coba filter kategori lain atau refresh halaman.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Search bar (client-side filter) ─────────────────────────────────────

class _SearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _SearchBar({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (_, value, _) {
          final hasText = value.text.isNotEmpty;
          return Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.slate200),
            ),
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.slate800,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Cari produk...',
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: AppColors.slate400,
                  fontWeight: FontWeight.w500,
                ),
                prefixIcon: const Icon(
                  Icons.search,
                  color: AppColors.navy,
                  size: 20,
                ),
                suffixIcon: hasText
                    ? IconButton(
                        icon: const Icon(
                          Icons.close,
                          color: AppColors.slate400,
                          size: 18,
                        ),
                        onPressed: onClear,
                        tooltip: 'Hapus pencarian',
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SearchEmpty extends StatelessWidget {
  final String query;
  const _SearchEmpty({required this.query});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.search_off_rounded,
                size: 36,
                color: AppColors.gold,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Produk tidak ditemukan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Tidak ada hasil untuk "$query" di kategori ini.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Util ────────────────────────────────────────────────────────────────

String _formatRp(int v) {
  final s = v.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    final fromEnd = s.length - i;
    buf.write(s[i]);
    if (fromEnd > 1 && (fromEnd - 1) % 3 == 0) buf.write('.');
  }
  return 'Rp $buf';
}
