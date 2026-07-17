import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'endpoints.dart';
import 'session_expiry.dart';

class ApiClient {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  // Satu Dio dipakai bersama semua repository. Sebelumnya tiap repo bikin Dio
  // sendiri → tiap instance punya HttpClient + connection-pool terpisah, jadi
  // keep-alive gak ke-reuse antar-repo. Saat home cold-start nembak ~4 repo
  // beda sekaligus, itu = handshake TLS ekstra per repo ke host yang sama →
  // nambah latency. Aman di-share: token dibaca per-request di onRequest (gak
  // ada Authorization yang ke-bake), base URL tunggal, gak ada call-site yang
  // mutasi options/interceptors per-instance.
  static Dio? _shared;

  static Dio createDio() => _shared ??= _build();

  static Dio _build() {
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
        // 401 pada request yang MEMBAWA token = sesi berakhir (token
        // kedaluwarsa/di-revoke server) → trigger logout global via
        // SessionExpiry (handler di-set di app.dart: clear storage +
        // redirect /login). Dua pengecualian:
        //  - request tanpa Authorization (belum login) — bukan sesi habis;
        //  - endpoint /auth/ (login/register) — 401 di sana artinya
        //    kredensial salah, biar layar login yang menampilkan errornya.
        final status = e.response?.statusCode;
        final hadToken = e.requestOptions.headers.containsKey('Authorization');
        final isAuthEndpoint = e.requestOptions.path.contains('/auth/');
        if (status == 401 && hadToken && !isAuthEndpoint) {
          SessionExpiry.notify();
        }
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
