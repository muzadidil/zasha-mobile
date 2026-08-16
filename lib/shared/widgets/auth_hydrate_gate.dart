import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/api_exception.dart';
import '../providers/auth_provider.dart';

/// Self-healing auth hydrate — diekstrak dari `_HeroHeader` lama
/// (`home_screen.dart`) saat beranda dirombak jadi katalog (case-5).
///
/// **Kenapa dipisah jadi widget sendiri:** logic ini BUKAN dekorasi header —
/// ini SATU-SATUNYA tempat 401 → logout ke-handle di app (splash sekarang
/// langsung ke `/home` tanpa hydrate). Dulu nempel di `_HeroHeader`; begitu
/// hero itu dipecah (beranda pakai top bar ramping, hero pindah ke tab
/// "Jasa"), logic-nya harus tetap jalan di layar landing — jadi diangkat ke
/// sini supaya dua-duanya bisa pakai TANPA duplikasi kode 401.
///
/// **Perilaku (sama persis seperti sebelumnya, tidak ada perubahan alur):**
/// 1. `state.user == null` & belum pernah dicoba → `isLoading = true`
///    (pemanggil render skeleton) + trigger `hydrateFromServer()` SEKALI di
///    post-frame.
/// 2. Sukses → `state.user` ke-set → rebuild → render normal.
/// 3. 401 → `logout()` + `context.go('/login')`.
/// 4. Error lain (offline/5xx) → ditelan, `isLoading` jadi false → pemanggil
///    fallback ke tampilan default. Tidak looping (max 1x per mount).
class AuthHydrateGate extends ConsumerStatefulWidget {
  /// Dipanggil tiap rebuild. `isLoading` = hydrate masih jalan & user belum
  /// ada — pemanggil biasanya render placeholder untuk avatar/nama.
  final Widget Function(BuildContext context, bool isLoading) builder;

  const AuthHydrateGate({super.key, required this.builder});

  @override
  ConsumerState<AuthHydrateGate> createState() => _AuthHydrateGateState();
}

class _AuthHydrateGateState extends ConsumerState<AuthHydrateGate> {
  bool _hydrateAttempted = false;
  bool _hydrateInFlight = false;

  void _triggerHydrateOnce() {
    if (_hydrateInFlight || _hydrateAttempted) return;
    _hydrateInFlight = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await ref.read(authProvider.notifier).hydrateFromServer();
      } on ApiException catch (e) {
        // Token expired/invalid → logout + balik ke /login. Error lain
        // (offline / 5xx) → telan, fallback render handles UI state.
        if (e.statusCode == 401) {
          await ref.read(authProvider.notifier).logout();
          if (!mounted) return;
          context.go('/login');
          return;
        }
      } catch (_) {
        // Telan — fallback render handles UI state.
      }
      if (!mounted) return;
      setState(() {
        _hydrateAttempted = true;
        _hydrateInFlight = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;

    // Skeleton hanya kalau user belum ter-hydrate & belum pernah dicoba.
    // Kalau sudah dicoba dan tetap null → pemanggil fallback sendiri.
    final isLoading = user == null && !_hydrateAttempted;
    if (isLoading) {
      _triggerHydrateOnce();
    }

    return widget.builder(context, isLoading);
  }
}
