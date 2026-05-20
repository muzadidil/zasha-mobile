import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/auth/presentation/onboarding_screen.dart';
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
import '../features/pelanggan/dashboard/home_screen.dart';
import '../features/pelanggan/jadi_zasha/jadi_zasha_screen.dart';
import '../features/pelanggan/notifikasi/notifikasi_screen.dart';
import '../features/pelanggan/order/form_order_screen.dart';
import '../features/pelanggan/order/order_detail_screen.dart';
import '../features/pelanggan/order/submitting_screen.dart';
import '../features/pelanggan/riwayat/riwayat_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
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
      GoRoute(
        path: '/form',
        builder: (context, state) => FormOrderScreen(
          initialKategoriId: state.uri.queryParameters['kategori'],
        ),
      ),
      GoRoute(
        path: '/submitting',
        builder: (context, state) => const SubmittingScreen(),
      ),
      GoRoute(
        path: '/order-detail',
        builder: (context, state) => const OrderDetailScreen(),
      ),
      GoRoute(
        path: '/category-picker',
        builder: (context, state) =>
            const _Placeholder(title: 'Pilih Kategori'),
      ),
      GoRoute(
        path: '/riwayat',
        builder: (context, state) => const RiwayatScreen(),
      ),
      GoRoute(
        path: '/notifikasi',
        builder: (context, state) => const NotifikasiScreen(),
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

class _Placeholder extends StatelessWidget {
  final String title;

  const _Placeholder({required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.construction, size: 64, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              '$title — Segera hadir',
              style: const TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
