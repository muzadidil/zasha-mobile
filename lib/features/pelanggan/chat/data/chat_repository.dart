import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';
import '../domain/chat_message.dart';

/// Hasil GET /v1/chat/{order}/history — Laravel paginated.
///
/// Backend orderByDesc('created_at') sehingga `messages` di response = paling
/// baru duluan. Repository reverse-kan biar urutan natural chat (lama → baru,
/// scroll ke bawah = pesan paling baru). `hasMore` derive dari pagination
/// current_page vs last_page untuk infinite scroll ke atas nanti.
class ChatHistoryPage {
  final List<ChatMessage> messages;
  final int currentPage;
  final int lastPage;
  final bool hasMore;

  const ChatHistoryPage({
    required this.messages,
    required this.currentPage,
    required this.lastPage,
    required this.hasMore,
  });
}

class ChatRepository {
  final Dio _dio = ApiClient.createDio();

  /// Load history per order. Default page=1. Response Laravel paginated:
  /// `{ data: { data: [...], current_page, last_page, ... } }`.
  Future<ChatHistoryPage> loadHistory(int orderId, {int page = 1}) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.chatHistory(orderId),
        queryParameters: page > 1 ? {'page': page} : null,
      );
      final body = res.data as Map<String, dynamic>;
      final paginator = body['data'] as Map<String, dynamic>? ?? const {};
      final list = (paginator['data'] as List? ?? const []);
      final messages = list
          .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
          .toList(growable: false);
      // Backend orderByDesc → reverse jadi urutan kronologis (lama → baru).
      final reversed = messages.reversed.toList(growable: false);
      final cp = (paginator['current_page'] as num?)?.toInt() ?? 1;
      final lp = (paginator['last_page'] as num?)?.toInt() ?? 1;
      return ChatHistoryPage(
        messages: reversed,
        currentPage: cp,
        lastPage: lp,
        hasMore: cp < lp,
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat riwayat chat.');
    }
  }

  /// Mark all unread incoming messages as read.
  /// Response: `{ data: { marked_ids: [int, ...] } }`. List ID pesan yang
  /// baru saja di-mark read (yang sebelumnya read_at=null). Empty list =
  /// gak ada pesan unread, sukses no-op.
  ///
  /// Backend juga broadcast event `chat.read` ke channel sehingga sisi lawan
  /// (mitra) langsung dapat update ceklist biru. Listener `chat.read` di
  /// pelanggan tetap dipasang untuk konsistensi self-read sync (mis. pas
  /// pelanggan buka chat di tab Chrome lain).
  Future<List<int>> markRead(int orderId) async {
    try {
      final res = await _dio.post(
        ApiEndpoints.chatMarkRead(orderId),
      );
      final body = res.data as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final raw = data['marked_ids'] as List? ?? const [];
      return raw
          .map((v) => (v as num).toInt())
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menandai pesan dibaca.');
    }
  }

  /// Kirim pesan. Response: `{ data: {...}, message: "..." }`. Catatan
  /// backend: response HTTP TIDAK include `sender_nama` (cuma di broadcast).
  Future<ChatMessage> sendMessage(int orderId, String message) async {
    try {
      final res = await _dio.post(
        ApiEndpoints.chatSend(orderId),
        data: {'message': message},
      );
      final body = res.data as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      return ChatMessage.fromJson(data);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal mengirim pesan.');
    }
  }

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

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository();
});
