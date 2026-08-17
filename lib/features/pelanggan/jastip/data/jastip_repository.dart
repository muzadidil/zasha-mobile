import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';
import '../domain/jastip_models.dart';

/// Repository jastip — wrap GET /v1/jastip/* endpoints.
/// Pola sama dgn BiddingRepository / NotificationRepository:
/// - Dio dari ApiClient (interceptor Sanctum auto-attach)
/// - DioException → ApiException friendly
class JastipRepository {
  final Dio _dio = ApiClient.createDio();

  /// Paginated list produk. Backend Laravel paginate, response shape:
  /// `{ data: [...], current_page, last_page, total }` ATAU
  /// `{ data: [...], meta: { current_page, last_page, total } }`.
  /// Parsing tolerant terhadap dua-duanya.
  Future<JastipProdukPage> produkList({
    JastipKategoriItem? kategori,
    JastipSortHarga? sort,
    int page = 1,
    /// Search bebas beranda (sub-tugas 5.7) — refetch server, BUKAN filter
    /// client-side (itu cuma narrow page yang sudah di-load).
    String? query,
    /// Filter rentang harga (sub-tugas 5.7) — berdampingan dengan [sort].
    int? hargaMin,
    int? hargaMax,
  }) async {
    try {
      final qp = <String, dynamic>{
        if (kategori != null) 'produk_kategori_id': kategori.id,
        if (sort != null) 'sort': sort.queryValue,
        if (page > 1) 'page': page,
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        if (hargaMin != null) 'harga_min': hargaMin,
        if (hargaMax != null) 'harga_max': hargaMax,
      };
      final res = await _dio.get(
        ApiEndpoints.jastipProduk,
        queryParameters: qp.isEmpty ? null : qp,
      );
      return _parseProdukPage(res.data);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat produk jastip.');
    }
  }

  /// Saran autocomplete search beranda (sub-tugas 5.7) — nama produk +
  /// warung + merek yang benar-benar ada di sistem. `q` < 2 karakter →
  /// return kosong tanpa hit backend (hemat request tiap keystroke pertama).
  Future<List<JastipSearchSuggestion>> searchSuggest(String q) async {
    final trimmed = q.trim();
    if (trimmed.length < 2) return const [];
    try {
      final res = await _dio.get(
        ApiEndpoints.jastipProdukSearchSuggest,
        queryParameters: {'q': trimmed},
      );
      final items = _extractItems(res.data);
      return items
          .whereType<Map<String, dynamic>>()
          .map(JastipSearchSuggestion.fromJson)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat saran pencarian.');
    }
  }

