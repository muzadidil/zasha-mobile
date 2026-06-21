import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/colors.dart';
import 'domain/jastip_models.dart';
import 'state/jastip_beranda_notifier.dart';
import 'state/jastip_cart_notifier.dart';
import 'widgets/cart_app_bar_action.dart';

/// Beranda jastip — katalog produk gaya grocery app.
/// Struktur (atas→bawah): AppBar + Search bar (+ tombol menu/sort) +
/// Promo banner + Explore Categories (horizontal) + Popular Dishes
/// (grid 4-kolom, paginated infinite scroll).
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
      // 1. Header — navy, back putih + judul "Jastip" + icon keranjang.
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
            SliverToBoxAdapter(
              child: _SearchBar(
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

            // Promo banner — fitur existing, dipertahankan (bukan bagian
            // struktur baru tapi gak dibuang supaya fitur promo gak hilang).
            if (state.loadingInitial && state.promo.isEmpty)
              const SliverToBoxAdapter(child: _PromoRowSkeleton())
            else if (state.promo.isNotEmpty)
              SliverToBoxAdapter(child: _PromoRow(items: state.promo)),

            // 3. Explore Categories — horizontal scroll. Kategori = enum
            //    tanpa gambar, jadi pakai icon tile (bukan foto). Tap =
            //    setKategori (fungsi filter lama).
            SliverToBoxAdapter(
              child: _ExploreCategories(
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
              const SliverToBoxAdapter(child: _ProdukListSkeleton())
            else if (state.produk.isEmpty)
              const SliverToBoxAdapter(
                child: SizedBox(height: 420, child: _EmptyProduk()),
              )
            else if (state.searchQuery.trim().isNotEmpty &&
                state.filteredProduk.isEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 420,
                  child: _SearchEmpty(query: state.searchQuery.trim()),
                ),
              )
            else ...[
              // Grid 4-kolom (sesuai brief). Card SANGAT compact (~80px):
              // foto + nama 1-baris + harga (+ %diskon). Rating/review/badge
              // vegetarian + nama toko/stok/deskripsi sengaja DIHILANGKAN —
              // gak ada di data (no-dummy) dan gak muat di lebar segini.
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                sliver: SliverGrid(
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 8,
                    // Ratio kecil = card tinggi. ~80px lebar perlu ruang buat
                    // foto square + nama + 2 baris harga promo. Info section
                    // di-Flexible (lihat _ProdukTile) sbg backstop overflow.
                    childAspectRatio: 0.56,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      final p = state.filteredProduk[i];
                      return _ProdukTile(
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
                const SliverToBoxAdapter(child: _LoadMoreSpinner()),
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

// ── Promo banner carousel ───────────────────────────────────────────────

/// Promo banner carousel — PageView wide-banner (foto kiri + info kanan)
/// dengan page-indicator dots di bawah. Data & navigasi sama dgn list
/// produk (push ke detail produk).
class _PromoRow extends StatefulWidget {
  final List<JastipProduk> items;
  const _PromoRow({required this.items});

  @override
  State<_PromoRow> createState() => _PromoRowState();
}

class _PromoRowState extends State<_PromoRow> {
  late final PageController _pageCtrl =
      PageController(viewportFraction: 0.9);
  int _page = 0;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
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
          SizedBox(
            height: 130,
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: items.length,
              padEnds: false,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => Padding(
                padding: EdgeInsets.only(
                  right: i == items.length - 1 ? 0 : 10,
                ),
                child: _PromoCard(
                  produk: items[i],
                  onTap: () => GoRouter.of(context)
                      .push('/jastip/produk/${items[i].id}'),
                ),
              ),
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

/// Banner promo lebar — foto kiri (square) + nama/harga kanan. Rounded 16
/// + shadow halus. Tap → detail produk.
class _PromoCard extends StatelessWidget {
  final JastipProduk produk;
  final VoidCallback onTap;
  const _PromoCard({required this.produk, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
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
                            _formatRp(produk.hargaFinal),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: AppColors.navy,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _formatRp(produk.harga),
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
                        _formatRp(produk.harga),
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

// ── Explore Categories (horizontal) ─────────────────────────────────────

/// Section "Explore Categories" — judul + subjudul + link "More" + baris
/// kategori horizontal scroll. Kategori dari enum `JastipKategori` (data
/// nyata yang ada); karena enum tidak punya gambar, tiap kategori dirender
/// sebagai icon tile (bukan foto). Tap = filter kategori.
class _ExploreCategories extends StatelessWidget {
  final JastipKategori active;
  final ValueChanged<JastipKategori> onKategori;
  const _ExploreCategories({required this.active, required this.onKategori});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: 'Explore ',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            TextSpan(
                              text: 'Categories',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.gold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Temukan makanan favorit by cuisine',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.slate400,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                // "More ›" — dekoratif. Semua kategori sudah tampil di row
                // bawah & tidak ada layar "all categories" terpisah, jadi
                // sengaja non-tappable (bukan link mati ke navigasi fiktif).
                const Padding(
                  padding: EdgeInsets.only(top: 2, left: 8),
                  child: Text(
                    'More ›',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 98,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 16),
              itemCount: JastipKategori.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                final k = JastipKategori.values[i];
                return _CategoryTile(
                  kategori: k,
                  active: k == active,
                  onTap: () => onKategori(k),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Tile kategori: icon bulat-rounded 72px + label. Active = navy filled.
class _CategoryTile extends StatelessWidget {
  final JastipKategori kategori;
  final bool active;
  final VoidCallback onTap;
  const _CategoryTile({
    required this.kategori,
    required this.active,
    required this.onTap,
  });

  // Icon representatif per kategori (data kategori = enum tanpa gambar).
  IconData get _icon {
    switch (kategori) {
      case JastipKategori.semua:
        return Icons.apps_rounded;
      case JastipKategori.makanan:
        return Icons.restaurant_rounded;
      case JastipKategori.minuman:
        return Icons.local_cafe_rounded;
      case JastipKategori.snack:
        return Icons.bakery_dining_rounded;
      case JastipKategori.sembako:
        return Icons.shopping_basket_rounded;
      case JastipKategori.lainnya:
        return Icons.category_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: active ? AppColors.navy : AppColors.slate50,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: active ? AppColors.navy : AppColors.slate200,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              _icon,
              size: 30,
              color: active ? Colors.white : AppColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 72,
            child: Text(
              kategori.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: active ? AppColors.navy : AppColors.slate600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Popular Dishes header ───────────────────────────────────────────────

class _PopularDishesHeader extends StatelessWidget {
  const _PopularDishesHeader();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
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

// ── Produk card (grid 4-kolom: foto + nama + harga) ─────────────────────
//
// Compact untuk 4-kolom. Konten: foto square (overlay badge Habis +
// tombol add-to-cart), nama 1-baris, harga (+ %diskon kalau promo).
class _ProdukTile extends ConsumerWidget {
  final JastipProduk produk;
  final VoidCallback onTap;
  const _ProdukTile({required this.produk, required this.onTap});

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
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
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
                      top: Radius.circular(10),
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
                  padding: const EdgeInsets.fromLTRB(7, 6, 7, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        produk.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.slate600,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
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

/// Harga card. Promo → harga lama dicoret (abu) di atas, harga baru (navy
/// bold) + %diskon (merah) di bawah. Tanpa promo → harga normal navy bold.
/// %diskon dihitung dari data (harga vs hargaFinal), bukan dummy.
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
                  _formatRp(produk.harga),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9,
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
                    fontSize: 8.5,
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
          Text(
            _formatRp(produk.hargaFinal),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              height: 1,
            ),
          ),
        ],
      );
    }
    return Text(
      _formatRp(produk.harga),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w800,
        color: AppColors.navy,
        height: 1,
      ),
    );
  }
}

/// Circular icon button overlay di pojok kanan-atas foto. Gold filled saat
/// enabled; abu-abu saat habis. Compact untuk grid 4-kolom.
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
    // Decode seukuran sel grid (~(lebar layar-56)/4 × DPR), bukan full-res.
    // Grid 4-kolom infinite-scroll = layar paling berat foto; tanpa ini tiap
    // foto produk (1000-2000px) di-decode penuh untuk sel ~80px → jank +
    // memori (penyebab utama "lemot"). Pola sama dgn home_screen
    // _PromoBannerCard. Byte-cap global di main.dart nutup sisanya.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final screenW = MediaQuery.sizeOf(context).width;
    // Grid: padding H 16×2 = 32, crossAxisSpacing 8×3 gap = 24.
    final cacheW = (((screenW - 56) / 4) * dpr).round();
    return CachedNetworkImage(
      imageUrl: url!,
      fit: BoxFit.cover,
      memCacheWidth: cacheW > 0 ? cacheW : null,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }
}

// ── Shared image widget (promo card) ────────────────────────────────────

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
    // Decode seukuran kotak tampil (side × DPR), bukan full-res.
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

// ── Skeleton + empty + loadmore ─────────────────────────────────────────

class _PromoRowSkeleton extends StatelessWidget {
  const _PromoRowSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Container(
        height: 130,
        decoration: BoxDecoration(
          color: AppColors.slate100,
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }
}

class _ProdukListSkeleton extends StatelessWidget {
  const _ProdukListSkeleton();

  @override
  Widget build(BuildContext context) {
    // Skeleton grid 4-kolom (8 placeholder kotak).
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 8,
        childAspectRatio: 0.56,
        children: List.generate(
          8,
          (_) => Container(
            decoration: BoxDecoration(
              color: AppColors.slate100,
              borderRadius: BorderRadius.circular(12),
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

// ── Search bar (client-side filter) + tombol menu/sort ──────────────────

class _SearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final JastipSortHarga sort;
  final VoidCallback onToggleSort;

  const _SearchBar({
    required this.controller,
    required this.onChanged,
    required this.onClear,
    required this.sort,
    required this.onToggleSort,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (_, value, _) {
                final hasText = value.text.isNotEmpty;
                return Container(
                  decoration: BoxDecoration(
                    // Background abu muda + border tipis + rounded 12 (spec).
                    color: AppColors.slate50,
                    borderRadius: BorderRadius.circular(12),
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
                      hintText: 'Cari restoran, makanan, cuisine...',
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
          ),
          const SizedBox(width: 10),
          // Tombol menu (☰) gold — di kanan input. Fungsi: toggle sort
          // harga (Termurah/Termahal). Tooltip kasih tahu state sekarang.
          Material(
            color: AppColors.slate50,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onToggleSort,
              borderRadius: BorderRadius.circular(12),
              child: Tooltip(
                message: 'Urutkan: ${sort.label}',
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: const Icon(
                    Icons.menu_rounded,
                    color: AppColors.gold,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ],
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
