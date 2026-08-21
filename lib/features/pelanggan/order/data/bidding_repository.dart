import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';
import '../domain/bidding_order.dart';
import '../domain/order_offer.dart';

class BiddingStatusResult {
  final BiddingOrder order;
  final List<OrderOffer> offers;
  const BiddingStatusResult({required this.order, required this.offers});
}

/// Hasil POST /v1/pelanggan/order/estimasi-harga.
/// `sumber` = label backend (mis. 'tarif_per_km', 'kategori_minimum') untuk
/// di-display ke pelanggan kalau perlu transparansi.
class EstimasiHarga {
  final int estimasiHarga;
  final double jarakKm;
  final int tarifPerKm;
  final String sumber;

  /// Breakdown ongkir per-titik jemput — HANYA terisi saat `sumber ==
  /// 'multi_warung'` (backend `EstimasiHargaController`, branch pickups>1,
  /// pakai `JastipMultiWarungOngkirService::hitungRinci()`). Urutan array
  /// SAMA PERSIS dengan urutan `pickups[]` yang dikirim di request — caller
  /// (form) match by index ke `_extraPickups`/pickup list lokal untuk dapat
  /// nama/alamat lokasi (endpoint ini cuma balikin lat/lng, bukan alamat).
  /// Null/kosong = order 1-titik lama (tidak ada breakdown, tidak relevan).
  final List<RincianOngkirLokasi> rincianOngkir;

  const EstimasiHarga({
    required this.estimasiHarga,
    required this.jarakKm,
    required this.tarifPerKm,
    required this.sumber,
    this.rincianOngkir = const [],
  });

  factory EstimasiHarga.fromJson(Map<String, dynamic> json) {
    final rincianRaw = json['rincian_ongkir'];
    return EstimasiHarga(
      estimasiHarga: (json['estimasi_harga'] as num?)?.toInt() ?? 0,
      jarakKm: (json['jarak_km'] as num?)?.toDouble() ?? 0,
      tarifPerKm: (json['tarif_per_km'] as num?)?.toInt() ?? 0,
      sumber: (json['sumber'] ?? '') as String,
      rincianOngkir: rincianRaw is List
          ? rincianRaw
              .whereType<Map>()
              .map((m) =>
                  RincianOngkirLokasi.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
          : const [],
    );
  }
}

/// Satu baris breakdown ongkir per-lokasi (backend:
/// `JastipMultiWarungOngkirService::hitungRinci()`). `kontribusi` = ongkir
/// rupiah lokasi ini (sudah dibulatkan; total semua baris = `estimasiHarga`,
/// modulo pembulatan trivial per-baris). Tidak ada nama/alamat di sini —
/// backend cuma balikin lat/lng, caller match by index ke pickup lokal.
class RincianOngkirLokasi {
  final double lat;
  final double lng;
  final double jarakKm;
  final int kontribusi;

  const RincianOngkirLokasi({
    required this.lat,
    required this.lng,
    required this.jarakKm,
    required this.kontribusi,
  });

