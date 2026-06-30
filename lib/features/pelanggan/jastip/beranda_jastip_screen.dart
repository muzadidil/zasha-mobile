import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/colors.dart';
import 'domain/jastip_models.dart';
import 'state/jastip_beranda_notifier.dart';
import 'widgets/cart_app_bar_action.dart';
import 'widgets/jastip_category_row.dart';
import 'widgets/jastip_empty_states.dart';
import 'widgets/jastip_produk_grid.dart';
import 'widgets/jastip_promo_carousel.dart';
import 'widgets/jastip_search_bar.dart';
import 'widgets/jastip_skeletons.dart';

/// Beranda jastip — katalog produk gaya grocery app.
/// Struktur (atas→bawah): AppBar (rounded-bottom) + Search bar (+ tombol
/// menu/sort) + Promo banner (carousel auto-play) + Explore Categories
/// (horizontal filter) + Popular Dishes (grid responsive, paginated
/// infinite scroll).
///
/// Catatan data: rating, jumlah review, badge vegetarian, dan gambar
/// kategori TIDAK ada di model `JastipProduk`/`JastipKategori`, jadi
/// elemen2 itu sengaja tidak dirender (aturan no-dummy). Yang dirender
/// hanya data nyata: foto, nama, harga, hargaPromo (→ %diskon), stok.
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
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    final cols = jastipGridCrossAxisCount(MediaQuery.sizeOf(context).width);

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
      // 1. Header — navy, rounded-bottom supaya menyatu visual dgn search
      // bar di bawahnya. Back putih + judul "Jastip" + icon keranjang.
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: const Text(
          'Jastip',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 16,
            letterSpacing: 0.2,
          ),
        ),
        actions: const [
          CartAppBarAction(),
          SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.navy,
        onRefresh: () => ref.read(jastipBerandaProvider.notifier).refresh(),
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // 2. Search bar + tombol menu (☰) gold yang trigger toggle sort.
            //    Fungsi search (client-side filter) & sort lama tetap kepakai
            //    — sort gak punya slot lain di struktur baru, jadi dipindah
            //    ke tombol menu ini.
            SliverPadding(
              padding: const EdgeInsets.only(top: 12),
              sliver: SliverToBoxAdapter(
                child: JastipSearchBar(
                  controller: _searchCtrl,
                  sort: state.sort,
                  onToggleSort: () =>
                      ref.read(jastipBerandaProvider.notifier).toggleSort(),
                  onChanged: (q) => ref
                      .read(jastipBerandaProvider.notifier)
                      .updateSearch(q),
                  onClear: () {
                    _searchCtrl.clear();
                    ref.read(jastipBerandaProvider.notifier).updateSearch('');
                  },
                ),
              ),
            ),

            // Baris ikon toko jastip — horizontal scroll, di bawah search.
            // Gagal load atau kosong → tersembunyi otomatis (no error banner).
            const SliverToBoxAdapter(child: _JastipTokoRow()),

            // Promo banner — fitur existing, dipertahankan (bukan bagian
            // struktur baru tapi gak dibuang supaya fitur promo gak hilang).
            if (state.loadingInitial && state.promo.isEmpty)
              const SliverToBoxAdapter(child: JastipPromoSkeleton())
            else if (state.promo.isNotEmpty)
              SliverToBoxAdapter(
                child: JastipPromoCarousel(items: state.promo),
              ),

            // 3. Explore Categories — horizontal scroll. Kategori = enum
            //    tanpa gambar, jadi pakai icon tile (bukan foto). Tap =
            //    setKategori (fungsi filter lama).
            SliverToBoxAdapter(
              child: JastipCategoryRow(
                active: state.kategori,
                onKategori: (k) =>
                    ref.read(jastipBerandaProvider.notifier).setKategori(k),
              ),
            ),

            // 4. Popular Dishes — header section di atas grid.
            const SliverToBoxAdapter(child: _PopularDishesHeader()),

            // Grid produk / state (skeleton, empty, search-empty).
            // INLINE collection-if — tiap branch produce langsung 1 Sliver
            // (Builder wrapper silent-fail di Flutter Web).
            if (state.loadingInitial && state.produk.isEmpty)
              const SliverToBoxAdapter(child: JastipProdukGridSkeleton())
            else if (state.produk.isEmpty)
              const SliverToBoxAdapter(
                child: SizedBox(height: 420, child: JastipEmptyProduk()),
              )
            else if (state.searchQuery.trim().isNotEmpty &&
                state.filteredProduk.isEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 420,
                  child: JastipSearchEmpty(query: state.searchQuery.trim()),
                ),
              )
            else ...[
              // Grid responsive (3 kolom layar kecil, 4 standar). Card
              // compact: foto + nama 1-baris + harga (+ %diskon). Rating/
              // review/badge vegetarian + nama toko/stok/deskripsi sengaja
              // DIHILANGKAN — gak ada di data (no-dummy) dan gak muat di
              // lebar segini.
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 4),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 8,
                    // 2-kolom: card cukup lebar untuk foto square + nama +
                    // harga tanpa terpotong. Ratio 0.80 = card portrait
                    // proporsional, tidak terlalu tinggi maupun pendek.
                    childAspectRatio: 0.80,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      final p = state.filteredProduk[i];
                      return JastipProdukTile(
                        produk: p,
                        onTap: () => context.push('/jastip/produk/${p.id}'),
                      );
                    },
                    childCount: state.filteredProduk.length,
                  ),
                ),
              ),
              // Load-more spinner — hanya saat TIDAK search (search =
              // client-side filter, no paginate).
              if (state.searchQuery.trim().isEmpty && state.hasMore)
                const SliverToBoxAdapter(child: JastipLoadMoreSpinner()),
              const SliverPadding(
                padding: EdgeInsets.only(bottom: 24),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Popular Dishes header ───────────────────────────────────────────────

// ── Baris ikon toko jastip ───────────────────────────────────────────────────

class _JastipTokoRow extends ConsumerWidget {
  const _JastipTokoRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(jastipTokoListProvider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (tokos) {
        if (tokos.isEmpty) return const SizedBox.shrink();
        return SizedBox(
          height: 90,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            scrollDirection: Axis.horizontal,
            itemCount: tokos.length,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (_, i) => _TokoIconItem(toko: tokos[i]),
          ),
        );
      },
    );
  }
}

