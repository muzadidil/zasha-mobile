import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';
import '../../jastip/data/jastip_repository.dart';
import '../domain/home_stats.dart';

class HomeStatsRepository {
  final Dio _dio = ApiClient.createDio();

  Future<HomeStats> fetchHomeStats() async {
    try {
      final response = await _dio.get(ApiEndpoints.home);
      final raw = response.data;
      final Map<String, dynamic> payload = raw is Map<String, dynamic>
          ? (raw['data'] is Map<String, dynamic>
              ? raw['data'] as Map<String, dynamic>
              : raw)
          : <String, dynamic>{};
      return HomeStats.fromJson(payload);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat data home.');
    }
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

final homeStatsRepositoryProvider = Provider<HomeStatsRepository>((ref) {
  return HomeStatsRepository();
});

final homeStatsProvider = FutureProvider<HomeStats>((ref) {
  return ref.read(homeStatsRepositoryProvider).fetchHomeStats();
});

/// Jumlah "seller aktif" untuk stat chip di home — diturunkan client-side
/// dari katalog jastip: jumlah toko UNIK yang punya minimal 1 produk di
/// GET /v1/jastip/produk. Backend belum punya field khusus seller-count,
/// jadi frontend page through semua halaman lalu hitung `toko.id` distinct.
///
/// CATATAN akurasi:
///  - Ini turunan dari daftar produk, bukan angka resmi dari backend.
///  - Toko yang TIDAK punya produk sama sekali tidak terhitung.
///  - Produk habis tetap dihitung (toko tetap "ada" di katalog). Kalau mau
///    cuma toko dgn stok > 0, filter `p.stok > 0` di loop.
///  - Page di-cap 30 (safety) supaya gak hammer kalau katalog membesar;
///    di atas itu undercount — tapi untuk skala sekarang aman.
///
/// FutureProvider non-autoDispose → dihitung sekali per sesi (cached),
/// async/non-blocking jadi gak nahan render home.
final sellerAktifCountProvider = FutureProvider<int>((ref) async {
  final repo = ref.read(jastipRepositoryProvider);
  final tokoIds = <int>{};

  final first = await repo.produkList(page: 1);
  for (final p in first.items) {
    final id = p.toko?.id;
    if (id != null && id > 0) tokoIds.add(id);
  }

  // Page sisanya — batch konkurensi 3 (bukan semua paralel sekaligus). Saat
  // home cold-start, request ini kontensi connection-pool shared-host dgn
  // homeStats/kategori/promo; firing 29 GET serempak bikin app kerasa lemot di
  // entry. Batch kecil bound in-flight ke 3 tapi tetap akurat. Cap 30 halaman.
  final lastPage = first.lastPage < 1
      ? 1
      : (first.lastPage > 30 ? 30 : first.lastPage);
  for (var start = 2; start <= lastPage; start += 3) {
    final end = (start + 2 <= lastPage) ? start + 2 : lastPage;
    final batch = await Future.wait([
      for (var page = start; page <= end; page++) repo.produkList(page: page),
    ]);
    for (final pg in batch) {
      for (final p in pg.items) {
        final id = p.toko?.id;
        if (id != null && id > 0) tokoIds.add(id);
      }
    }
  }

  return tokoIds.length;
});
