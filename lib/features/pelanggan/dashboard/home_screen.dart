import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/providers/auth_provider.dart';
import '../../../shared/widgets/auth_hydrate_gate.dart';
import '../../../shared/widgets/back_exit_guard.dart';
import '../../../shared/widgets/bottom_nav.dart';
import '../../../theme/colors.dart';
import '../akun/profile_provider.dart';
import '../jastip/domain/jastip_models.dart';
import '../jastip/state/jastip_beranda_notifier.dart';
import '../jastip/state/jastip_grid_density_provider.dart';
import '../jastip/widgets/cart_app_bar_action.dart';
import '../jastip/widgets/jastip_brand_row.dart';
import '../jastip/widgets/jastip_category_row.dart';
import '../jastip/widgets/jastip_empty_states.dart';
import '../jastip/widgets/jastip_produk_grid.dart';
import '../jastip/widgets/jastip_skeletons.dart';
import '../jastip/widgets/jastip_warung_row.dart';
import 'widgets/beranda_search_bar.dart';
import 'widgets/home_chrome.dart';
import 'widgets/jastip_banner_carousel.dart';

/// Beranda pelanggan — **katalog produk gaya Shopee** (case-5).
///
/// Sebelum case-5 beranda isinya hero sapaan besar + grid kategori jasa;
/// katalog produk baru kelihatan kalau user tap banner ke `/jastip`.
/// Sekarang dibalik: produk (fitur paling laris) langsung di beranda,
/// kategori jasa pindah ke tab "Jasa" (lihat `kategori_jasa_screen.dart`).
///
/// Struktur (atas→bawah): top bar navy ramping (sapaan + lokasi + bell +
/// keranjang + search) → kategori PRODUK → brand (ikut kategori aktif,
/// sub-tugas 5.4) → promo → baris toko → header "Semua Produk" + toggle
/// kepadatan → grid produk infinite-scroll.
///
/// **Data/logic TIDAK berubah** dari layar jastip lama — state, repository,
/// dan pagination sama persis (`jastipBerandaProvider`), cuma susunan
/// tampilannya yang dirombak. Rating/review sengaja TIDAK ada: field-nya
/// tidak ada di model (aturan no-dummy-data).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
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
    final density = ref.watch(jastipGridDensityProvider);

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

    return BackExitGuard(
      isHome: true,
      child: Scaffold(
        backgroundColor: AppColors.bgWash,
        body: Stack(
          children: [
            RefreshIndicator(
              color: AppColors.navy,
              onRefresh: () => ref.read(jastipBerandaProvider.notifier).refresh(),
              child: CustomScrollView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // 1. Top bar navy ramping — pengganti hero header lama.
                  //    Sapaan dipertahankan (kecil), plus lokasi/bell yang
                  //    fungsinya sama seperti sebelumnya, ditambah keranjang
                  //    (wajib untuk layar katalog).
                  SliverToBoxAdapter(
                    child: _CatalogTopBar(
                      searchCtrl: _searchCtrl,
                      sort: state.sort,
                      hargaMin: state.hargaMin,
                      hargaMax: state.hargaMax,
                      onToggleSort: () =>
                          ref.read(jastipBerandaProvider.notifier).toggleSort(),
                      onSearchChanged: (q) =>
                          ref.read(jastipBerandaProvider.notifier).updateSearch(q),
                      onSearchClear: () {
                        _searchCtrl.clear();
                        ref.read(jastipBerandaProvider.notifier).updateSearch('');
                      },
                      onHargaRangeChanged: ({min, max}) => ref
                          .read(jastipBerandaProvider.notifier)
                          .setHargaRange(min: min, max: max),
                    ),
                  ),

                  // 2. Kategori PRODUK jastip (fetch dinamis dari backend,
                  //    tap = filter). BEDA dari kategori JASA yang sekarang
                  //    tinggal di tab "Jasa".
                  SliverToBoxAdapter(
                    child: JastipCategoryRow(
                      active: state.kategori,
                      parentId: state.drillParentId,
                      onKategori: (k) =>
                          ref.read(jastipBerandaProvider.notifier).setKategori(k),
                    ),
                  ),

                  // 3. Baris Brand — logo merek, ikut kategori aktif (5.4).
                  //    "Semua" aktif (kategori == null) → tersembunyi.
                  SliverToBoxAdapter(
                    child: JastipBrandRow(kategoriId: state.kategori?.id),
                  ),

                  // 4. Banner promo — sumber SAMA dengan tab Jasa (sub-tugas
                  //    5.6, GET /v1/banners, admin-managed via Filament).
                  //    Dulu JastipPromoCarousel (auto-generate dari produk
                  //    ber-`harga_promo`, tanpa kontrol admin soal
                  //    gambar/link) — diganti supaya admin bisa atur
                  //    gambar+link (toko/produk tertentu) satu tempat untuk
                  //    kedua tab.
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: JastipBannerCarousel(),
                    ),
                  ),

                  // 4b. Baris WARUNG (lokasi fisik, case-6 — GANTI JastipTokoRow
                  //     yang render identitas reseller mitra). Dipindah ke sini
                  //     (setelah Promo, sebelum header grid) per keputusan user
                  //     sub-tugas 5.4 — dulu langsung di bawah Kategori.
                  //     Kosong/gagal → tersembunyi.
                  const SliverToBoxAdapter(child: JastipWarungRow()),

                  // 5. Header grid + toggle kepadatan (2 ↔ 4 kolom).
                  SliverToBoxAdapter(
                    child: _ProdukSectionHeader(
                      density: density,
                      onToggleDensity: () =>
                          ref.read(jastipGridDensityProvider.notifier).toggle(),
                    ),
                  ),

                  // 6. Grid produk / state (skeleton, empty, search-empty).
                  //    INLINE collection-if — tiap branch produce langsung 1
                  //    Sliver (Builder wrapper silent-fail di Flutter Web).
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
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      sliver: SliverGrid(
                        gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                          // Kolom & rasio ikut pilihan user — skeleton di
                          // atas baca sumber yang SAMA, jadi tidak loncat.
                          crossAxisCount: density.cols,
                          mainAxisSpacing: 18,
                          crossAxisSpacing: 12,
                          childAspectRatio: density.aspectRatio,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (_, i) {
                            final p = state.filteredProduk[i];
                            return JastipProdukTile(
                              produk: p,
                              compact: density.compact,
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
                  ],

                  // Ruang bawah — BottomNav & FAB melayang di atas konten.
                  const SliverPadding(padding: EdgeInsets.only(bottom: 110)),
                ],
              ),
            ),
            const Align(
              alignment: Alignment.bottomCenter,
              child: BottomNav(activeIndex: 0),
            ),
            // FAB posting order jasa TETAP di beranda — ini aksi inti Zasha,
            // menyembunyikannya ke tab lain saja bikin susah ditemukan.
            Positioned(
              right: 20,
              bottom: 90,
              child: HomeFab(onTap: () => context.push('/form')),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// TOP BAR KATALOG
// ============================================================

/// Top bar navy ramping gaya Shopee — menggantikan hero header besar.
///
/// Isi: sapaan ringkas + lokasi + bell + keranjang, lalu search bar. Semua
/// fungsi lama yang ada di hero TETAP ada (tap sapaan/avatar → /akun,
/// lokasi → /akun/alamat, bell → /notifikasi); yang hilang cuma dekorasi
/// (headline besar & chip statistik) yang sekarang tinggal di tab "Jasa".
class _CatalogTopBar extends ConsumerWidget {
  final TextEditingController searchCtrl;
  final JastipSortHarga sort;
  final int? hargaMin;
  final int? hargaMax;
  final VoidCallback onToggleSort;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final void Function({int? min, int? max}) onHargaRangeChanged;

  const _CatalogTopBar({
    required this.searchCtrl,
    required this.sort,
    required this.hargaMin,
    required this.hargaMax,
    required this.onToggleSort,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.onHargaRangeChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.only(top: 48, bottom: 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                // AuthHydrateGate = self-healing profil + SATU-SATUNYA
                // penanganan 401 → logout di app. Beranda adalah layar
                // landing, jadi gate WAJIB ada di sini (dulu numpang di
                // hero header lama).
                Expanded(
                  child: AuthHydrateGate(
                    builder: (context, isLoading) =>
                        _Greeting(isLoading: isLoading),
                  ),
                ),
                const SizedBox(width: 8),
                const HomeBellButton(),
                const SizedBox(width: 4),
                // Ikon keranjang + badge jumlah item (widget existing dari
                // layar jastip lama, dipindah ke sini apa adanya).
                const CartAppBarAction(),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: const HomeLocationPill(compact: true),
              ),
            ),
          ),
          const SizedBox(height: 12),
          BerandaSearchBar(
            controller: searchCtrl,
            sort: sort,
            onToggleSort: onToggleSort,
            onChanged: onSearchChanged,
            onClear: onSearchClear,
            hargaMin: hargaMin,
            hargaMax: hargaMax,
            onHargaRangeChanged: onHargaRangeChanged,
          ),
        ],
      ),
    );
  }
}

