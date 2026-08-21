import '../config/app_config.dart';

class ApiEndpoints {
  // Baca dari AppConfig.apiBaseUrl (compile-time, String.fromEnvironment).
  // Default = production 'https://zasha.online/api'. Override saat dev:
  //   flutter run --dart-define=API_BASE_URL=http://10.0.2.2/api
  // (Android emulator → host machine. Device fisik → IP LAN, mis.
  // http://192.168.x.x/api.) Komentar di AppConfig.apiBaseUrl udah klaim
  // 'sumber tunggal' — sekarang beneran tunggal.
  static const String baseUrl = AppConfig.apiBaseUrl;

  // Pusher channel auth (private channel subscribe). Bukan v1 — endpoint
  // infrastruktur, URL stabil lintas versi. Backend route: routes/api.php
  // dgn middleware auth:sanctum_zasha,sanctum_pelanggan.
  static const String broadcastingAuth = '/broadcasting/auth';

  // Chat broadcasting auth — endpoint TERPISAH dari /broadcasting/auth.
  // Backend dispatch ke broadcaster `pusher` (Pusher Cloud), sign pakai
  // PUSHER_APP_SECRET. Tanpa endpoint terpisah ini, signature mismatch
  // karena Reverb pakai secret berbeda.
  static const String chatBroadcastingAuth = '/chat/broadcasting/auth';

  // Chat per-order (POST kirim, GET history). Order ID = numeric.
  static String chatSend(int orderId) => '/v1/chat/$orderId/send';
  static String chatHistory(int orderId) => '/v1/chat/$orderId/history';

  // Mark semua unread incoming messages sebagai dibaca. Backend juga
  // broadcast event `chat.read` ke channel setelah update DB.
  // Response: { data: { marked_ids: [int, ...] } }
  static String chatMarkRead(int orderId) => '/v1/chat/$orderId/read';

  // Auth (pelanggan)
  static const String login = '/v1/auth/pelanggan/login';
  static const String register = '/v1/auth/pelanggan/register';
  static const String logout = '/v1/pelanggan/logout';
  // GET /v1/pelanggan/profile → {user: {...}} — hydrate authProvider.user
  // setelah restart app (token tersimpan tapi state in-memory hilang).
  static const String pelangganProfile = '/v1/pelanggan/profile';
  // POST /v1/pelanggan/avatar (multipart 'avatar') → {message, user: {...}}
  // — persist foto profil ke server supaya tetap muncul setelah re-login.
  static const String pelangganAvatar = '/v1/pelanggan/avatar';

  // Orders (legacy / board)
  static const String orders = '/v1/orders';
  static const String orderBoard = '/v1/orders/board';

  // Topup
  static const String topup = '/v1/topup';

  // Kategori
  static const String kategoris = '/v1/kategoris';

  // Home stats (pelanggan)
  // GET /v1/home → { mitra_aktif, total_terdaftar, orderan_terbaru: [...] }
  static const String home = '/v1/home';

  // Flag remote (polling.enabled, dll) — fetch sekali saat app start.
  static const String appConfig = '/v1/app-config';

  // Banner carousel beranda — dikelola admin via Filament (BannerResource).
  static const String banners = '/v1/banners';

  // Notifikasi pelanggan (Layer 1 backend). Pagination 20/page.
  // ID = UUID String (default Laravel Notifications), bukan integer.
  static const String pelangganNotifications = '/v1/pelanggan/notifications';
  static String pelangganNotificationMarkRead(String id) =>
      '/v1/pelanggan/notifications/$id/read';
  static const String pelangganNotificationsReadAll =
      '/v1/pelanggan/notifications/read-all';
  static const String pelangganNotificationsUnreadCount =
      '/v1/pelanggan/notifications/unread-count';

  // DELETE per-item. Backend privacy guard (scope ke $pelanggan->notifications()).
  static String pelangganNotificationDelete(String id) =>
      '/v1/pelanggan/notifications/$id';
  // DELETE semua notif yang sudah dibaca. PENTING urutan route di backend:
  // `/read` ditaruh SEBELUM `/{id}` supaya Laravel router gak resolve "read"
  // jadi ID. Response: { message, count }.
  static const String pelangganNotificationsDeleteRead =
      '/v1/pelanggan/notifications/read';

  // Riwayat order pelanggan (paginate 20)
  static const String pelangganOrders = '/v1/pelanggan/orders';

