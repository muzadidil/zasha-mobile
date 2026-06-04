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
    JastipKategori? kategori,
    JastipSortHarga? sort,
    int page = 1,
  }) async {
    try {
      final qp = <String, dynamic>{
        if (kategori?.queryValue != null) 'kategori': kategori!.queryValue,
        if (sort != null) 'sort': sort.queryValue,
        if (page > 1) 'page': page,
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

  /// List produk promo (flat, gak paginated). Server kirim subset highlight.
  Future<List<JastipProduk>> produkPromo() async {
    try {
      final res = await _dio.get(ApiEndpoints.jastipProdukPromo);
      final raw = res.data;
      final List items;
      if (raw is List) {
        items = raw;
      } else if (raw is Map<String, dynamic>) {
        final data = raw['data'];
        items = data is List ? data : const [];
      } else {
        items = const [];
      }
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
      final data = res.data;
      // Backend bisa kirim `{data: {...}}` atau langsung object.
      final json = data is Map<String, dynamic> && data['data'] is Map<String, dynamic>
          ? data['data'] as Map<String, dynamic>
          : (data as Map<String, dynamic>);
      return JastipProduk.fromJson(json);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat detail produk.');
    }
  }

  Future<JastipToko> tokoDetail(int id) async {
    try {
      final res = await _dio.get(ApiEndpoints.jastipTokoDetail(id));
      final data = res.data;
      final json = data is Map<String, dynamic> && data['data'] is Map<String, dynamic>
          ? data['data'] as Map<String, dynamic>
          : (data as Map<String, dynamic>);
      return JastipToko.fromJson(json);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat detail toko.');
    }
  }

  JastipProdukPage _parseProdukPage(dynamic raw) {
    if (raw is! Map<String, dynamic>) {
      return const JastipProdukPage(
        items: [], currentPage: 1, lastPage: 1, total: 0,
      );
    }
    // Items: prioritas `data` (Laravel default). Fallback `items`.
    final rawItems = raw['data'] is List
        ? raw['data'] as List
        : (raw['items'] is List ? raw['items'] as List : const []);
    final items = rawItems
        .whereType<Map<String, dynamic>>()
        .map(JastipProduk.fromJson)
        .toList(growable: false);
    // Pagination: bisa flat di root atau di `meta`.
    final metaSource =
        raw['meta'] is Map<String, dynamic> ? raw['meta'] as Map<String, dynamic> : raw;
    return JastipProdukPage(
      items: items,
      currentPage: (metaSource['current_page'] as num?)?.toInt() ?? 1,
      lastPage: (metaSource['last_page'] as num?)?.toInt() ?? 1,
      total: (metaSource['total'] as num?)?.toInt() ?? items.length,
    );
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