class _TokoIconItem extends StatelessWidget {
  final JastipTokoRingkas toko;
  const _TokoIconItem({required this.toko});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/jastip/toko/${toko.id}'),
      child: SizedBox(
        width: 60,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TokoAvatar(foto: toko.foto, nama: toko.namaToko),
            const SizedBox(height: 5),
            Text(
              toko.namaToko,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.navyDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TokoAvatar extends StatelessWidget {
  final String? foto;
  final String nama;
  const _TokoAvatar({required this.foto, required this.nama});

  @override
  Widget build(BuildContext context) {
    final inisial = nama.isNotEmpty ? nama[0].toUpperCase() : '?';
    final Widget placeholder = CircleAvatar(
      radius: 28,
      backgroundColor: AppColors.navy.withValues(alpha: 0.1),
      child: Text(
        inisial,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColors.navy,
        ),
      ),
    );

    if (foto == null || foto!.isEmpty) return placeholder;

    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: foto!,
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}

class _PopularDishesHeader extends StatelessWidget {
  const _PopularDishesHeader();

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 6),
      child: const Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Popular ',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  TextSpan(
                    text: 'Dishes',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.gold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // "See All ›" — dekoratif. Grid di bawah sudah seluruh produk +
          // infinite scroll, jadi non-tappable (bukan navigasi fiktif).
          Text(
            'See All ›',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}
