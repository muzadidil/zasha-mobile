import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// Guard tombol back fisik (Android) untuk layar tab-level di flat
/// go_router setup (tanpa StatefulShellRoute).
///
/// **Kenapa ada:** BottomNav pakai `context.go()` yg meng-collapse stack ke
/// 1 element tiap tab-switch. Akibatnya back fisik default → exit app
/// langsung di SEMUA tab — UX buruk + sering ke-pencet gak sengaja.
///
/// **Perilaku:**
/// - `isHome=true` → double-back-to-exit. Tekan back pertama: SnackBar
///   hint + simpan timestamp. Tekan back kedua dalam 2 detik → exit via
///   `SystemNavigator.pop()`. Default Android pattern (Telegram/WA).
/// - `isHome=false` → `context.go('/home')` (kembali ke tab home, tidak
///   exit). User selalu landing ke home dulu sebelum bisa exit.
///
/// **Implementasi:** `PopScope(canPop: false)` — semua pop event di-
/// intercept ke `onPopInvokedWithResult`. Tracking pakai `DateTime`
/// (immutable, gak butuh Timer.cancel + leak-proof saat widget unmount).
class BackExitGuard extends StatefulWidget {
  final bool isHome;
  final Widget child;

  const BackExitGuard({
    super.key,
    required this.isHome,
    required this.child,
  });

  @override
  State<BackExitGuard> createState() => _BackExitGuardState();
}

class _BackExitGuardState extends State<BackExitGuard> {
  /// Timestamp tekan back terakhir di home. Null = belum pernah / sudah
  /// reset. Pakai DateTime (bukan Timer) supaya:
  ///   - Idempotent: gak ada resource yg harus di-cancel di dispose
  ///   - Window check murni komparasi waktu, no async race
  DateTime? _lastBackAt;

  /// Window double-tap. 2 detik = sweet spot — cukup buat user
  /// register hint SnackBar tapi gak terlalu lama bikin accidental exit
  /// di sesi terpisah.
  static const _exitWindow = Duration(seconds: 2);

  void _handlePop() {
    if (!widget.isHome) {
      // Tab non-home → switch ke home tab. `context.go` = replace stack
      // ke 1 element (sama pattern BottomNav tap), konsisten dgn cara
      // user pindah tab biasanya.
      context.go('/home');
      return;
    }
    // Home tab → double-back-to-exit.
    final now = DateTime.now();
    final last = _lastBackAt;
    if (last != null && now.difference(last) <= _exitWindow) {
      // Tekan kedua dalam window → exit.
      SystemNavigator.pop();
      return;
    }
    // Tekan pertama (atau reset karena window habis) → catat + hint.
    _lastBackAt = now;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Tekan sekali lagi untuk keluar'),
        duration: _exitWindow,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // canPop=false → SEMUA pop di-intercept (Android back fisik,
      // browser back kalau web, gesture iOS). Logic di onPop handler.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handlePop();
      },
      child: widget.child,
    );
  }
}
