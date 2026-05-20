import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/auth/presentation/onboarding_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/pelanggan/dashboard/home_screen.dart';
import '../features/pelanggan/order/form_order_screen.dart';
import '../features/pelanggan/order/submitting_screen.dart';
import '../features/pelanggan/order/order_detail_screen.dart';
import '../shared/providers/auth_provider.dart';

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
        builder: (context, state) => const _Placeholder(title: 'Riwayat'),
      ),
      GoRoute(
        path: '/notifikasi',
        builder: (context, state) => const _Placeholder(title: 'Notifikasi'),
      ),
      GoRoute(
        path: '/akun',
        builder: (context, state) => const _AkunPlaceholder(),
      ),
      GoRoute(
        path: '/jadi-zasha',
        builder: (context, state) => const _Placeholder(title: 'Jadi Zasha'),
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

class _AkunPlaceholder extends ConsumerWidget {
  const _AkunPlaceholder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Akun')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.person, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('Akun — Segera hadir',
                style: TextStyle(fontSize: 16, color: Colors.grey)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () async {
                await ref.read(authProvider.notifier).logout();
                if (context.mounted) context.go('/login');
              },
              icon: const Icon(Icons.logout),
              label: const Text('Logout'),
            ),
          ],
        ),
      ),
    );
  }
}
