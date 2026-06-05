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