/// Sapaan ringkas di top bar — pengganti blok avatar + "Halo, {nama} 👋"
/// versi besar. Tap → /akun (sama seperti sebelumnya).
class _Greeting extends ConsumerWidget {
  final bool isLoading;
  const _Greeting({required this.isLoading});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final profile = ref.watch(profileProvider);
    final nama = profile.namaOverride ?? user?.nama ?? 'Pelanggan';

    return GestureDetector(
      // .push (bukan .go) — buka /akun sebagai sub-screen dgn back ke
      // beranda. Tap sapaan BUKAN tab-switch (BottomNav sudah handle itu).
      onTap: () => context.push('/akun'),
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          if (isLoading)
            const HomeAvatarSkeleton()
          else
            HomeAvatar(
              nama: nama,
              url: user?.avatarUrl,
              localPath: profile.avatarPath,
              localBytes: profile.avatarBytes,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Halo,',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (isLoading)
                  Container(
                    margin: const EdgeInsets.only(top: 3),
                    width: 120,
                    height: 14,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  )
                else
                  Text(
                    nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// HEADER SECTION GRID + TOGGLE KEPADATAN
// ============================================================

/// Header "Semua Produk" + tombol ganti kepadatan grid.
///
/// Toggle 2 ↔ 4 kolom ini permintaan eksplisit user — Shopee asli tidak
/// punya (Shopee 2 kolom tetap), jadi ini penyimpangan yang disengaja,
/// bukan salah tiru.
class _ProdukSectionHeader extends StatelessWidget {
  final JastipGridDensity density;
  final VoidCallback onToggleDensity;

  const _ProdukSectionHeader({
    required this.density,
    required this.onToggleDensity,
  });

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    final keBesar = density == JastipGridDensity.padat;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 8),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Semua Produk',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.navyDark,
                letterSpacing: -0.3,
              ),
            ),
          ),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onToggleDensity,
              borderRadius: BorderRadius.circular(12),
              child: Tooltip(
                message: keBesar
                    ? 'Tampilkan kartu besar (2 kolom)'
                    : 'Tampilkan lebih padat (4 kolom)',
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  // Ikon menggambarkan HASIL kalau ditekan (bukan keadaan
                  // sekarang) — grid_view_rounded = kotak besar 2x2,
                  // apps_rounded = kotak-kotak kecil rapat.
                  child: Icon(
                    keBesar ? Icons.grid_view_rounded : Icons.apps_rounded,
                    color: AppColors.navy,
                    size: 20,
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
