import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'app.dart';
import 'core/config/polling_config.dart';
import 'core/deeplink/deep_link_service.dart';
import 'core/notif/fcm_service.dart';
import 'core/realtime/rtdb_auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Locale id_ID untuk DateFormat (dipakai nota PDF) — tanpa ini
  // DateFormat('...', 'id_ID') throw LocaleDataException. Data statis
  // embedded (bukan network), selesai dalam hitungan ms — tidak menahan
  // first frame secara berarti. Mirror zasha_mitra main.dart.
  await initializeDateFormatting('id_ID');

  // Batasi memori image cache global supaya bitmap full-res (mis. foto produk
  // jastip di beranda) gak numpuk decode penuh di memori. Default Flutter ~100MB
  // byte-cap; di-set eksplisit di sini biar jelas + satu tempat kalau mau tune.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 100 << 20; // 100 MB

  // Paint frame pertama DULU — JANGAN nahan first frame buat Firebase/FCM init
  // (Play Services warm-up bisa makan ratusan ms–detik). Splash langsung muncul;
  // Firebase + FCM di-bootstrap setelah frame pertama ke-render (post-frame).
  runApp(const ProviderScope(child: ZashaApp()));

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_bootstrapFirebaseMessaging());
    // Fetch flag polling.enabled — fire-and-forget, selesai jauh sebelum
    // user sampai ke layar yang butuh (radar/matched/chat). Fail-open
    // (default true) kalau network belum siap saat cold start.
    unawaited(PollingConfig.fetch());
    // Listener App Links warm-start (share produk → buka app yang sudah
    // jalan di background). Cold start ditangani otomatis oleh go_router.
    unawaited(DeepLinkService.instance.init());
  });
}

/// Bootstrap Firebase + FCM SETELAH first frame paint. Dipisah dari jalur
/// kritis main() supaya splash gak ke-block warm-up Play Services.
///
/// Urutan WAJIB dijaga (identik dgn sebelum reorder):
///  1. Firebase.initializeApp() — prasyarat semua API Firebase.
///  2. Register bg handler — top-level + @pragma, survive tree-shake; daftar di
///     startup sudah cukup (pesan background baru datang saat app di-suspend,
///     mustahil terjadi se-frame pertama).
///  3. FcmService.init() — channel Android + izin notif + listener
///     foreground/openedApp/tokenRefresh. Idempotent, try/catch internal.
///  4. syncTokenToBackend() — fire-and-forget; skip sendiri kalau belum login
///     (gak ganggu path 401-logout; cuma PUT token kalau bearer Sanctum ada).
Future<void> _bootstrapFirebaseMessaging() async {
  try {
    await Firebase.initializeApp();
    // Register top-level bg handler SETELAH Firebase init — Flutter engine
    // spawn isolate baru pas app suspended, handler harus survive tree-shake.
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    // Channel + permission + foreground/openedApp listeners. Idempotent;
    // gak block walau sebagian gagal (try/catch internal di service).
    await FcmService.instance.init();
    // Sync FCM token kalau user udah login (case: app restart). Fire-and-
    // forget — gak nahan apa pun.
    unawaited(FcmService.instance.syncTokenToBackend());
    // Sign-in RTDB kalau user udah login (case: app restart) — sama alasan
    // dgn FCM sync di atas. Fail-soft internal (no-op kalau belum login /
    // layer RTDB belum aktif di backend).
    unawaited(RtdbAuthService.instance.signIn());
  } catch (e) {
    debugPrint('Firebase / FCM init failed: $e');
  }
}