  factory RincianOngkirLokasi.fromJson(Map<String, dynamic> json) {
    return RincianOngkirLokasi(
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0,
      jarakKm: (json['jarak_km'] as num?)?.toDouble() ?? 0,
      kontribusi: (json['kontribusi'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Hasil GET /v1/pelanggan/orders — list + meta pagination.
/// Phase 1 cuma pakai page 1 (perPage 20). Pagination disimpan biar
/// gampang lanjut load-more nanti.
class PelangganOrdersPage {
  final List<BiddingOrder> orders;
  final int currentPage;
  final int lastPage;
  final int total;

  const PelangganOrdersPage({
    required this.orders,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });
}

class BiddingRepository {
  final Dio _dio = ApiClient.createDio();

  Future<BiddingOrder> createOrder({
    required int kategoriId,
    String? title,
    String? deskripsi,
    required int hargaAjuan,
    required String alamat,
    required double lokasiLat,
    required double lokasiLng,
    String? metodeBayar,
    required int timeoutSeconds,
    dynamic rincian,
    // Jadwal pelaksanaan/acara (ISO8601) — hanya dikirim untuk kategori
    // dgn `butuh_jadwal=true` (travel/charter).
    String? jadwalMulai,
    // Jastip-style: lokasi pickup (toko/tempat beli). Opsional — hanya
    // dikirim untuk kategori dgn `butuh_alamat_pickup=true`.
    String? alamatPickup,
    double? alamatPickupLat,
    double? alamatPickupLng,
    // >1 titik jemput (opsional) — kalau terisi (>=2 baris), MENGGANTIKAN
    // alamat_pickup* tunggal di atas untuk penyimpanan detail backend
    // (server tetap isi alamat_pickup* dari titik anchor). Null/kosong =
    // perilaku lama (1 titik dari alamatPickup* saja).
    //
    // PENGECUALIAN (case-35): entry manapun yang bawa `items` (rincian
    // barang, khusus Jastip — lihat _buildPickupsPayload() di
    // order_form_content.dart) WAJIB tetap dikirim walau cuma 1 titik.
    // Guard `length > 1` di bawah ditulis SEBELUM fitur rincian-item-per-
    // lokasi ada — untuk kategori legacy (Kurir/Ojek `butuh_alamat_pickup`
    // tanpa tipe_lokasi) yang tidak pernah punya `items`, 1 titik memang
    // cukup lewat alamat_pickup* saja. Tapi untuk Jastip, `pickups[0].items`
    // adalah SATU-SATUNYA jalur rincian barang sampai ke backend — kalau
    // dibuang di sini, pelanggan yang isi rincian di form untuk order
    // 1-lokasi kehilangan data itu tanpa jejak (bug dilaporkan user
    // 9 Agustus 2026: mitra tidak lihat rincian sama sekali untuk jastip
    // 1-lokasi, padahal pelanggan sudah isi).
    List<Map<String, dynamic>>? pickups,
    // Mekanisme lokasi dua-titik BARU (`kategoris.tipe_lokasi` — ojek /
    // jastip / kurir). MUTUALLY EXCLUSIVE dgn alamatPickup* di atas (field
    // lama) — hanya salah satu grup yang terisi tergantung kategori.
    // Titik jemput — selalu dikirim kalau tipe_lokasi kategori terisi.
    String? jemputAlamat,
    double? jemputLat,
    double? jemputLng,
    // Titik tujuan — hanya untuk tipe_lokasi == 'ojek'.
    String? tujuanAlamatBaru,
    double? tujuanLatBaru,
    double? tujuanLngBaru,
    // Titik antar — hanya untuk tipe_lokasi == 'jastip' / 'kurir'.
    String? antarAlamat,
    double? antarLat,
    double? antarLng,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.biddingOrders,
        data: {
          'kategori_id': kategoriId,
          'title': ?((title?.isNotEmpty ?? false) ? title : null),
          'deskripsi':
              ?((deskripsi?.isNotEmpty ?? false) ? deskripsi : null),
          'harga_ajuan': hargaAjuan,
          'alamat': alamat,
          'lokasi_lat': lokasiLat,
          'lokasi_lng': lokasiLng,
          'metode_bayar': ?metodeBayar,
          'timeout_seconds': timeoutSeconds,
          'rincian': ?rincian,
          'jadwal_mulai': ?jadwalMulai,
          'alamat_pickup':
              ?((alamatPickup?.isNotEmpty ?? false) ? alamatPickup : null),
          'alamat_pickup_lat': ?alamatPickupLat,
          'alamat_pickup_lng': ?alamatPickupLng,
          'pickups': ?((pickups != null &&
                  (pickups.length > 1 ||
                      pickups.any((p) =>
                          (p['items'] as List?)?.isNotEmpty ?? false)))
              ? pickups
              : null),
          'jemput_alamat':
              ?((jemputAlamat?.isNotEmpty ?? false) ? jemputAlamat : null),
          'jemput_lat': ?jemputLat,
          'jemput_lng': ?jemputLng,
          'tujuan_alamat': ?((tujuanAlamatBaru?.isNotEmpty ?? false)
              ? tujuanAlamatBaru
              : null),
          'tujuan_lat': ?tujuanLatBaru,
          'tujuan_lng': ?tujuanLngBaru,
          'antar_alamat':
              ?((antarAlamat?.isNotEmpty ?? false) ? antarAlamat : null),
          'antar_lat': ?antarLat,
          'antar_lng': ?antarLng,
        },
      );

      final data = response.data as Map<String, dynamic>;
      return BiddingOrder.fromJson(data['order'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal membuat order.');
    }
  }

  /// Hitung estimasi harga server-side dari koord pickup → tujuan.
  /// Dipanggil hanya untuk kategori `estimasi_harga_aktif=true`.
  ///
  /// `pickups` (opsional, >1 titik) — jastip multi-lokasi: backend
  /// `EstimasiHargaController` pakai `JastipMultiWarungOngkirService::
  /// hitung()` (bukan cuma anchor 2-titik) kalau field ini terisi >1 baris,
  /// supaya ongkir mampir tiap titik ikut terhitung sebelum submit (master
  /// spec §2.3/§3). Sama pola dgn `createOrder(pickups: ...)` — hanya
  /// dikirim kalau length > 1, biar backend lama/kategori non-jastip tidak
  /// kena payload baru sama sekali.
  Future<EstimasiHarga> estimasiHarga({
    required int kategoriId,
    required double pickupLat,
    required double pickupLng,
    required double tujuanLat,
    required double tujuanLng,
    List<Map<String, dynamic>>? pickups,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.orderEstimasiHarga,
        data: {
          'kategori_id': kategoriId,
          'pickup_lat': pickupLat,
          'pickup_lng': pickupLng,
          'tujuan_lat': tujuanLat,
          'tujuan_lng': tujuanLng,
          if (pickups != null && pickups.length > 1) 'pickups': pickups,
        },
      );
      final data = response.data as Map<String, dynamic>;
      return EstimasiHarga.fromJson(data);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menghitung estimasi harga.');
    }
  }

  /// Kunci override harga item pickup jastip multi-lokasi setelah mitra
  /// koreksi (event Pusher `RincianItemDikoreksi`). `hargaSatuanOverride`
  /// null = terima nominal koreksi mitra apa adanya; non-null = pelanggan
  /// override ke nominal sendiri. Sekali dikunci, final (server 422 kalau
  /// dipanggil lagi utk item yg sama — lihat `ApiException.statusCode`).
  Future<BiddingOrder> kunciPickupItem(
    String uuid,
    int itemId, {
    int? hargaSatuanOverride,
  }) async {
    try {
      final response = await _dio.patch(
        ApiEndpoints.biddingKunciPickupItem(uuid, itemId),
        data: {
          'harga_satuan_override': ?hargaSatuanOverride,
        },
      );
      final data = response.data as Map<String, dynamic>;
      return BiddingOrder.fromJson(data['order'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal mengunci harga item.');
    }
  }

  /// Tolak koreksi harga item pickup jastip multi-lokasi (case-32) — mirror
  /// [kunciPickupItem] tapi tanpa body. Item jadi `status=ditolak`,
  /// dikeluarkan dari subtotal/total di response `order` yang dikembalikan.
  /// Sekali ditolak, final (server 422 kalau dipanggil lagi — sama pola
  /// dengan kunciPickupItem).
  Future<BiddingOrder> tolakPickupItem(String uuid, int itemId) async {
    try {
      final response = await _dio.patch(
        ApiEndpoints.biddingTolakPickupItem(uuid, itemId),
      );
      final data = response.data as Map<String, dynamic>;
      return BiddingOrder.fromJson(data['order'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menolak item.');
    }
  }

  /// Case-19 — versi KATALOG dari [kunciPickupItem] (order produk
  /// `jastip_produk`, bukan Jastip Custom). `hargaAjuanOverride` null =
  /// terima nominal ajuan kurir apa adanya. Sama-sama final sekali dikunci
  /// (422 kalau dipanggil lagi).
  Future<BiddingOrder> kunciItem(
    String uuid,
    int itemId, {
    int? hargaAjuanOverride,
  }) async {
    try {
      final response = await _dio.patch(
        ApiEndpoints.jastipKunciItem(uuid, itemId),
        data: {
          'harga_ajuan_override': ?hargaAjuanOverride,
        },
      );
      final data = response.data as Map<String, dynamic>;
      return BiddingOrder.fromJson(data['order'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal mengunci harga item.');
    }
  }

  /// Case-19 — versi KATALOG dari [tolakPickupItem]. Item jadi
  /// `status=ditolak`, di-drop dari subtotal/total di response, order
  /// TIDAK otomatis batal kecuali semua item ditolak (logic di backend).
  Future<BiddingOrder> tolakItem(String uuid, int itemId) async {
    try {
      final response = await _dio.patch(
        ApiEndpoints.jastipTolakItem(uuid, itemId),
      );
      final data = response.data as Map<String, dynamic>;
      return BiddingOrder.fromJson(data['order'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menolak item.');
    }
  }

  Future<BiddingStatusResult> getStatus(String uuid) async {
    try {
      final response = await _dio.get(ApiEndpoints.biddingStatus(uuid));
      final data = response.data as Map<String, dynamic>;
      final orderJson = data['order'] as Map<String, dynamic>;
      final offersJson = (data['offers'] as List? ?? const []);
      return BiddingStatusResult(
        order: BiddingOrder.fromJson(orderJson),
        offers: offersJson
            .map((o) => OrderOffer.fromJson(o as Map<String, dynamic>))
            .toList(growable: false),
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat status order.');
    }
  }

  Future<BiddingOrder> acceptOffer(String uuid, int offerId) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.biddingAcceptOffer(uuid),
        data: {'offer_id': offerId},
      );
      final data = response.data as Map<String, dynamic>;
      return BiddingOrder.fromJson(data['order'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menerima tawaran.');
    }
  }

  /// Naikkan harga ajuan order. Server raise-only — kalau hargaBaru <=
  /// harga_ajuan current, dapet 422 dengan pesan dari validator.
  /// Response: order dengan harga_ajuan terbaru (sumber kebenaran).
  Future<BiddingOrder> raiseHarga(String uuid, int hargaBaru) async {
    try {
      final response = await _dio.patch(
        ApiEndpoints.biddingHarga(uuid),
        data: {'harga_ajuan': hargaBaru},
      );
      final data = response.data as Map<String, dynamic>;
      return BiddingOrder.fromJson(data['order'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menaikkan harga.');
    }
  }

  Future<void> cancelOrder(String uuid, String reason) async {
    try {
      await _dio.post(
        ApiEndpoints.biddingCancel(uuid),
        data: {'reason': reason},
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal membatalkan order.');
    }
  }

  Future<void> rateOrder(
    String uuid, {
    required int bintang,
    String? komentar,
  }) async {
    try {
      await _dio.post(
        ApiEndpoints.biddingRate(uuid),
        data: {
          'bintang': bintang,
          if (komentar != null && komentar.isNotEmpty) 'komentar': komentar,
        },
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal mengirim rating.');
    }
  }

  /// Review mitra tertentu (dipanggil dari popup offer card, bukan halaman
  /// riwayat rating milik pelanggan sendiri). Return JSON mentah — shape-nya
  /// { zasha: {...}, reviews: [...] }, di-parse widget pemanggil langsung
  /// (tidak butuh model domain terpisah untuk kebutuhan sekali pakai ini).
  Future<Map<String, dynamic>> getZashaReviews(int zashaId) async {
    try {
      final response = await _dio.get(ApiEndpoints.zashaReviews(zashaId));
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat review mitra.');
    }
  }

  Future<PelangganOrdersPage> getPelangganOrders({int page = 1}) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.pelangganOrders,
        queryParameters: page > 1 ? {'page': page} : null,
      );
      final data = res.data as Map<String, dynamic>;
      final ordersJson = (data['orders'] as List? ?? const []);
      final paginationJson = data['pagination'] as Map<String, dynamic>?;
      return PelangganOrdersPage(
        orders: ordersJson
            .map((o) => BiddingOrder.fromJson(o as Map<String, dynamic>))
            .toList(growable: false),
        currentPage:
            (paginationJson?['current_page'] as num?)?.toInt() ?? 1,
        lastPage: (paginationJson?['last_page'] as num?)?.toInt() ?? 1,
        total: (paginationJson?['total'] as num?)?.toInt() ?? 0,
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat riwayat order.');
    }
  }

  ApiException _toApiException(DioException e, {required String fallback}) {
    final res = e.response;
    if (res == null) {
      return ApiException('Koneksi gagal. Cek internet kamu.');
    }
    final code = res.statusCode;
    if (code == 422) {
      // Laravel validator: { errors: { field: [msg] } } — ambil first message.
      final errors = res.data is Map ? res.data['errors'] : null;
      if (errors is Map && errors.isNotEmpty) {
        final firstList = errors.values.first;
        if (firstList is List && firstList.isNotEmpty) {
          return ApiException(
            firstList.first.toString(),
            statusCode: code,
            data: res.data,
          );
        }
      }
      // Domain exception (BiddingException/OrderException) — backend kirim
      // { message: "..." } TANPA errors map. Pakai message verbatim biar pesan
      // spesifik ("Selesaikan dulu order yang masih jalan: ...") nyampe ke
      // layar, bukan ke-overwrite "Validasi gagal." generic.
      if (res.data is Map && res.data['message'] is String) {
        return ApiException(
          res.data['message'] as String,
          statusCode: code,
          data: res.data,
        );
      }
      return ApiException('Validasi gagal.', statusCode: code, data: res.data);
    }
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

final biddingRepositoryProvider = Provider<BiddingRepository>((ref) {
  return BiddingRepository();
});

/// Riwayat order pelanggan — page 1 (20 item terbaru).
/// Pull-to-refresh: `ref.invalidate(pelangganOrdersProvider)`.
final pelangganOrdersProvider =
    FutureProvider.autoDispose<PelangganOrdersPage>((ref) {
  return ref.read(biddingRepositoryProvider).getPelangganOrders();
});
