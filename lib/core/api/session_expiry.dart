/// Jembatan "401 → logout" antara ApiClient dan app layer.
///
/// ApiClient (core) TIDAK boleh import router/provider/screen — bakal bikin
/// siklus import (repository → api_client → router → screen → repository).
/// Solusinya: interceptor cukup panggil [SessionExpiry.notify], dan handler
/// konkret (clear token + redirect ke login) di-set sekali dari app.dart
/// yang memang punya akses ke Riverpod ref + GoRouter.
class SessionExpiry {
  SessionExpiry._();

  /// Handler yang dijalankan saat sesi berakhir (backend balas 401 untuk
  /// request yang membawa bearer token). Di-set dari app.dart.
  static void Function()? onExpired;

  static bool _notifying = false;

  /// Panggil [onExpired] sekali saja walau banyak request 401 beruntun
  /// (mis. beberapa polling paralel gagal bersamaan saat token di-revoke).
  /// Latch di-reset setelah 3 detik — cukup untuk burst in-flight requests
  /// selesai, tapi tidak permanen (sesi baru bisa expired lagi nanti).
  static void notify() {
    if (_notifying) return;
    final handler = onExpired;
    if (handler == null) return;
    _notifying = true;
    try {
      handler();
    } finally {
      Future.delayed(const Duration(seconds: 3), () => _notifying = false);
    }
  }
}
