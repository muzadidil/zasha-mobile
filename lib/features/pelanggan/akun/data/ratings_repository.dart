import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';

/// Stats agregat — rata-rata bintang + total review yang diterima pelanggan.
class RatingStats {
  final double avg;
  final int total;
  const RatingStats({required this.avg, required this.total});

  factory RatingStats.fromJson(Map<String, dynamic> json) {
    return RatingStats(
      avg: _toDouble(json['rating_avg']),
      total: _toInt(json['total_rating']),
    );
  }
}

// ── Tolerant casts (shared) ─────────────────────────────────────────────
// Backend Laravel sering serialize DECIMAL column ke String untuk preserve
// precision (mis. rating_avg = "4.8333" bukan 4.8333). Cast langsung
// `as num?` throw TypeError. Helper ini terima num, String, atau null.

double _toDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

int _toInt(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.toInt() ?? 0;
  return 0;
}

/// Satu rating yang diterima pelanggan (from mitra).
///
/// Catatan: backend saat ini belum kirim nama mitra (cuma `from_type` =
/// 'zasha'). UI tampilkan generic "Mitra Zasha" sampai backend tambah field.
class ReceivedRating {
  final int id;
  final String? orderUuid;
  final String? kategori;
  final int bintang;
  final String? komentar;
  final DateTime? createdAt;

  const ReceivedRating({
    required this.id,
    this.orderUuid,
    this.kategori,
    required this.bintang,
    this.komentar,
    this.createdAt,
  });

  factory ReceivedRating.fromJson(Map<String, dynamic> json) {
    return ReceivedRating(
      id: _toInt(json['id']),
      orderUuid: json['order_uuid'] is String
          ? json['order_uuid'] as String
          : null,
      kategori: json['kategori'] is String ? json['kategori'] as String : null,
      bintang: _toInt(json['bintang']),
      komentar: json['komentar'] is String ? json['komentar'] as String : null,
      createdAt: _parseDate(json['created_at']),
    );
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }
}

/// Bundle hasil GET /v1/pelanggan/ratings — stats + list.
class ReceivedRatingsPage {
  final RatingStats stats;
  final List<ReceivedRating> ratings;
  final int currentPage;
  final int lastPage;
  final int total;

  const ReceivedRatingsPage({
    required this.stats,
    required this.ratings,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });
}

class RatingsRepository {
  final Dio _dio = ApiClient.createDio();

  Future<ReceivedRatingsPage> fetchPelangganRatings({int page = 1}) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.pelangganRatings,
        queryParameters: page > 1 ? {'page': page} : null,
      );
      final data = res.data as Map<String, dynamic>;
      final statsJson =
          (data['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
      final ratingsJson = (data['ratings'] as List? ?? const []);
      final pagJson =
          (data['pagination'] as Map?)?.cast<String, dynamic>() ?? const {};
      final parsed = <ReceivedRating>[];
      for (final raw in ratingsJson) {
        if (raw is! Map<String, dynamic>) continue;
        try {
          parsed.add(ReceivedRating.fromJson(raw));
        } catch (_) {
          // Skip row rusak — jangan kill seluruh list cuma karena 1 item nyeleneh.
        }
      }
      return ReceivedRatingsPage(
        stats: RatingStats.fromJson(statsJson),
        ratings: List.unmodifiable(parsed),
        currentPage: _toInt(pagJson['current_page']) == 0
            ? 1
            : _toInt(pagJson['current_page']),
        lastPage: _toInt(pagJson['last_page']) == 0
            ? 1
            : _toInt(pagJson['last_page']),
        total: _toInt(pagJson['total']),
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat rating kamu.');
    } catch (e) {
      // Catch-all (mis. response shape sama sekali tak terduga) → bungkus
      // jadi ApiException biar UI dapet pesan jelas, bukan TypeError raw.
      throw ApiException('Format respons rating tidak dikenali: $e');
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

final ratingsRepositoryProvider = Provider<RatingsRepository>((ref) {
  return RatingsRepository();
});

/// Page 1 rating yg diterima pelanggan. Pull-to-refresh: invalidate provider.
final pelangganRatingsProvider =
    FutureProvider.autoDispose<ReceivedRatingsPage>((ref) {
  return ref.read(ratingsRepositoryProvider).fetchPelangganRatings();
});
