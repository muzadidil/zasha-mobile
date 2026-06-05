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
  /// Response shape (tolerant — backend bisa kirim beberapa variant):
  ///   1. List datar `[...]`
  ///   2. `{ data: [...] }` (flat envelope — original spec)
  ///   3. `{ data: { data: [...], links, meta } }` (Laravel paginated nested)
  ///   4. `{ notifications: [...] }`
  ///   5. `{ data: { notifications: [...] } }`
  ///
  /// Item yang parse-fail individu (mis. shape rusak) di-skip dgn log,
  /// tidak fail seluruh list — supaya 1 item nyeleneh gak nge-block
  /// puluhan notif valid lainnya.
  Future<List<NotifItem>> fetchList({int page = 1}) async {
    try {
      final response = await _dio.get(
        ApiEndpoints.pelangganNotifications,
        queryParameters: page > 1 ? {'page': page} : null,
      );
      final items = _extractItems(response.data);
      final parsed = <NotifItem>[];
      for (final raw in items) {
        if (raw is! Map<String, dynamic>) continue;
        try {
          parsed.add(NotifItem.fromJson(raw));
        } catch (e) {
          // Skip item rusak — log untuk diagnosis tanpa kill seluruh list.
          // ignore: avoid_print
          print('[NotificationRepository] skip parse: $e | raw=$raw');
        }
      }
      return List.unmodifiable(parsed);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat notifikasi.');
    } catch (e) {
      // Catch-all (mis. response.data shape sama sekali tak terduga) —
      // bungkus ke ApiException biar UI dapat pesan jelas, bukan TypeError.
      throw ApiException('Format respons notifikasi tidak dikenali: $e');
    }
  }

  /// Cari list item dari berbagai variant envelope (Laravel paginate vs
  /// flat). Return empty list kalau gak ketemu — bukan throw.
  List<dynamic> _extractItems(dynamic raw) {
    if (raw is List) return raw;
    if (raw is! Map<String, dynamic>) return const [];
    // Cek beberapa key umum berurutan.
    for (final key in const ['data', 'notifications', 'items']) {
      final node = raw[key];
      if (node is List) return node;
      // Nested Laravel paginate: { data: { data: [...], meta } }
      if (node is Map<String, dynamic>) {
        for (final innerKey in const ['data', 'notifications', 'items']) {
          final inner = node[innerKey];
          if (inner is List) return inner;
        }
      }
    }
    return const [];
  }

  /// POST /v1/pelanggan/notifications/{id}/read — id = UUID String.
  Future<void> markRead(String id) async {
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

  /// DELETE /v1/pelanggan/notifications/{id} — id = UUID String.
  /// Hapus satu notifikasi (privacy guard backend: hanya milik user login).
  /// Response: `{ message: "Notifikasi dihapus." }`.
  Future<void> deleteOne(String id) async {
    try {
      await _dio.delete(ApiEndpoints.pelangganNotificationDelete(id));
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menghapus notifikasi.');
    }
  }

  /// DELETE /v1/pelanggan/notifications/read
  /// Hapus semua notifikasi yang sudah dibaca milik user.
  /// Response: `{ message: "...", count: N }`. Return jumlah yg dihapus
  /// supaya UI bisa tampilkan "5 notif dihapus".
  Future<int> deleteAllRead() async {
    try {
      final res = await _dio.delete(
        ApiEndpoints.pelangganNotificationsDeleteRead,
      );
      final raw = res.data;
      if (raw is Map<String, dynamic>) {
        final c = raw['count'];
        if (c is num) return c.toInt();
      }
      return 0;
    } on DioException catch (e) {
      throw _toApiException(
        e,
        fallback: 'Gagal menghapus notifikasi yang sudah dibaca.',
      );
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