  /// Daftar kategori produk jastip aktif — dipakai chip filter kategori
  /// di beranda. No cache lokal, fetch fresh tiap dipanggil (provider
  /// pemanggil yang atur frekuensi refetch).
  ///
  /// `parentId` null → kategori ROOT (level teratas). Diisi → anak
  /// langsung dari kategori itu (drill-down, sub-tugas 5.2).
  Future<List<JastipKategoriItem>> kategoriList({int? parentId}) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.jastipKategoris,
        queryParameters: parentId != null ? {'parent_id': parentId} : null,
      );
      final data = res.data;
      final items = (data is Map ? data['items'] : null) as List? ?? const [];
      return items
          .map((e) => JastipKategoriItem.fromJson(e as Map<String, dynamic>))
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat kategori jastip.');
    }
  }

  /// Kategori TERFILTER milik 1 warung — hanya kategori yang benar-benar
  /// dimiliki produk warung itu (fitur lanjutan case-6, 17 Agustus 2026).
  /// Beda dari [kategoriList] (global, dipakai beranda, TETAP ADA).
  Future<List<JastipKategoriItem>> kategoriListWarung(int warungId) async {
    try {
      final res =
          await _dio.get(ApiEndpoints.jastipWarungKategoris(warungId));
      final items = _extractItems(res.data);
      return items
          .whereType<Map<String, dynamic>>()
          .map(JastipKategoriItem.fromJson)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat kategori warung.');
    }
  }

  /// Daftar merek approved, opsional filter by kategori aktif (sub-tugas
  /// 5.4). `kategoriId` null → semua merek approved (caller yang putuskan
  /// apakah mau tampilkan atau sembunyikan baris Brand saat "Semua" aktif).
  Future<List<JastipMerekItem>> merekList({int? kategoriId}) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.jastipMereks,
        queryParameters:
            kategoriId != null ? {'produk_kategori_id': kategoriId} : null,
      );
      final items = _extractItems(res.data);
      return items
          .whereType<Map<String, dynamic>>()
          .map(JastipMerekItem.fromJson)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat daftar merek.');
    }
  }

  /// Merek TERFILTER milik 1 warung — hanya merek yang benar-benar
  /// dimiliki produk warung itu (diskusi lanjutan case-6, 17 Agustus 2026).
  /// Beda dari [merekList] (global).
  Future<List<JastipMerekItem>> merekListWarung(int warungId) async {
    try {
      final res = await _dio.get(ApiEndpoints.jastipWarungMereks(warungId));
      final items = _extractItems(res.data);
      return items
          .whereType<Map<String, dynamic>>()
          .map(JastipMerekItem.fromJson)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat merek warung.');
    }
  }

  /// Saran autocomplete search DALAM 1 warung (diskusi lanjutan case-6,
  /// 17 Agustus 2026) — sama gaya [searchSuggest] beranda, scope produk
  /// dipersempit ke warung ini saja. `q` < 2 karakter → kosong tanpa hit
  /// backend.
  Future<List<JastipSearchSuggestion>> searchSuggestWarung(
    int warungId,
    String q,
  ) async {
    final trimmed = q.trim();
    if (trimmed.length < 2) return const [];
    try {
      final res = await _dio.get(
        ApiEndpoints.jastipWarungSearchSuggest(warungId),
        queryParameters: {'q': trimmed},
      );
      final items = _extractItems(res.data);
      return items
          .whereType<Map<String, dynamic>>()
          .map(JastipSearchSuggestion.fromJson)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat saran pencarian.');
    }
  }

  /// Daftar toko jastip aktif — ringan (id, nama_toko, foto). Dipakai baris
  /// ikon toko di beranda. Gagal → throw ApiException (caller silent-hide).
  Future<List<JastipTokoRingkas>> tokoList() async {
    try {
      final res = await _dio.get(ApiEndpoints.jastipTokoList);
      final items = _extractItems(res.data);
      return items
          .whereType<Map<String, dynamic>>()
          .map(JastipTokoRingkas.fromJson)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat daftar toko.');
    }
  }

  /// Daftar warung (lokasi fisik) aktif — case-6, GANTI tokoList() di level
  /// presentasi pelanggan. Dipakai baris warung di beranda.
  Future<List<JastipWarungRingkas>> warungList() async {
    try {
      final res = await _dio.get(ApiEndpoints.jastipWarungList);
      final items = _extractItems(res.data);
      return items
          .whereType<Map<String, dynamic>>()
          .map(JastipWarungRingkas.fromJson)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat daftar warung.');
    }
  }

  /// Detail warung + daftar produk GABUNGAN semua toko yang gabung jualan
  /// di warung ini (case-6). Backend kirim shape:
  ///   `{ warung: {id, nama, alamat, lat, lng, foto, jam_buka, jam_tutup,
  ///      sedang_buka}, produks: [{...JastipProduk}, ...] }`
  ///
  /// `kategoriId` opsional (fitur lanjutan, 17 Agustus 2026) — filter
  /// produk ke 1 kategori SERVER-SIDE (re-fetch, bukan filter data yang
  /// sudah di-load), dipakai JastipCategoryRow versi halaman warung.
  ///
  /// `merekId`/`query`/`hanyaPromo`/`hanyaTersedia` opsional (diskusi
  /// lanjutan case-6, 17 Agustus 2026) — SEMUA server-side re-fetch, sama
  /// pola. TIDAK ADA rentang harga (sengaja dikeluarkan dari scope warung,
  /// khusus beranda untuk bandingkan lintas warung).
  Future<({JastipWarungRingkas warung, List<JastipProduk> produks})>
      warungDetailFull(
    int id, {
    int? kategoriId,
    int? merekId,
    String? query,
    bool hanyaPromo = false,
    bool hanyaTersedia = false,
  }) async {
    try {
      final qp = <String, dynamic>{
        if (kategoriId != null) 'produk_kategori_id': kategoriId,
        if (merekId != null) 'merek_id': merekId,
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        if (hanyaPromo) 'hanya_promo': 1,
        if (hanyaTersedia) 'hanya_tersedia': 1,
      };
      final res = await _dio.get(
        ApiEndpoints.jastipWarungDetail(id),
        queryParameters: qp.isEmpty ? null : qp,
      );
      final raw = res.data;
      if (raw is! Map<String, dynamic>) {
        throw ApiException('Respons detail warung tidak valid.');
      }
      final warungJson = raw['warung'];
      if (warungJson is! Map<String, dynamic>) {
        throw ApiException('Data warung tidak ditemukan dalam respons.');
      }
      final warung = JastipWarungRingkas.fromJson(warungJson);
      final produksRaw = raw['produks'];
      final produks = produksRaw is List
          ? produksRaw
              .whereType<Map<String, dynamic>>()
              .map(JastipProduk.fromJson)
              .toList(growable: false)
          : const <JastipProduk>[];
      return (warung: warung, produks: produks);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat detail warung.');
    }
  }

  /// List produk promo (flat, gak paginated). Server kirim subset highlight.
  Future<List<JastipProduk>> produkPromo() async {
    try {
      final res = await _dio.get(ApiEndpoints.jastipProdukPromo);
      final items = _extractItems(res.data);
      return items
          .whereType<Map<String, dynamic>>()
          .map(JastipProduk.fromJson)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat promo jastip.');
    }
  }

  Future<JastipProduk> produkDetail(int id) async {
    try {
      final res = await _dio.get(ApiEndpoints.jastipProdukDetail(id));
      // Backend (JastipApiController::produkDetail) kirim shape:
      //   { produk: {...field produk...} }
      // BUKAN `{ data: {...} }`. Helper unwrap coba key 'produk' duluan,
      // fallback ke 'data', terakhir return as-is kalau sudah flat.
      // Tanpa unwrap yg tahu 'produk', json parse = envelope dgn cuma
      // key 'produk' di-cast → semua field produk null → harga=0, stok=0
      // (bug user-report: "Rp 0, stok kosong").
      final json = _unwrapObject(
        res.data,
        wrapKeys: const ['produk', 'data'],
        signatureKeys: const ['id', 'nama'],
      );
      if (json == null) {
        throw ApiException('Respons detail produk tidak valid.');
      }
      return JastipProduk.fromJson(json);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat detail produk.');
    }
  }

  /// Detail toko + daftar produk-nya. Backend kirim shape:
  ///   `{ toko: {id, nama_toko, lat, lng, tarif_per_km, ...},
  ///      produks: [{...JastipProduk}, ...] }`
  /// (produks tanpa nested `toko` karena sudah konteks parent — UI bisa
  /// fabricate fallback toko reference dari `toko` field di luar kalau perlu.)
  Future<({JastipToko toko, List<JastipProduk> produks})>
      tokoDetailFull(int id) async {
    try {
      final res = await _dio.get(ApiEndpoints.jastipTokoDetail(id));
      final raw = res.data;
      if (raw is! Map<String, dynamic>) {
        throw ApiException('Respons detail toko tidak valid.');
      }
      final tokoJson = raw['toko'];
      if (tokoJson is! Map<String, dynamic>) {
        throw ApiException('Data toko tidak ditemukan dalam respons.');
      }
      final toko = JastipToko.fromJson(tokoJson);
      final produksRaw = raw['produks'];
      final produks = produksRaw is List
          ? produksRaw
              .whereType<Map<String, dynamic>>()
              .map(JastipProduk.fromJson)
              .toList(growable: false)
          : const <JastipProduk>[];
      return (toko: toko, produks: produks);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat detail toko.');
    }
  }

  Future<JastipToko> tokoDetail(int id) async {
    try {
      final res = await _dio.get(ApiEndpoints.jastipTokoDetail(id));
      // Backend tokoDetail kirim: `{ toko: {...}, produks: [...] }`.
      // Sama pattern — unwrap via 'toko' duluan.
      final json = _unwrapObject(
        res.data,
        wrapKeys: const ['toko', 'data'],
        signatureKeys: const ['id', 'nama_toko'],
      );
      if (json == null) {
        throw ApiException('Respons detail toko tidak valid.');
      }
      return JastipToko.fromJson(json);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat detail toko.');
    }
  }

  /// Unwrap envelope JSON sampai ketemu object dgn semua `signatureKeys`.
  /// `wrapKeys` = daftar key yang mungkin dipakai backend buat bungkus
  /// payload (urut prioritas — yang paling mungkin duluan). Backend
  /// JastipApiController pakai:
  ///   - produkDetail → `{ produk: {...} }`
  ///   - tokoDetail   → `{ toko: {...}, produks: [...] }`
  ///   - generic      → `{ data: {...} }` atau flat
  ///
  /// Algoritma: tiap level, kalau current sudah punya semua `signatureKeys`,
  /// itu objek targetnya. Else coba unwrap via salah satu wrapKeys. Max
  /// depth 4 — defensive terhadap recursion / wrap berlebihan.
  Map<String, dynamic>? _unwrapObject(
    dynamic raw, {
    required List<String> wrapKeys,
    required List<String> signatureKeys,
  }) {
    Map<String, dynamic>? current =
        raw is Map<String, dynamic> ? raw : null;
    for (var i = 0; i < 4 && current != null; i++) {
      final allMatch = signatureKeys.every((k) => current!.containsKey(k));
      if (allMatch) return current;
      // Coba unwrap lewat salah satu wrapKey yang ke-detect.
      Map<String, dynamic>? next;
      for (final key in wrapKeys) {
        final inner = current[key];
        if (inner is Map<String, dynamic>) {
          next = inner;
          break;
        }
      }
      if (next == null) break;
      current = next;
    }
    return current;
  }

  /// Submit order jastip ke backend. Caller pass:
  ///   - `tokoId`        : dari `cart.tokoAktif!.id`
  ///   - `items`         : list `{ produk_id, qty, varians }` dari `cart.items`
  ///                       (`varians` = list id `JastipVarian` terpilih, opsional)
  ///   - `alamat/lat/lng`: dari `AlamatPickerResult.composeLabel()` +
  ///                       `resolveCoord()`
  ///   - `catatan`       : opsional dari TextField di cart screen
  ///
  /// Backend response 201: `{ data: { uuid, status, ... } }`. Return UUID
  /// string saja — caller pakai untuk fetch status / navigate ke tracking.
  /// Kalau response gak punya `data.uuid` (anomali backend), throw
  /// ApiException supaya UI nampilkan error proper.
  Future<String> createJastipOrder({
    required int tokoId,
    required List<({int produkId, int qty, List<JastipVarian> varians})> items,
    required String alamat,
    required double lat,
    required double lng,
    String? catatan,
    String? kodeVoucher,
  }) async {
    if (items.isEmpty) {
      throw ApiException('Keranjang kosong, tidak bisa checkout.');
    }
    try {
      final res = await _dio.post(
        ApiEndpoints.pelangganJastipOrderCreate,
        data: {
          'toko_id': tokoId,
          'items': [
            for (final it in items)
              {
                'produk_id': it.produkId,
                'qty': it.qty,
                // Kirim {id, subopsi} per varian — backend terima int
                // (klien lama) atau object (klien baru dengan sub-opsi).
                if (it.varians.isNotEmpty)
                  'varians': [
                    for (final v in it.varians)
                      {
                        'id': v.id,
                        if (v.subopsiTerpilih != null)
                          'subopsi': v.subopsiTerpilih,
                      },
                  ],
              },
          ],
          'alamat': alamat,
          'lat': lat,
          'lng': lng,
          if (catatan != null && catatan.trim().isNotEmpty)
            'catatan': catatan.trim(),
          if (kodeVoucher != null && kodeVoucher.trim().isNotEmpty)
            'kode_voucher': kodeVoucher.trim(),
        },
      );
      final raw = res.data;
      // Backend bisa kirim `{data: {uuid: ...}}` atau langsung object.
      final Map<String, dynamic> body;
      if (raw is Map<String, dynamic> && raw['data'] is Map<String, dynamic>) {
        body = raw['data'] as Map<String, dynamic>;
      } else if (raw is Map<String, dynamic>) {
        body = raw;
      } else {
        throw ApiException('Response server tidak valid.');
      }
      final uuid = body['uuid'];
      if (uuid is! String || uuid.isEmpty) {
        throw ApiException('Server tidak mengirim UUID order.');
      }
      return uuid;
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal membuat order jastip.');
    }
  }

  JastipProdukPage _parseProdukPage(dynamic raw) {
    if (raw is! Map<String, dynamic>) {
      return const JastipProdukPage(
        items: [], currentPage: 1, lastPage: 1, total: 0,
      );
    }
    final rawItems = _extractItems(raw);
    final items = rawItems
        .whereType<Map<String, dynamic>>()
        .map(JastipProduk.fromJson)
        .toList(growable: false);
    // Pagination metadata bisa di 3 lokasi:
    //   1. Flat di root (Laravel `paginate()` langsung):
    //      { data: [...], current_page, last_page, total }
    //   2. Di `meta` (Laravel API Resource collection):
    //      { data: [...], meta: { current_page, last_page, total } }
    //   3. Nested di `data` (Resource wrap manual):
    //      { data: { data: [...], current_page, last_page, total } }
    final Map<String, dynamic> metaSource;
    final nestedData = raw['data'];
    if (raw['meta'] is Map<String, dynamic>) {
      metaSource = raw['meta'] as Map<String, dynamic>;
    } else if (nestedData is Map<String, dynamic> &&
        nestedData['current_page'] != null) {
      metaSource = nestedData;
    } else {
      metaSource = raw;
    }
    return JastipProdukPage(
      items: items,
      currentPage: (metaSource['current_page'] as num?)?.toInt() ?? 1,
      lastPage: (metaSource['last_page'] as num?)?.toInt() ?? 1,
      total: (metaSource['total'] as num?)?.toInt() ?? items.length,
    );
  }

  /// Ekstrak list item dari envelope shape variabel:
  ///   1. `[...]`                             (list datar)
  ///   2. `{ data: [...] }`                   (flat envelope)
  ///   3. `{ data: { data: [...], ... } }`    (Laravel Resource paginated nested)
  ///   4. `{ items: [...] }`                  (alt key)
  ///   5. `{ data: { items: [...] } }`        (nested alt)
  ///
  /// Returns const [] kalau gak ketemu — pemanggil tampil empty state.
  List<dynamic> _extractItems(dynamic raw) {
    if (raw is List) return raw;
    if (raw is! Map<String, dynamic>) return const [];
    for (final key in const ['data', 'items']) {
      final node = raw[key];
      if (node is List) return node;
      if (node is Map<String, dynamic>) {
        for (final innerKey in const ['data', 'items']) {
          final inner = node[innerKey];
          if (inner is List) return inner;
        }
      }
    }
    return const [];
  }

  ApiException _toApiException(DioException e, {required String fallback}) {
    final res = e.response;
    if (res == null) {
      return ApiException('Koneksi gagal. Cek internet kamu.');
    }
    final code = res.statusCode;
    if (res.data is Map && res.data['message'] is String) {
      return ApiException(
        res.data['message'] as String,
        statusCode: code,
        data: res.data,
      );
    }
    return ApiException(fallback, statusCode: code, data: res.data);
  }
}

final jastipRepositoryProvider = Provider<JastipRepository>((ref) {
  return JastipRepository();
});
