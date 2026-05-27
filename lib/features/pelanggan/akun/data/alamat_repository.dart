import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';

/// Model alamat pelanggan dari API. Field name sesuai backend
/// presenter (label, alamat, lokasi_lat, lokasi_lng, is_default).
class AlamatPelanggan {
  final int id;
  final String label;
  final String alamat;
  final double? lokasiLat;
  final double? lokasiLng;
  final bool isDefault;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const AlamatPelanggan({
    required this.id,
    required this.label,
    required this.alamat,
    this.lokasiLat,
    this.lokasiLng,
    required this.isDefault,
    this.createdAt,
    this.updatedAt,
  });

  factory AlamatPelanggan.fromJson(Map<String, dynamic> json) {
    return AlamatPelanggan(
      id: (json['id'] as num).toInt(),
      label: (json['label'] ?? '') as String,
      alamat: (json['alamat'] ?? '') as String,
      lokasiLat: _toNullableDouble(json['lokasi_lat']),
      lokasiLng: _toNullableDouble(json['lokasi_lng']),
      isDefault: (json['is_default'] ?? false) as bool,
      createdAt: _parseDate(json['created_at']),
      updatedAt: _parseDate(json['updated_at']),
    );
  }

  static double? _toNullableDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }
}

/// Hasil GET /v1/pelanggan/alamats — list + meta `max` (5) + `total`.
class AlamatListResult {
  final List<AlamatPelanggan> alamats;
  final int max;
  final int total;

  const AlamatListResult({
    required this.alamats,
    required this.max,
    required this.total,
  });
}

class AlamatRepository {
  final Dio _dio = ApiClient.createDio();

  Future<AlamatListResult> getAlamats() async {
    try {
      final res = await _dio.get(ApiEndpoints.pelangganAlamats);
      final data = res.data as Map<String, dynamic>;
      final list = (data['alamats'] as List? ?? const [])
          .map((j) => AlamatPelanggan.fromJson(j as Map<String, dynamic>))
          .toList(growable: false);
      return AlamatListResult(
        alamats: list,
        max: (data['max'] as num?)?.toInt() ?? 5,
        total: (data['total'] as num?)?.toInt() ?? list.length,
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat alamat.');
    }
  }

  Future<AlamatPelanggan> createAlamat({
    required String label,
    required String alamat,
    double? lokasiLat,
    double? lokasiLng,
    bool? isDefault,
  }) async {
    try {
      final res = await _dio.post(
        ApiEndpoints.pelangganAlamats,
        data: {
          'label': label,
          'alamat': alamat,
          'lokasi_lat': ?lokasiLat,
          'lokasi_lng': ?lokasiLng,
          'is_default': ?isDefault,
        },
      );
      final data = res.data as Map<String, dynamic>;
      return AlamatPelanggan.fromJson(data['alamat'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menambah alamat.');
    }
  }

  Future<AlamatPelanggan> updateAlamat({
    required int id,
    required String label,
    required String alamat,
    double? lokasiLat,
    double? lokasiLng,
    bool? isDefault,
  }) async {
    try {
      final res = await _dio.put(
        ApiEndpoints.pelangganAlamatById(id),
        data: {
          'label': label,
          'alamat': alamat,
          'lokasi_lat': ?lokasiLat,
          'lokasi_lng': ?lokasiLng,
          'is_default': ?isDefault,
        },
      );
      final data = res.data as Map<String, dynamic>;
      return AlamatPelanggan.fromJson(data['alamat'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memperbarui alamat.');
    }
  }

  Future<void> deleteAlamat(int id) async {
    try {
      await _dio.delete(ApiEndpoints.pelangganAlamatById(id));
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menghapus alamat.');
    }
  }

  Future<AlamatPelanggan> setDefaultAlamat(int id) async {
    try {
      final res = await _dio.post(ApiEndpoints.pelangganAlamatSetDefault(id));
      final data = res.data as Map<String, dynamic>;
      return AlamatPelanggan.fromJson(data['alamat'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal set alamat default.');
    }
  }

  /// Konversi DioException → ApiException pakai pesan server kalau ada.
  /// Untuk 422: pakai pesan field error pertama kalau `errors[]` ada, atau
  /// pakai `message` polos (kasus AlamatException max 5).
  ApiException _toApiException(DioException e, {required String fallback}) {
    final res = e.response;
    if (res == null) {
      return ApiException('Koneksi gagal. Cek internet kamu.');
    }
    final code = res.statusCode;
    if (code == 422) {
      final errors = res.data is Map ? res.data['errors'] : null;
      if (errors is Map && errors.isNotEmpty) {
        final firstList = errors.values.first;
        if (firstList is List && firstList.isNotEmpty) {
          return ApiException(
            firstList.first.toString(),
            statusCode: code,
            data: res.data,
          );
        }
      }
      if (res.data is Map && res.data['message'] is String) {
        return ApiException(
          res.data['message'] as String,
          statusCode: code,
          data: res.data,
        );
      }
      return ApiException('Validasi gagal.', statusCode: code, data: res.data);
    }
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

final alamatRepositoryProvider = Provider<AlamatRepository>((ref) {
  return AlamatRepository();
});

/// Daftar alamat pelanggan (urut default-first, max 5).
/// Refresh: `ref.invalidate(alamatsProvider)`.
final alamatsProvider = FutureProvider.autoDispose<AlamatListResult>((ref) {
  return ref.read(alamatRepositoryProvider).getAlamats();
});
