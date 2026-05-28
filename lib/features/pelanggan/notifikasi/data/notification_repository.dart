import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';
import '../domain/notification.dart';

/// Client untuk endpoint notifikasi pelanggan.
///
/// Pola sama dengan KategoriRepository/HomeStatsRepository (Dio dari
/// api_client + Riverpod Provider). Token Sanctum auto-attach via
/// interceptor api_client.
class NotificationRepository {
  final Dio _dio = ApiClient.createDio();

  /// GET /v1/pelanggan/notifications?page={page}
  /// Response shape: { data: [NotifItem...], pagination?: {...} } atau langsung
  /// list. Parsing defensif supaya tahan terhadap variasi minor.
  Future<List<NotifItem>> fetchList({int page = 1}) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.pelangganNotifications,
        queryParameters: page > 1 ? {'page': page} : null,
      );
      final raw = response.data;
      final List items;
      if (raw is List) {
        items = raw;
      } else if (raw is Map<String, dynamic>) {
        final dataNode = raw['data'];
        items = dataNode is List ? dataNode : const [];
      } else {
        items = const [];
      }
      return items
          .whereType<Map<String, dynamic>>()
          .map(NotifItem.fromJson)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat notifikasi.');
    }
  }

  /// POST /v1/pelanggan/notifications/{id}/read
  Future<void> markRead(int id) async {
    try {
      await _dio.post(ApiEndpoints.pelangganNotificationMarkRead(id));
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menandai notifikasi.');
    }
  }

  /// POST /v1/pelanggan/notifications/read-all
  Future<void> markAllRead() async {
    try {
      await _dio.post(ApiEndpoints.pelangganNotificationsReadAll);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menandai semua notifikasi.');
    }
  }

  /// GET /v1/pelanggan/notifications/unread-count → { count: N }
  Future<int> fetchUnreadCount() async {
    try {
      final response = await _dio.get(
        ApiEndpoints.pelangganNotificationsUnreadCount,
      );
      final raw = response.data;
      if (raw is Map<String, dynamic>) {
        final count = raw['count'];
        if (count is num) return count.toInt();
      }
      return 0;
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat unread count.');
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

final notificationsRepositoryProvider = Provider<NotificationRepository>((ref) {
  return NotificationRepository();
});

/// List notifikasi page 1 (20 item terbaru). Pull-to-refresh pakai
/// `ref.invalidate(notificationsListProvider)`. AutoDispose supaya pas
/// user keluar dari layar, state bisa di-drop.
final notificationsListProvider =
    FutureProvider.autoDispose<List<NotifItem>>((ref) {
  return ref.read(notificationsRepositoryProvider).fetchList();
});

/// Counter unread untuk bell badge di header home. Invalidate setelah
/// markRead / markAllRead supaya badge cepat update.
final unreadCountProvider = FutureProvider.autoDispose<int>((ref) {
  return ref.read(notificationsRepositoryProvider).fetchUnreadCount();
});
