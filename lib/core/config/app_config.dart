/// Konfigurasi aplikasi (compile-time constants).
///
/// **Pusher app key adalah PUBLIC** (didesain disebar ke client). Secret
/// backend only di .env (`PUSHER_APP_SECRET` di Laravel), gak di-expose.
/// Security model: channel auth di backend (`/broadcasting/auth` + Sanctum
/// bearer), bukan secrecy key. Aman di-hardcode di sini.
///
/// Konek ke **Pusher Cloud** (key 7272dab4c500f8bc1cfa, cluster ap1).
/// Koneksi ini dipakai untuk SEMUA event realtime non-chat (OrderStatusChanged,
/// TawaranMasuk, OrderBaru, MitraLocationUpdated, dll). Chat menggunakan
/// koneksi terpisah tapi kredensial SAMA (chatPusher* di bawah).
///
/// Cara override saat build/dev:
///   flutter run --dart-define=PUSHER_KEY=xxx \
///               --dart-define=PUSHER_HOST=ws-ap1.pusher.com \
///               --dart-define=PUSHER_PORT=443 \
///               --dart-define=PUSHER_SCHEME=wss
///
/// `String.fromEnvironment` / `int.fromEnvironment` dengan defaultValue →
/// kalau --dart-define tidak di-pass, dipakai nilai default. Berlaku Web + Mobile.
class AppConfig {
  /// Pusher Cloud app key (sama dengan chat). Public — disebar ke client.
  static const String pusherKey = String.fromEnvironment(
    'PUSHER_KEY',
    defaultValue: '7272dab4c500f8bc1cfa',
  );

  /// Host WebSocket Pusher Cloud — format `ws-{cluster}.pusher.com`.
  /// Kosongkan / override via --dart-define kalau perlu custom host.
  static const String pusherHost = String.fromEnvironment(
    'PUSHER_HOST',
    defaultValue: 'ws-ap1.pusher.com',
  );

  /// Port WebSocket. 443 = TLS port standar (sama dengan https).
  static const int pusherPort = int.fromEnvironment(
    'PUSHER_PORT',
    defaultValue: 443,
  );

  /// Scheme protokol. `wss` = WebSocket Secure (TLS).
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
  /// init kalau dev intentionally pass empty key/host.
  static bool get pusherConfigured =>
      pusherKey.isNotEmpty && pusherHost.isNotEmpty;

  /// URL Realtime Database — WAJIB eksplisit karena region-nya
  /// asia-southeast1 (bukan us-central1 default). google-services.json tidak
  /// menyertakan `database_url` (project ini dulunya dikonfigurasi cuma
  /// untuk FCM), jadi `FirebaseDatabase.instance` tanpa parameter akan gagal
  /// resolve host. Dipakai via `FirebaseDatabase.instanceFor(databaseURL: ...)`
  /// di RtdbAuthService — SATU sumber tunggal URL ini, sinkron dengan
  /// `FIREBASE_DATABASE_URL` di backend `.env` (zasha-app).
  static const String firebaseDatabaseUrl = String.fromEnvironment(
    'FIREBASE_DATABASE_URL',
    defaultValue:
        'https://zasha-online-jember-default-rtdb.asia-southeast1.firebasedatabase.app',
  );

  /// Polling interval untuk bidding/matched screen.
  ///
  /// Saat realtime configured → 15s (cuma reconciliation untuk missed event).
  /// Saat realtime NOT configured (compile-time signal kalau --dart-define
  /// PUSHER_KEY="" atau PUSHER_HOST="" di-pass) → 5s.
  static Duration get pollingFallbackInterval => pusherConfigured
      ? const Duration(seconds: 15)
      : const Duration(seconds: 5);

  // ──────────────────────────────────────────────────────────────────────
  // CHAT — koneksi terpisah ke Pusher Cloud, channel private-chat.order.{id}.
  // Auth: /api/chat/broadcasting/auth (terpisah dari /broadcasting/auth umum).
  // Kredensial sama dengan koneksi utama di atas, tapi koneksi dipisah supaya
  // lifecycle/state socket chat tidak tercampur dengan event order.
  //
  // Override saat dev:
  //   flutter run --dart-define=PUSHER_CHAT_KEY=xxx \
  //               --dart-define=PUSHER_CHAT_CLUSTER=ap1
  //
  // Kalau kosong → ChatPusherService skip init, chat tetap jalan via HTTP.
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

  /// Host WebSocket Pusher Cloud — derived dari cluster.
  static String get chatPusherHost => 'ws-$chatPusherCluster.pusher.com';

  static const int chatPusherPort = 443;
  static const String chatPusherScheme = 'wss';

  /// True kalau key chat di-config. ChatPusherService cek ini sebelum init.
  static bool get chatPusherConfigured => chatPusherKey.isNotEmpty;

  /// Tampilkan tombol "Batalkan Order" di app pelanggan (semua kategori:
  /// Umum, Ojek, Jastip 1-titik, Jastip multi-lokasi). Disembunyikan
  /// sementara per keputusan 7 Agustus 2026 — lihat
  /// `prompts/hapus-tombol-batal-order.md`. Backend (`batal()`/
  /// `BiddingService::batal()`) TETAP HIDUP, cuma UI trigger-nya yang
  /// dimatikan sampai logic rollback order Jastip multi-lokasi yang
  /// dibatalkan di tengah check-in selesai didesain. Set ke true untuk
  /// mengaktifkan kembali tanpa banyak perubahan.
  static const bool tampilkanTombolBatalOrder = false;
}
