import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import '../../router/app_router.dart';

/// Deep link (Android App Links) → route in-app.
///
/// Cold start (app dibuka LANGSUNG dari link) TIDAK butuh package ini —
/// `go_router` (`overridePlatformDefaultLocation` default `false`) sudah
/// otomatis baca initial route dari platform dan override `initialLocation`
/// bawaan ('/'). Package ini cuma perlu untuk warm start: app sudah jalan
/// di background/foreground lalu user tap link lagi (Android `onNewIntent`,
/// TIDAK otomatis ke-propagate ke go_router tanpa listener eksplisit).
///
/// Pola cuma nangani 1 bentuk path: `/jastip/produk/{id}` — dari tombol
/// share produk (`detail_produk_screen.dart`) yang share URL
/// `https://zasha.online/jastip/produk/{id}`. Path IDENTIK dengan route
/// in-app `/jastip/produk/:id` di `app_router.dart`.
///
/// Pola singleton + init sekali di main(), sama seperti `FcmService`.
class DeepLinkService {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;
  bool _inited = false;

  Future<void> init() async {
    if (_inited) return;
    _inited = true;

    _sub = _appLinks.uriLinkStream.listen(
      _handle,
      onError: (Object e) {
        if (kDebugMode) debugPrint('[DeepLinkService] stream error: $e');
      },
    );
  }

  void _handle(Uri uri) {
    if (kDebugMode) debugPrint('[DeepLinkService] link masuk: $uri');
    final segments = uri.pathSegments;
    // /jastip/produk/{id}
    if (segments.length == 3 &&
        segments[0] == 'jastip' &&
        segments[1] == 'produk') {
      final id = int.tryParse(segments[2]);
      if (id != null) {
        _navigate('/jastip/produk/$id');
      }
    }
  }

  void _navigate(String location) {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) {
      if (kDebugMode) {
        debugPrint('[DeepLinkService] navigate skip: navigator belum siap');
      }
      return;
    }
    GoRouter.of(ctx).push(location);
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
    _inited = false;
  }
}