  // FCM device token (push notification). Pakai bearer Sanctum yg sama.
  //  - PUT  /fcm-token { token: "..." } → register/update per device
  //  - DELETE /fcm-token              → unregister pas logout
  static const String pelangganFcmToken = '/v1/pelanggan/fcm-token';

  // Firebase custom token (jembatan Sanctum → RTDB, lihat RtdbAuthService).
  // 503 kalau layer RTDB belum aktif di backend (FIREBASE_RTDB_ENABLED=false)
  // — bukan error, cuma berarti fitur realtime belum nyala, silent-skip.
  // Response: { data: { firebase_token, uid, expires_in_seconds } }
  static const String pelangganFirebaseToken = '/v1/pelanggan/firebase/token';

  // Rating yang DITERIMA pelanggan (dari mitra). Paginated 15.
  // Response: { stats: {rating_avg, total_rating}, ratings: [...], pagination }
  static const String pelangganRatings = '/v1/pelanggan/ratings';

  // Review mitra TERTENTU (dilihat pelanggan lain) — dipanggil dari popup
  // saat tap foto mitra di offer card. Bukan 15-paginated, cukup 20 terakhir.
  // Response: { zasha: {...}, reviews: [...] }
  static String zashaReviews(int id) => '/v1/pelanggan/zasha/$id/reviews';

  // Laporan pelanggan (abuse/bug). POST body:
  // { kategori: 'abuse'|'bug', title, deskripsi, severity? (bug only) }
  // Rate-limited di backend.
  static const String pelangganLaporan = '/v1/pelanggan/laporan';

  // Alamat tersimpan pelanggan (max 5/pelanggan, atomic default toggle).
  static const String pelangganAlamats = '/v1/pelanggan/alamats';
  static String pelangganAlamatById(int id) => '/v1/pelanggan/alamats/$id';
  static String pelangganAlamatSetDefault(int id) =>
      '/v1/pelanggan/alamats/$id/default';

  // Google Places proxy (server-side API key di backend, cached). Pakai
  // ?q=, ?session= (uuid 36 char), ?lat=&lng= sesuai validator backend.
  static const String placesAutocomplete = '/v1/pelanggan/places/autocomplete';
  static const String placesDetails = '/v1/pelanggan/places/details';
  static const String placesReverse = '/v1/pelanggan/places/reverse';
  // Directions (Google Directions API proxy) — polyline + jarak/durasi
  // antara 2 titik. ?origin_lat=&origin_lng=&dest_lat=&dest_lng=.
  // Response: { polyline: encoded_string|null, jarak_km, durasi_menit }.
  static const String placesDirections = '/v1/pelanggan/places/directions';

  // Estimasi harga order (jastip-style kategori). POST body:
  // { kategori_id, pickup_lat, pickup_lng, tujuan_lat, tujuan_lng }
  // Response: { estimasi_harga, jarak_km, tarif_per_km, sumber }
  static const String orderEstimasiHarga = '/v1/pelanggan/order/estimasi-harga';

  // Kamus autocomplete nama item + harga referensi Jastip (case 13).
  // ?q=goreng — Response: { data: [{ nama_item, harga_satuan }] }
  static const String jastipItemKamus = '/v1/pelanggan/jastip/item-kamus';

