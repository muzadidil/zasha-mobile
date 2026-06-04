/// Konfigurasi aplikasi (compile-time constants).
///
/// **Pusher/Reverb app key adalah PUBLIC** (didesain disebar ke client). Secret
/// backend only di .env (`PUSHER_APP_SECRET` di Laravel), gak di-expose.
/// Security model: channel auth di backend (`/broadcasting/auth` + Sanctum
/// bearer), bukan secrecy key. Aman di-hardcode di sini.
///
/// Konek ke **Laravel Reverb self-hosted** di `wss://ws.zasha.online:443`,
/// bukan Pusher cloud. Reverb pakai protokol Pusher persis — nama channel &
/// event identik di backend. SDK Flutter pakai `dart_pusher_channels` karena
/// support custom host (pusher_channels_flutter tidak).
///
/// Cara override saat build/dev (mis. point ke server staging):
///   flutter run --dart-define=PUSHER_KEY=xxx \
///               --dart-define=PUSHER_HOST=ws.staging.zasha.online \
///               --dart-define=PUSHER_PORT=443 \
///               --dart-define=PUSHER_SCHEME=wss
///
/// `String.fromEnvironment` / `int.fromEnvironment` dengan defaultValue →
/// kalau --dart-define tidak di-pass, dipakai nilai default. Berlaku Web + Mobile.
class AppConfig {
  /// Reverb app key produksi (zasha.online). Public — disebar ke client.
  static const String pusherKey = String.fromEnvironment(
    'PUSHER_KEY',
    defaultValue: '5vfrcvbzdhhvqeyjuudl',
  );

  /// Host WebSocket Reverb. Tanpa scheme, tanpa port — itu dipisah.
  static const String pusherHost = String.fromEnvironment(
    'PUSHER_HOST',
    defaultValue: 'ws.zasha.online',
  );

  /// Port WebSocket. 443 = TLS port standar (sama dengan https).
  static const int pusherPort = int.fromEnvironment(
    'PUSHER_PORT',
    defaultValue: 443,
  );

  /// Scheme protokol. `wss` = WebSocket Secure (TLS). Untuk dev lokal tanpa
  /// TLS, override jadi `ws`. Browser di page HTTPS block mixed-content
  /// kalau pakai `ws`.
  static const String pusherScheme = String.fromEnvironment(
    'PUSHER_SCHEME',
    defaultValue: 'wss',
  );

  /// Base URL API backend. Sumber tunggal — dipakai di ApiEndpoints + Pusher
  /// auth delegate (POST /broadcasting/auth).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://zasha.online/api',
  );

  /// True kalau key + host di-config. Service pakai ini buat short-circuit
  /// init kalau dev intentionally pass empty key/host. Widen dari pengecekan
  /// key-only (legacy Pusher cloud) karena Reverb butuh host eksplisit.
  static bool get pusherConfigured =>
      pusherKey.isNotEmpty && pusherHost.isNotEmpty;

  /// Polling interval untuk bidding/matched screen.
  ///
  /// Saat realtime configured → 15s (cuma reconciliation untuk missed event).
  /// Saat realtime NOT configured (compile-time signal kalau --dart-define
  /// PUSHER_KEY="" atau PUSHER_HOST="" di-pass) → 5s, biar bidding 60s window
  /// dapet ~12 poll cycle bukan cuma 4 — match perilaku lama 3s polling
  /// tanpa Pusher.
  ///
  /// Reactive degradation (runtime auth fail / disconnect mid-session) di-
  /// handle separately via PusherService.realtimeAvailable di consumer.
  static Duration get pollingFallbackInterval => pusherConfigured
      ? const Duration(seconds: 15)
      : const Duration(seconds: 5);

  // ──────────────────────────────────────────────────────────────────────
  // CHAT — connection KEDUA ke Pusher Cloud (terpisah dari Reverb di atas).
  // Channel: `private-chat.order.{id}`. Auth: `/api/chat/broadcasting/auth`
  // (juga TERPISAH dari /broadcasting/auth Reverb — backend dispatch ke
  // broadcaster `pusher` config supaya signature pakai PUSHER_APP_SECRET).
  //
  // Override saat dev:
  //   flutter run --dart-define=PUSHER_CHAT_KEY=xxx \
  //               --dart-define=PUSHER_CHAT_CLUSTER=ap1
  //
  // Kalau kosong → ChatPusherService skip init, chat tetap jalan via HTTP
  // (POST send + GET history), cuma tidak real-time.
  // ──────────────────────────────────────────────────────────────────────

  /// Pusher Cloud app key untuk chat. Public — aman di client.
  static const String chatPusherKey = String.fromEnvironment(
    'PUSHER_CHAT_KEY',
    defaultValue: '7272dab4c500f8bc1cfa',
  );

  /// Pusher cluster (ap1=Singapore, us2, eu, ...). Dipakai derive host.
  static const String chatPusherCluster = String.fromEnvironment(
    'PUSHER_CHAT_CLUSTER',
    defaultValue: 'ap1',
  );

  /// Host WebSocket Pusher Cloud — derived dari cluster. Format default
  /// Pusher: `ws-{cluster}.pusher.com`.
  static String get chatPusherHost => 'ws-$chatPusherCluster.pusher.com';

  static const int chatPusherPort = 443;
  static const String chatPusherScheme = 'wss';

  /// True kalau key chat di-config. ChatPusherService cek ini sebelum init.
  static bool get chatPusherConfigured => chatPusherKey.isNotEmpty;
}
