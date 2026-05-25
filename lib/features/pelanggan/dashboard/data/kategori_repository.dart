import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';
import '../domain/kategori.dart';

class KategoriRepository {
  final Dio _dio = ApiClient.createDio();

  Future<List<Kategori>> fetchKategoris() async {
    try {
      final response = await _dio.get(ApiEndpoints.kategoris);
      final data = response.data as Map<String, dynamic>;
      final list = (data['data'] as List? ?? const []);
      return list
          .map((e) => Kategori.fromJson(e as Map<String, dynamic>))
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat daftar kategori.');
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

final kategoriRepositoryProvider = Provider<KategoriRepository>((ref) {
  return KategoriRepository();
});

final kategoriListProvider = FutureProvider<List<Kategori>>((ref) {
  return ref.read(kategoriRepositoryProvider).fetchKategoris();
});