  // Jastip katalog (Tahap 2a — UI bagian 1). Backend siap di
  // /api/v1/jastip/* (public-ish, mungkin tetap auth Sanctum sesuai backend
  // setup).
  //  - GET /produk           ?kategori=&sort=harga_asc|harga_desc&page= → paginated
  //  - GET /produk/promo                                                 → list flat
  //  - GET /produk/{id}                                                  → detail
  //  - GET /toko/{id}                                                    → detail toko (Bagian 2 nanti)
  static const String jastipProduk = '/v1/jastip/produk';
  static const String jastipProdukPromo = '/v1/jastip/produk/promo';
  // Autocomplete search beranda (sub-tugas 5.7) — ?q= min 2 karakter.
  // Response: { items: [{label, type: produk|warung|merek}] }.
  static const String jastipProdukSearchSuggest =
      '/v1/jastip/produk/search-suggest';
  static const String jastipTokoList = '/v1/jastip/toko';
  // Kategori produk jastip (master baru, dikelola admin Filament) —
  // dynamic, no cache. Response: { items: [{id, slug, nama, icon}] }.
  static const String jastipKategoris = '/v1/jastip/kategoris';
  // Merek/brand produk jastip, opsional filter ?produk_kategori_id=
  // (sub-tugas 5.4) — dipakai baris Brand di beranda mengikuti kategori
  // aktif. Response: { items: [{id, nama, logo_url}] }.
  static const String jastipMereks = '/v1/jastip/mereks';
  static String jastipProdukDetail(int id) => '/v1/jastip/produk/$id';
  static String jastipTokoDetail(int id) => '/v1/jastip/toko/$id';
  // Warung (lokasi fisik) — case-6, GANTI toko di level presentasi
  // pelanggan. Response list: { items: [{id, nama, alamat, lat, lng,
  // foto, jam_buka, jam_tutup, sedang_buka}] }. Detail: { warung: {...
  // shape sama}, produks: [...] } (produk GABUNGAN semua toko yang
  // gabung jualan di warung ini).
  static const String jastipWarungList = '/v1/jastip/warung';
  static String jastipWarungDetail(int id) => '/v1/jastip/warung/$id';
  static String jastipWarungKategoris(int id) =>
      '/v1/jastip/warung/$id/kategoris';
  // Merek TERFILTER milik 1 warung (case-6 diskusi lanjutan) — beda dari
  // jastipMereks (global). Response shape sama.
  static String jastipWarungMereks(int id) => '/v1/jastip/warung/$id/mereks';
  // Autocomplete search DALAM 1 warung (case-6 diskusi lanjutan) — beda
  // dari jastipProdukSearchSuggest (global beranda). ?q= min 2 karakter.
  // Response: { items: [{label, type: 'produk'}] }.
  static String jastipWarungSearchSuggest(int id) =>
      '/v1/jastip/warung/$id/search-suggest';

  // Jastip — create order. Body:
  //   { toko_id, items: [{produk_id, qty}], alamat, lat, lng, catatan? }
  // Response 201: { data: { uuid, status, ... } } (BiddingOrder-shape).
  static const String pelangganJastipOrderCreate = '/v1/pelanggan/orders/jastip';

  // Jastip — terima/tolak ongkir dari toko (status nego → sepakat / nego→mencari).
  // POST tanpa body. Response: { order: {...} } (BiddingOrder-shape).
  static String jastipTerimaOngkir(String uuid) =>
      '/v1/pelanggan/jastip/orders/$uuid/terima-ongkir';
  static String jastipTolakOngkir(String uuid) =>
      '/v1/pelanggan/jastip/orders/$uuid/tolak-ongkir';

  // Bidding (pelanggan)
  static const String biddingOrders = '/v1/bidding/orders';
  static String biddingStatus(String uuid) => '/v1/bidding/orders/$uuid/status';
  static String biddingAcceptOffer(String uuid) =>
      '/v1/bidding/orders/$uuid/accept-offer';
  static String biddingCancel(String uuid) =>
      '/v1/bidding/orders/$uuid/cancel';
  static String biddingRate(String uuid) =>
      '/v1/bidding/orders/$uuid/rate';
  // PATCH naikkan harga ajuan (raise-only, server validate >= harga_ajuan
  // current + step minimum kategori).
  static String biddingHarga(String uuid) =>
      '/v1/bidding/orders/$uuid/harga';

  // PATCH kunci override harga item pickup jastip multi-lokasi setelah
  // mitra kirim koreksi (event RincianItemDikoreksi). Body:
  // { harga_satuan_override: int? } (null = kunci pakai harga_satuan_baru
  // mitra apa adanya). 422 kalau item sudah dikunci/expired duluan.
  // Backend: OrderApiController::kunciPickupItem().
  static String biddingKunciPickupItem(String uuid, int itemId) =>
      '/v1/bidding/orders/$uuid/pickup-items/$itemId/kunci';

  // PATCH — pelanggan tolak koreksi harga item (case-32). Body kosong.
  // 422 kalau item sudah final (dikunci/ditolak) duluan.
  // Backend: OrderApiController::tolakPickupItem().
  static String biddingTolakPickupItem(String uuid, int itemId) =>
      '/v1/bidding/orders/$uuid/pickup-items/$itemId/tolak';

  // Case-19 — versi KATALOG dari 2 endpoint pickup-item di atas (order
  // produk `jastip_produk`, bukan Jastip Custom). Body & semantik SAMA
  // persis (harga_ajuan_override nullable / tolak body kosong), cuma beda
  // path & guard status backend. Backend: JastipOrderApiController::
  // kunciItem()/tolakItem().
  static String jastipKunciItem(String uuid, int itemId) =>
      '/v1/pelanggan/jastip/orders/$uuid/items/$itemId/kunci';

  static String jastipTolakItem(String uuid, int itemId) =>
      '/v1/pelanggan/jastip/orders/$uuid/items/$itemId/tolak';
}
