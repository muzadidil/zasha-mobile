import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/pelanggan/akun/akun_screen.dart';
import '../features/pelanggan/akun/pages/alamat_screen.dart';
import '../features/pelanggan/akun/pages/cara_kerja_screen.dart';
import '../features/pelanggan/akun/pages/faq_screen.dart';
import '../features/pelanggan/akun/pages/info_pribadi_screen.dart';
import '../features/pelanggan/akun/pages/kontak_cs_screen.dart';
import '../features/pelanggan/akun/pages/lapor_form_screen.dart';
import '../features/pelanggan/akun/pages/rating_saya_screen.dart';
import '../features/pelanggan/akun/pages/verifikasi_wa_screen.dart';
import '../features/pelanggan/chat/chat_screen.dart';
import '../shared/widgets/changelog_screen.dart';
import '../shared/widgets/legal_page_screen.dart';
import '../features/pelanggan/dashboard/category_picker_screen.dart';
import '../features/pelanggan/dashboard/home_screen.dart';
import '../features/pelanggan/dashboard/kategori_jasa_screen.dart';
import '../features/pelanggan/jadi_zasha/jadi_zasha_screen.dart';
import '../features/pelanggan/jastip/detail_produk_screen.dart';
import '../features/pelanggan/jastip/detail_toko_screen.dart';
import '../features/pelanggan/jastip/detail_warung_screen.dart';
import '../features/pelanggan/jastip/jastip_cart_screen.dart';
import '../features/pelanggan/jastip/jastip_order_screen.dart';
import '../features/pelanggan/notifikasi/notifikasi_screen.dart';
import '../features/pelanggan/order/domain/bidding_order.dart';
import '../features/pelanggan/order/order_detail_screen.dart';
import '../features/pelanggan/order/order_flow_screen.dart';
import '../features/pelanggan/riwayat/riwayat_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    navigatorKey: rootNavigatorKey,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const HomeScreen(),
      ),
      // Tab "Jasa" — isi beranda LAMA (kategori jasa umum + antar-jemput,
      // banner, aktivitas order). Dipisah dari /home saat beranda dirombak
      // jadi katalog produk (case-5).
      GoRoute(
        path: '/jasa',
        builder: (context, state) => const KategoriJasaScreen(),
      ),
      GoRoute(
        path: '/form',
        // Iterasi 8 (refactor bottom-sheet order flow) — dialihkan
        // sementara ke OrderFlowScreen untuk testing. FormOrderScreen lama
        // TIDAK dihapus, tinggal kembalikan builder ini kalau perlu rollback.
        builder: (context, state) => OrderFlowScreen(
          initialKategoriId: state.uri.queryParameters['kategori'],
        ),
      ),
      GoRoute(
        path: '/category-picker',
        builder: (context, state) => const CategoryPickerScreen(),
      ),
      GoRoute(
        path: '/riwayat',
        builder: (context, state) => const RiwayatScreen(),
      ),
      GoRoute(
        path: '/orders/detail',
        builder: (context, state) {
          // BiddingOrder di-pass via state.extra dari riwayat. Object cukup
          // berat (nested ZashaInfo, MitraLocation, rincian) → unrealistic
          // di-encode lewat path/query. Kalau extra null (deep-link tanpa
          // context), fallback ke RiwayatScreen — user bisa pilih ulang.
          final order = state.extra;
          if (order is! BiddingOrder) return const RiwayatScreen();
          return OrderDetailScreen(order: order);
        },
      ),
      GoRoute(
        path: '/orders/matched',
        builder: (context, state) {
          // Dulu MatchedScreen (layar lama, terpisah dari OrderFlowScreen
          // yang dipakai flow post→bidding) — bikin order yang dibuka dari
          // Riwayat (status selesai, minta rating) tampil dengan gaya map/
          // polyline BEDA dari yang sudah dilihat pelanggan di flow utama
          // (icon Z, OSRM, rute bisa hilang). Sekarang pakai OrderFlowScreen
          // yang sama persis (initialOrder di-set → resume langsung ke
          // order ini via _resumeInitialOrder, skip auto-detect "order
          // aktif terbaru" yang dipakai jalur `/form`). MatchedScreen
          // sendiri (file matched_screen.dart) TIDAK dihapus — cukup
          // di-import lagi kalau suatu saat perlu rollback.
          final order = state.extra;
          if (order is! BiddingOrder) return const RiwayatScreen();
          return OrderFlowScreen(initialOrder: order);
        },
      ),
      GoRoute(
        // Chat per-order. orderId = integer PK dari BiddingOrder.id.
        // mitraNama opsional via state.extra (Map) — display di AppBar.
        path: '/orders/:id/chat',
        builder: (context, state) {
          final idStr = state.pathParameters['id'];
          final id = int.tryParse(idStr ?? '') ?? 0;
          final extra = state.extra;
          String? mitraNama;
          String? kota;
          double? jarakKm;
          if (extra is Map) {
            if (extra['mitraNama'] is String) {
              mitraNama = extra['mitraNama'] as String;
            }
            if (extra['kota'] is String) {
              kota = extra['kota'] as String;
            }
            final j = extra['jarakKm'];
            if (j is num) jarakKm = j.toDouble();
          }
          return ChatScreen(
            orderId: id,
            mitraNama: mitraNama,
            kota: kota,
            jarakKm: jarakKm,
          );
        },
      ),
      GoRoute(
        path: '/notifikasi',
        builder: (context, state) => const NotifikasiScreen(),
      ),
      // /jastip — katalog jastip SEKARANG ADALAH beranda (case-5), jadi
      // path ini di-redirect ke /home alih-alih punya layar sendiri.
      //
      // Route TIDAK dihapus karena masih dipakai sebagai tujuan fallback di
      // banyak layar jastip (`context.go('/jastip')` di detail produk,
      // detail toko, keranjang, order) — redirect bikin semua itu mendarat
      // di katalog yang benar tanpa perlu disentuh satu-satu.
      //
      // Deep link TIDAK terpengaruh: `DeepLinkService` cuma menangani
      // `/jastip/produk/{id}` (route terpisah di bawah), tidak pernah
      // `/jastip` telanjang — sudah dicek sebelum redirect ini dipasang.
      // `BerandaJastipScreen` sengaja tidak dihapus filenya (pola project:
      // layar lama disimpan untuk rollback, lihat MatchedScreen di atas).
      GoRoute(
        path: '/jastip',
        redirect: (context, state) => '/home',
      ),
      GoRoute(
        path: '/jastip/produk/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return DetailProdukScreen(produkId: id);
        },
      ),
      GoRoute(
        path: '/jastip/toko/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return DetailTokoScreen(tokoId: id);
        },
      ),
      // Warung (lokasi fisik) — case-6, GANTI /jastip/toko/:id di beranda
      // baru (JastipWarungRow). /jastip/toko/:id TETAP ADA (dipakai
      // beranda_jastip_screen.dart legacy yang sengaja tidak di-routing
      // lagi) — bukan breaking change, route baru berdampingan.
      GoRoute(
        path: '/jastip/warung/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return DetailWarungScreen(warungId: id);
        },
      ),
      GoRoute(
        path: '/jastip/keranjang',
        builder: (context, state) => const JastipCartScreen(),
      ),
      GoRoute(
        path: '/jastip/order/:uuid',
        builder: (context, state) {
          final uuid = state.pathParameters['uuid'] ?? '';
          return JastipOrderScreen(uuid: uuid);
        },
      ),
      GoRoute(
        path: '/akun',
        builder: (context, state) => const AkunScreen(),
      ),
      GoRoute(
        path: '/jadi-zasha',
        builder: (context, state) => const JadiZashaScreen(),
      ),
      // Submenu Akun
      GoRoute(
        path: '/akun/info',
        builder: (context, state) => const InfoPribadiScreen(),
      ),
      GoRoute(
        path: '/akun/alamat',
        builder: (context, state) => const AlamatScreen(),
      ),
      GoRoute(
        path: '/akun/verifikasi-wa',
        builder: (context, state) => const VerifikasiWaScreen(),
      ),
      GoRoute(
        path: '/akun/rating',
        builder: (context, state) => const RatingSayaScreen(),
      ),
      // Bantuan
      GoRoute(
        path: '/bantuan/cara-kerja',
        builder: (context, state) => const CaraKerjaScreen(),
      ),
      // Halaman legal/info — fetch GET /v1/legal/{slug} (backend, dikelola
      // admin via Filament — lihat DOKUMENTASI_ZASHA.md § 9 20 Juli 2026).
      // Sebelumnya baca markdown statis dari assets/legal/ (MarkdownViewScreen,
      // hardcode, cuma update via rebuild) — digantikan LegalPageScreen.
      GoRoute(
        path: '/legal/tos',
        builder: (context, state) => const LegalPageScreen(
          slug: 'tos-pelanggan',
          title: 'Syarat & Ketentuan',
        ),
      ),
      GoRoute(
        path: '/legal/privacy',
        builder: (context, state) => const LegalPageScreen(
          slug: 'privacy-pelanggan',
          title: 'Kebijakan Privasi',
        ),
      ),
      GoRoute(
        path: '/legal/tentang',
        builder: (context, state) => const LegalPageScreen(
          slug: 'tentang',
          title: 'Tentang Zasha',
        ),
      ),
      GoRoute(
        path: '/legal/riwayat-perubahan',
        builder: (context, state) => const ChangelogScreen(entries: kChangelogPelanggan),
      ),
      GoRoute(
        path: '/bantuan/faq',
        builder: (context, state) => const FaqScreen(),
      ),
      GoRoute(
        path: '/bantuan/cs',
        builder: (context, state) => const KontakCsScreen(),
      ),
      // Laporan
      GoRoute(
        path: '/lapor/abuse',
        builder: (context, state) =>
            const LaporFormScreen(kind: LaporKind.abuse),
      ),
      GoRoute(
        path: '/lapor/bug',
        builder: (context, state) =>
            const LaporFormScreen(kind: LaporKind.bug),
      ),
    ],
  );
});
