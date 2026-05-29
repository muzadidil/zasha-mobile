import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'endpoints.dart';

class ApiClient {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static Dio createDio() {
    // Timeout di-naikin dari 15s → cover cold-start Hostinger shared
    // (Laravel boot + opcache miss bisa 6-16 detik di first hit).
    // - connectTimeout 20s: TCP handshake + TLS, jarang butuh lebih
    // - receiveTimeout 45s: cover ~95% kasus cold-start
    // - sendTimeout 30s: explicit (sebelumnya null = no timeout)
    final dio = Dio(BaseOptions(
      baseUrl: ApiEndpoints.baseUrl,
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 45),
      sendTimeout: const Duration(seconds: 30),
      headers: {
        'Accept': 'application/json',
        'X-Requested-With': 'XMLHttpRequest',
      },
    ));

    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read(key: 'auth_token');
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        return handler.next(options);
      },
      onError: (e, handler) {
        // TODO: handle 401 → logout
        return handler.next(e);
      },
    ));

    return dio;
  }

  /// Map `DioException` ke pesan user-friendly. Dipakai repository
  /// untuk catchall (selain status code yang sudah di-handle spesifik
  /// seperti 401/422/403). Sebelumnya semua non-spesifik jatuh ke
  /// "Koneksi gagal. Cek internet kamu." — misleading kalau penyebab
  /// real-nya timeout / 5xx / dst.
  static String humanDioMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Server lambat, coba lagi sebentar.';
      case DioExceptionType.sendTimeout:
        return 'Upload terlambat, cek koneksi lalu coba lagi.';
      case DioExceptionType.connectionError:
        return 'Tidak ada koneksi internet.';
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        if (code >= 500) return 'Server bermasalah, coba lagi nanti.';
        return 'Terjadi kesalahan ($code).';
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return 'Terjadi kesalahan, coba lagi.';
    }
  }
}
