import 'package:dio/dio.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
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
      final code = e.response?.statusCode;
      if (code == 401) {
        throw ApiException(
          'Nomor HP atau password salah',
          statusCode: 401,
        );
      }
      if (code == 422) {
        final errors = e.response?.data['errors'] as Map<String, dynamic>?;
        final firstError = errors?.values.first as List?;
        throw ApiException(
          (firstError?.first as String?) ?? 'Validasi gagal',
          statusCode: 422,
          data: errors,
        );
      }
      if (code == 403) {
        throw ApiException(
          (e.response?.data['message'] as String?) ?? 'Akun belum diverifikasi',
          statusCode: 403,
        );
      }
      throw ApiException(
        'Koneksi gagal. Cek internet kamu.',
        statusCode: code,
      );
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
      final code = e.response?.statusCode;
      if (code == 422) {
        final errors = e.response?.data['errors'] as Map<String, dynamic>?;
        final firstError = errors?.values.first as List?;
        throw ApiException(
          (firstError?.first as String?) ?? 'Validasi gagal',
          statusCode: 422,
          data: errors,
        );
      }
      throw ApiException(
        'Koneksi gagal. Cek internet kamu.',
        statusCode: code,
      );
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post('/v1/pelanggan/logout');
    } catch (_) {
      // Silent fail — token akan tetap di-clear di local
    }
  }

  /// Upload foto profil ke server (multipart 'avatar'). Backend simpan ke
  /// disk public dan return UserData ter-update dengan avatar_url baru.
  /// Pakai bytes + filename biar universal (web tidak support File path).
  /// Throws ApiException dengan pesan dari validator (422: format/ukuran)
  /// atau fallback message.
  Future<UserData> uploadAvatar({
    required List<int> bytes,
    required String filename,
  }) async {
    try {
      final form = FormData.fromMap({
        'avatar': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final response = await _dio.post(
        ApiEndpoints.pelangganAvatar,
        data: form,
      );
      final data = response.data as Map<String, dynamic>;
      return UserData.fromJson(data['user'] as Map<String, dynamic>);
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 422) {
        final errors = e.response?.data is Map
            ? (e.response?.data['errors'] as Map?)
            : null;
        if (errors != null && errors.isNotEmpty) {
          final firstList = errors.values.first;
          if (firstList is List && firstList.isNotEmpty) {
            throw ApiException(
              firstList.first.toString(),
              statusCode: 422,
            );
          }
        }
        throw ApiException('Validasi foto gagal.', statusCode: 422);
      }
      if (e.response?.data is Map && e.response?.data['message'] is String) {
        throw ApiException(
          e.response!.data['message'] as String,
          statusCode: code,
        );
      }
      throw ApiException('Gagal upload foto.', statusCode: code);
    }
  }

  /// Hydrate user data dari server pakai token tersimpan (Sanctum auto-attach
  /// via api_client). Dipanggil saat splash setelah cek token, biar UI tidak
  /// fallback ke 'Pelanggan' / 'Calon Pelanggan' setelah restart app.
  /// Throws ApiException(statusCode: 401) kalau token invalid/expired —
  /// caller wajib logout + redirect ke login. Status code lain → propagate
  /// supaya caller bisa pilih tetap masuk (offline-tolerant).
  Future<UserData> fetchProfile() async {
    try {
      final response = await _dio.get(ApiEndpoints.pelangganProfile);
      final data = response.data as Map<String, dynamic>;
      final userJson = data['user'] as Map<String, dynamic>;
      return UserData.fromJson(userJson);
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401) {
        throw ApiException('Token tidak valid', statusCode: 401);
      }
      throw ApiException(
        'Gagal memuat profil.',
        statusCode: code,
      );
    }
  }
}
