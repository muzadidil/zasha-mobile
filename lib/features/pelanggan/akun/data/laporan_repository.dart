import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';

/// Client untuk endpoint laporan pelanggan (abuse/bug).
///
/// Pola sama dengan NotificationRepository (Dio dari api_client + Riverpod
/// Provider). Token Sanctum auto-attach via interceptor api_client.
class LaporanRepository {
  final Dio _dio = ApiClient.createDio();

  /// POST /v1/pelanggan/laporan
  /// kategori: 'abuse' | 'bug'
  /// severity: 'low' | 'medium' | 'high' | 'critical' — opsional, dipakai
  /// untuk kategori 'bug'. Untuk 'abuse' biarkan null.
  Future<void> submit({
    required String kategori,
    required String title,
    required String deskripsi,
    String? severity,
  }) async {
    try {
      await _dio.post(
        ApiEndpoints.pelangganLaporan,
        data: {
          'kategori': kategori,
          'title': title,
          'deskripsi': deskripsi,
          if (severity != null) 'severity': severity,
        },
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal mengirim laporan.');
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

final laporanRepositoryProvider = Provider<LaporanRepository>((ref) {
  return LaporanRepository();
});
