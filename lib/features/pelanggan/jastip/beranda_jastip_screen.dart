import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/colors.dart';
import 'domain/jastip_models.dart';
import 'state/jastip_beranda_notifier.dart';
import 'state/jastip_cart_notifier.dart';
import 'widgets/cart_app_bar_action.dart';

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
            else ...[
              // Grid 2-kolom. Aspect ratio < 1 = card lebih tinggi dari
              // lebar — foto square (1 col width) + info di bawah (nama +
              // harga + stok/terjual + toko).
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                sliver: SliverGrid(
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    // 0.65: foto square + nama + harga + stok/terjual + toko
                    // + deskripsi 2-baris ngisi tinggi card pas (gak overflow,
                    // gak kebanyakan ruang kosong). Info section di-Flexible
                    // (lihat _ProdukTile) sebagai backstop kalau masih mepet.
                    childAspectRatio: 0.65,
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
              // Load-more spinner di bawah grid (1 row penuh) — hanya saat
              // tidak sedang search (search = client-side filter, no paginate).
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

// ── Promo row (horizontal) ──────────────────────────────────────────────

/// Promo banner carousel — PageView wide-banner (foto kiri + info kanan)
/// dengan page-indicator dots di bawah. Auto-resize via viewportFraction
/// supaya banner berikut "ngintip" di tepi (gaya grocery app). Data &
/// navigasi sama persis dgn versi lama (push ke detail produk).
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
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
/// + shadow halus (gaya banner grocery). Tap → detail produk.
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
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            // Aktif: navy solid + teks putih. Non-aktif: outline navy tipis
            // + teks navy (bukan abu) — sesuai spec restyle pill.
            color: active ? AppColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active
                  ? AppColors.navy
                  : AppColors.navy.withValues(alpha: 0.3),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active ? Colors.white : AppColors.navy,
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

// ── Produk card (grid 2-kolom: foto atas, info bawah) ──────────────────
//
// Layout per spec Bagian 2:
//   - Foto square (top, full width)
//   - Nama (max 2 line)
//   - Harga: kalau ada hargaPromo → harga asli dicoret + harga promo bold
//            kalau gak ada promo → harga normal bold
//   - Stok: "Stok: X" (>0) atau badge "Habis" (=0)
//   - Terjual: "Terjual: X" (>0), hide kalau 0
//   - Alamat toko (1 line, ellipsis)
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
    // Nama toko di bawah harga (gaya grocery card). Fallback alamat kalau
    // toko null tapi alamat ada (jarang).
    final namaToko = produk.toko?.namaToko;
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
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Foto square ratio — pakai AspectRatio biar konsisten lintas
              // device width (grid col bisa 160-220px). Stack untuk overlay
              // badge "Habis" di pojok kalau stok=0, dan tombol add-to-cart
              // di pojok kanan-atas.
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
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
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
                  // Tombol add-to-cart — pojok kanan-atas foto. Disable kalau
                  // habis (warna mati + onTap null). Tap dgn produk dari
                  // toko berbeda → dialog confirm via _tryAddToCart.
                  Positioned(
                    top: 6,
                    right: 6,
                    child: _AddToCartBubble(
                      enabled: !isHabis,
                      onTap: () => _tryAddToCart(context, ref, produk),
                    ),
                  ),
                ],
              ),
              // Info section — Flexible backstop: kalau tinggi card masih
              // kurang dari konten, Column ini yang nge-shrink (teks ellipsis)
              // bukan meluber keluar (RenderFlex overflow). mainAxisSize.min
              // supaya gak maksa ngambil semua sisa tinggi.
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                    Text(
                      produk.nama,
                      // Ratio card sekarang 0.60 (lebih tinggi) → nama boleh
                      // 2 baris lagi. Ellipsis backstop kalau nama panjang.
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
                    _PriceBlock(produk: produk),
                    const SizedBox(height: 4),
                    _StokTerjualRow(produk: produk, isHabis: isHabis),
                    if (namaToko != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.storefront_outlined,
                            size: 11,
                            color: AppColors.slate400,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              namaToko,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.slate400,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    // Deskripsi singkat — isi ruang kosong bawah card. Hide
                    // kalau null/kosong. 2 baris + ellipsis, abu kecil.
                    if (produk.deskripsi != null &&
                        produk.deskripsi!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        produk.deskripsi!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.slate400,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                        ),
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

/// Harga: render strikethrough kalau ada promo, plus harga promo bold.
class _PriceBlock extends StatelessWidget {
  final JastipProduk produk;
  const _PriceBlock({required this.produk});

  @override
  Widget build(BuildContext context) {
    if (produk.hasPromo) {
      // Promo: harga final (bold merah) + harga asli dicoret SEJAJAR 1 baris
      // — hemat tinggi vertikal supaya card grid gak overflow. Harga asli
      // di-Flexible biar kalau sempit ke-ellipsis, bukan meluber.
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            _formatRp(produk.hargaFinal),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.danger,
              height: 1,
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              _formatRp(produk.harga),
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
        ],
      );
    }
    return Text(
      _formatRp(produk.harga),
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w800,
        color: AppColors.navy,
        height: 1,
      ),
    );
  }
}

/// Baris "Stok: X · Terjual: Y" — masing-masing chip kecil, hide kalau 0
/// (kecuali Habis sudah ditangani via badge di foto overlay).
class _StokTerjualRow extends StatelessWidget {
  final JastipProduk produk;
  final bool isHabis;
  const _StokTerjualRow({required this.produk, required this.isHabis});

  @override
  Widget build(BuildContext context) {
    final parts = <Widget>[];
    if (!isHabis) {
      parts.add(Text(
        'Stok: ${produk.stok}',
        style: const TextStyle(
          fontSize: 10,
          color: AppColors.slate600,
          fontWeight: FontWeight.w600,
        ),
      ));
    }
    if (produk.terjual > 0) {
      if (parts.isNotEmpty) {
        parts.add(const SizedBox(width: 6));
        parts.add(const Text(
          '·',
          style: TextStyle(fontSize: 10, color: AppColors.slate400),
        ));
        parts.add(const SizedBox(width: 6));
      }
      parts.add(Text(
        'Terjual ${produk.terjual}',
        style: const TextStyle(
          fontSize: 10,
          color: AppColors.slate600,
          fontWeight: FontWeight.w600,
        ),
      ));
    }
    if (parts.isEmpty) {
      // Reserve 1 line height tetap supaya grid card tidak shrink-shift.
      return const SizedBox(height: 14);
    }
    return Row(children: parts);
  }
}

/// Circular icon button overlay di pojok kanan-atas foto. Gold filled
/// (terlihat di atas foto warna apapun) saat enabled; abu-abu saat habis.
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
          padding: const EdgeInsets.all(6),
          child: Icon(Icons.add_shopping_cart_rounded, size: 16, color: fg),
        ),
      ),
    );
  }
}

/// Image untuk card grid — sama dgn `_SquareImage` (square placeholder)
/// tapi tanpa border radius (parent ClipRRect handle top-only radius).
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
        size: 36,
        color: AppColors.slate400,
      ),
    );
    if (url == null || url!.isEmpty) return placeholder;
    return CachedNetworkImage(
      imageUrl: url!,
      fit: BoxFit.cover,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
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
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
              // Background abu muda + rounded penuh (pill 24) — gaya search
              // grocery app modern. Tanpa border keras; cukup fill kontras
              // tipis dari bgWash.
              color: AppColors.slate100,
              borderRadius: BorderRadius.circular(24),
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
