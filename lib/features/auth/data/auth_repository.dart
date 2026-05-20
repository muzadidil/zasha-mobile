import 'package:dio/dio.dart';
import '../../../core/api/api_client.dart';
import '../../../core/errors/api_exception.dart';
import '../domain/auth_models.dart';

class AuthRepository {
  final Dio _dio = ApiClient.createDio();

  Future<AuthResponse> loginPelanggan({
    required String hp,
    required String password,
    String deviceName = 'flutter_mobile',
  }) async {
    try {
      final response = await _dio.post(
        '/v1/auth/pelanggan/login',
        data: {
          'hp': hp,
          'password': password,
          'device_name': deviceName,
        },
      );

      return AuthResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw ApiException('Nomor HP atau password salah');
      }
      if (e.response?.statusCode == 422) {
        final errors = e.response?.data['errors'] as Map<String, dynamic>?;
        final firstError = errors?.values.first as List?;
        throw ApiException(
          (firstError?.first as String?) ?? 'Validasi gagal',
        );
      }
      if (e.response?.statusCode == 403) {
        throw ApiException(
          (e.response?.data['message'] as String?) ?? 'Akun belum diverifikasi',
        );
      }
      throw ApiException('Koneksi gagal. Cek internet kamu.');
    }
  }

  Future<AuthResponse> registerPelanggan({
    required String nama,
    required String hp,
    required String password,
    String deviceName = 'flutter_mobile',
  }) async {
    try {
      final response = await _dio.post(
        '/v1/auth/pelanggan/register',
        data: {
          'nama': nama,
          'hp': hp,
          'password': password,
          'device_name': deviceName,
        },
      );

      return AuthResponse.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response?.statusCode == 422) {
        final errors = e.response?.data['errors'] as Map<String, dynamic>?;
        final firstError = errors?.values.first as List?;
        throw ApiException(
          (firstError?.first as String?) ?? 'Validasi gagal',
        );
      }
      throw ApiException('Koneksi gagal. Cek internet kamu.');
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post('/v1/pelanggan/logout');
    } catch (_) {
      // Silent fail — token akan tetap di-clear di local
    }
  }
}
