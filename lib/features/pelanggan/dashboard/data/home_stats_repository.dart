import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';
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
