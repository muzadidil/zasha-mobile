import 'dart:async';
import 'dart:ui' show Color;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import '../api/api_client.dart';
import '../api/endpoints.dart';
import '../storage/auth_storage.dart';
import '../widgets/announcement_dialog.dart';
import '../../router/app_router.dart';

/// Top-level background message handler — wajib top-level + `@pragma(...)`
/// supaya survived tree-shaking di release build dan bisa di-invoke Flutter
/// engine dari isolate baru pas app ke-suspend.
///
/// Saat ini sengaja minimal: server kirim payload dengan field `notification`
/// → Android system layer sendiri yang tampilkan notif (sound + vibration
/// ngikutin channel yang sudah dibuat). Untuk data-only payload, di sini
/// harus call `Firebase.initializeApp()` + `FlutterLocalNotificationsPlugin
/// .show(...)` — di-skip dulu karena belum ada use case data-only.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kDebugMode) {
    debugPrint(
      '[FcmService] bg message: id=${message.messageId} '
      'notif=${message.notification?.title} data=${message.data}',
    );
  }
}

/// FCM + flutter_local_notifications wiring.
///
/// Tanggung jawab:
///  - bikin Android notification channel `zasha_notif` (High importance,
///    sound + vibration default) supaya notif muncul + bunyi walau layar
///    mati.
///  - request POST_NOTIFICATIONS (Android 13+) + APNs (iOS).
///  - ambil FCM token + sync ke backend (PUT /v1/pelanggan/fcm-token, pakai
///    bearer Sanctum lewat ApiClient yg ada).
///  - listen onTokenRefresh → re-sync.
///  - foreground onMessage → render via flutter_local_notifications (kalau
///    payload udah punya `notification`). System tray + sound + getar.
///  - onMessageOpenedApp → log dulu, navigasi nyusul.
///  - logout hook: DELETE /v1/pelanggan/fcm-token + invalidate FCM token
///    lokal.
///
/// Pola singleton (sama dgn `PusherService.instance`) — init sekali di
/// `main()`, re-used selama app lifetime.
class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  /// Channel id Android — referensi di server-side FCM payload kalau perlu
  /// override channel (`android.notification.channel_id`).
  static const String channelId = 'zasha_notif';
  static const String channelName = 'Notifikasi Zasha';
  static const String channelDesc =
      'Tawaran masuk, status order, dan info penting dari Zasha.';

  final FlutterLocalNotificationsPlugin _localNotif =
      FlutterLocalNotificationsPlugin();

  bool _inited = false;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedAppSub;
  StreamSubscription<String>? _tokenRefreshSub;

  /// Idempotent init. Call once di main() setelah `Firebase.initializeApp()`.
  /// Kalau fail (mis. Play Services absent), silent — fitur core app tetap
  /// jalan tanpa push notif.
  Future<void> init() async {
    if (_inited) return;
    _inited = true;

    // 1. Init flutter_local_notifications + bikin channel Android.
    try {
      await _localNotif.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_notify'),
          iOS: DarwinInitializationSettings(),
        ),
        // Tap dari tray (saat app jalan / di-resume dari foreground notif
        // yg kita render sendiri di _onForegroundMessage). Background tap
        // di-handle oleh `onMessageOpenedApp`.
        onDidReceiveNotificationResponse: (resp) {
          if (kDebugMode) {
            debugPrint(
              '[FcmService] local notif tapped: payload=${resp.payload}',
            );
          }
        },
      );

      final androidImpl = _localNotif
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDesc,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
          showBadge: true,
        ),
      );

      // POST_NOTIFICATIONS runtime permission (Android 13+). Pre-13 no-op.
      await androidImpl?.requestNotificationsPermission();
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[FcmService] localNotif init gagal: $e\n$st');
      }
    }

    // 2. Permission FCM (alert/badge/sound — iOS APNs + Android wrapper).
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[FcmService] requestPermission gagal: $e');
      }
    }

    // 3. Foreground handler: render local notif pakai channel zasha_notif
    // supaya getar + bunyi walau app aktif.
    _onMessageSub =
        FirebaseMessaging.onMessage.listen(_onForegroundMessage);

    // 4. App di-buka via tap notif (background → foreground). Log dulu;
    // navigasi spesifik nyusul saat handler payload routing siap.
    _onOpenedAppSub =
        FirebaseMessaging.onMessageOpenedApp.listen(_onMessageOpenedApp);

    // 5. Token refresh — re-sync ke backend. Sanctum bearer auto-attach
    // via Dio interceptor (kalau user masih login).
    _tokenRefreshSub =
        FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
      if (kDebugMode) {
        debugPrint('[FcmService] token refresh: ${newToken.substring(0, 16)}…');
      }
      unawaited(_pushTokenToBackend(newToken));
    });

    // 6. App di-LAUNCH dari kondisi terminated via tap notif (baru — dulu
    // belum ditangani, cuma onMessageOpenedApp yang cover background→
    // foreground). Ditunda dikit supaya root navigator/GoRouter sudah siap.
    unawaited(_handleInitialMessage());
  }

  /// Cuma tangani `announcement` di sini — route lain (`chat`, dst) TIDAK
  /// pernah punya initial-message handling sebelumnya (tap dari terminated
  /// silent no-op), sengaja tidak diperluas sekarang biar tidak mengubah
  /// behavior existing yang tidak diminta.
  Future<void> _handleInitialMessage() async {
    try {
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial == null) return;
      if (initial.data['type']?.toString() != 'announcement') return;
      await Future.delayed(const Duration(milliseconds: 1500));
      _showAnnouncementDialog(initial.data);
    } catch (e) {
      if (kDebugMode) debugPrint('[FcmService] initialMessage gagal: $e');
    }
  }

  /// Render local notif untuk pesan foreground. Kalau payload pure-data
  /// (no `notification` block), skip — server kita selalu sertakan
  /// `notification` untuk pesan user-facing.
  Future<void> _onForegroundMessage(RemoteMessage message) async {
    if (kDebugMode) {
      debugPrint(
        '[FcmService] fg message: id=${message.messageId} '
        'notif=${message.notification?.title} data=${message.data}',
      );
    }
    // Pengumuman admin (maintenance/perbaikan/info penting) → langsung
    // tampil sebagai popup, BUKAN masuk system tray seperti notif biasa
    // (order/chat) — konsisten dengan behavior saat notif di-tap dari
    // background/terminated (lihat _routeByType).
    if (message.data['type'] == 'announcement') {
      _showAnnouncementDialog(message.data);
      return;
    }

    final notif = message.notification;
    if (notif == null) return;
    try {
      await _localNotif.show(
        // Pakai hashCode dari messageId (atau title fallback) supaya tiap
        // pesan punya id unik — notif gak saling overwrite di tray.
        (message.messageId ?? notif.title ?? '${DateTime.now().millisecondsSinceEpoch}')
            .hashCode,
        notif.title,
        notif.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: channelDesc,
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
            icon: '@drawable/ic_stat_notify',
            // Tint lingkaran di belakang siluet putih — samakan brand navy
            // (default_notification_color di AndroidManifest handle notif
            // background/killed, ini untuk notif foreground/local).
            color: const Color(0xFF1F2F65),
            // ticker = teks pendek di status bar (Android lama).
            ticker: notif.title,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        // Payload data backend (string-encoded) — buat handler tap pakai
        // ke route nanti.
        payload: message.data.isEmpty ? null : message.data.toString(),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[FcmService] show localNotif gagal: $e');
      }
    }
  }

  void _onMessageOpenedApp(RemoteMessage message) {
    if (kDebugMode) {
      debugPrint(
        '[FcmService] notification opened app: '
        'data=${message.data} notif=${message.notification?.title}',
      );
    }
    _routeByType(message.data);
  }

  /// Navigasi berdasarkan `data.type` saat notif di-tap.
  ///
  /// Route untuk:
  ///   - `chat` → /orders/{orderId}/chat (Detail order + chat)
  ///   - `announcement` → tampil popup (bukan navigasi ke route)
  void _routeByType(Map<String, dynamic> data) {
    final type = data['type']?.toString();
    if (type == 'chat') {
      final orderId = data['order_id'];
      if (orderId != null) {
        final orderIdStr = orderId.toString();
        _navigate('/orders/$orderIdStr/chat');
      }
    } else if (type == 'announcement') {
      _showAnnouncementDialog(data);
    }
  }

  /// Tampilkan popup pengumuman via root navigator context. No-op kalau
  /// context belum tersedia (gagal aman, sama seperti `_navigate`).
  void _showAnnouncementDialog(Map<String, dynamic> data) {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) {
      if (kDebugMode) {
        debugPrint('[FcmService] showAnnouncementDialog skip: navigator belum siap');
      }
      return;
    }
    final judul = data['judul']?.toString() ?? 'Pengumuman';
    final deskripsi = data['deskripsi']?.toString() ?? '';
    unawaited(AnnouncementDialog.show(ctx, judul: judul, deskripsi: deskripsi));
  }

  /// Push lokasi lewat root navigator (GoRouter). No-op kalau context belum
  /// tersedia — gagal aman, tidak crash.
  void _navigate(String location) {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) {
      if (kDebugMode) {
        debugPrint('[FcmService] navigate skip: navigator belum siap');
      }
      return;
    }
    GoRouter.of(ctx).push(location);
  }

  /// Push FCM token ke backend kalau user udah login. Idempotent — boleh
  /// panggil berkali-kali (di main() saat app start, di login flow, di
  /// onTokenRefresh).
  ///
  /// Strategi early-exit:
  ///  - Sanctum token absen → user belum login, server bakal 401 → skip.
  ///  - FCM token null/empty → device gak punya Play Services / belum
  ///    register → skip.
  Future<void> syncTokenToBackend() async {
    final authToken = await AuthStorage.getToken();
    if (authToken == null || authToken.isEmpty) {
      if (kDebugMode) {
        debugPrint('[FcmService] syncTokenToBackend skip: belum login');
      }
      return;
    }
    String? fcmToken;
    try {
      fcmToken = await FirebaseMessaging.instance.getToken();
    } catch (e) {
      if (kDebugMode) debugPrint('[FcmService] getToken gagal: $e');
      return;
    }
    if (fcmToken == null || fcmToken.isEmpty) {
      if (kDebugMode) {
        debugPrint('[FcmService] FCM token null/empty — skip sync');
      }
      return;
    }
    await _pushTokenToBackend(fcmToken);
  }

  Future<void> _pushTokenToBackend(String fcmToken) async {
    try {
      final dio = ApiClient.createDio();
      await dio.put(
        ApiEndpoints.pelangganFcmToken,
        data: {'token': fcmToken},
      );
      if (kDebugMode) {
        debugPrint(
          '[FcmService] token synced: ${fcmToken.substring(0, 16)}…',
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[FcmService] sync gagal: $e');
      }
      // Silent fail — sync ulang di app start berikutnya / token refresh.
    }
  }

  /// Hapus FCM token di backend. WAJIB panggil SEBELUM `AuthStorage.clear()`
  /// supaya bearer Sanctum masih nempel di Dio interceptor — kalau dipanggil
  /// setelah clear, server return 401 dan token nyangkut di DB orang lain
  /// (worst case: notif jatuh ke device user yg udah logout).
  ///
  /// Setelah hit backend, juga panggil `FirebaseMessaging.deleteToken()`
  /// supaya next login dapat token baru (mencegah double-binding ke akun lama
  /// di skenario login bergantian di device yg sama).
  Future<void> deleteServerToken() async {
    try {
      final dio = ApiClient.createDio();
      await dio.delete(ApiEndpoints.pelangganFcmToken);
      if (kDebugMode) {
        debugPrint('[FcmService] token deleted at backend');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[FcmService] delete gagal: $e');
      }
    }
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[FcmService] deleteToken (local) gagal: $e');
      }
    }
  }

  /// Tear down. Biasanya tidak dipanggil — singleton hidup sepanjang
  /// app lifetime. Tersedia buat test / hot-restart manual.
  Future<void> dispose() async {
    await _onMessageSub?.cancel();
    _onMessageSub = null;
    await _onOpenedAppSub?.cancel();
    _onOpenedAppSub = null;
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
    _inited = false;
  }
}
