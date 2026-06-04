import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/api_exception.dart';
import '../../../../core/errors/user_friendly_error.dart';
import '../../../../core/realtime/chat_pusher_service.dart';
import '../data/chat_repository.dart';
import '../domain/chat_message.dart';

@immutable
class ChatState {
  final List<ChatMessage> messages;
  final bool loadingInitial;
  final bool sending;
  final String? error;
  final bool realtimeReady;

  const ChatState({
    this.messages = const [],
    this.loadingInitial = false,
    this.sending = false,
    this.error,
    this.realtimeReady = false,
  });

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? loadingInitial,
    bool? sending,
    String? error,
    bool clearError = false,
    bool? realtimeReady,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      loadingInitial: loadingInitial ?? this.loadingInitial,
      sending: sending ?? this.sending,
      error: clearError ? null : (error ?? this.error),
      realtimeReady: realtimeReady ?? this.realtimeReady,
    );
  }
}

/// Notifier per orderId. Konsumsi:
/// - History HTTP saat construct
/// - Pusher subscription (toleran fail — kalau gak available, chat tetap
///   jalan via HTTP, cuma tidak real-time)
/// - POST send dengan optimistic insert + tempId
class ChatNotifier extends StateNotifier<ChatState> {
  ChatNotifier(this._ref, this.orderId) : super(const ChatState()) {
    _bootstrap();
  }

  final Ref _ref;
  final int orderId;

  StreamSubscription<Map<String, dynamic>>? _rtSub;
  int _tempCounter = 0;

  Future<void> _bootstrap() async {
    state = state.copyWith(loadingInitial: true, clearError: true);
    try {
      final page = await _ref
          .read(chatRepositoryProvider)
          .loadHistory(orderId);
      state = state.copyWith(
        messages: page.messages,
        loadingInitial: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(loadingInitial: false, error: e.message);
    } catch (e) {
      state = state.copyWith(
        loadingInitial: false,
        error: userFriendlyError(e),
      );
    }
    // Realtime subscribe — fail silent, chat tetap jalan via HTTP.
    try {
      final stream = await ChatPusherService.instance.subscribeChat(orderId);
      _rtSub = stream.listen(_onBroadcast);
      state = state.copyWith(
        realtimeReady: ChatPusherService.instance.realtimeAvailable,
      );
    } catch (_) {
      // ignore — non-fatal
    }
  }

  void _onBroadcast(Map<String, dynamic> payload) {
    ChatMessage incoming;
    try {
      incoming = ChatMessage.fromJson(payload);
    } catch (_) {
      return;
    }
    if (incoming.id == 0) return;
    // Dedup: kalau sudah ada (mis. pesan pelanggan sendiri yang udah masuk
    // dari POST response), skip. Replace kalau yang lama masih `pending`.
    final list = [...state.messages];
    final existingIdx = list.indexWhere((m) => m.id == incoming.id);
    if (existingIdx >= 0) {
      list[existingIdx] = incoming;
    } else {
      list.add(incoming);
    }
    state = state.copyWith(messages: list);
  }

  Future<void> send(String text) async {
    final body = text.trim();
    if (body.isEmpty || state.sending) return;
    final tempId = 'tmp-${++_tempCounter}-${DateTime.now().microsecondsSinceEpoch}';
    final optimistic = ChatMessage(
      id: 0,
      orderId: orderId,
      sender: ChatSender.pelanggan,
      senderId: 0,
      message: body,
      createdAt: DateTime.now(),
      status: ChatMessageStatus.pending,
      tempId: tempId,
    );
    state = state.copyWith(
      messages: [...state.messages, optimistic],
      sending: true,
      clearError: true,
    );
    try {
      final sent = await _ref
          .read(chatRepositoryProvider)
          .sendMessage(orderId, body);
      // Replace optimistic (tempId match) dgn server response. Kalau
      // broadcast udah arrive duluan dgn id sama, sent.id == incoming.id
      // — replace berdasarkan tempId akan idempoten.
      final list = [...state.messages];
      final idx = list.indexWhere((m) => m.tempId == tempId);
      if (idx >= 0) {
        list[idx] = sent.copyWith(status: ChatMessageStatus.sent);
      } else if (!list.any((m) => m.id == sent.id)) {
        list.add(sent);
      }
      state = state.copyWith(messages: list, sending: false);
    } on ApiException catch (e) {
      _markFailed(tempId);
      state = state.copyWith(sending: false, error: e.message);
    } catch (e) {
      _markFailed(tempId);
      state = state.copyWith(sending: false, error: userFriendlyError(e));
    }
  }

  void _markFailed(String tempId) {
    final list = [...state.messages];
    final idx = list.indexWhere((m) => m.tempId == tempId);
    if (idx >= 0) {
      list[idx] = list[idx].copyWith(status: ChatMessageStatus.failed);
      state = state.copyWith(messages: list);
    }
  }

  /// Re-send pesan yang status=failed.
  Future<void> retry(String tempId) async {
    final msg = state.messages.firstWhere(
      (m) => m.tempId == tempId,
      orElse: () => const ChatMessage(
        id: -1, orderId: 0, sender: ChatSender.unknown,
        senderId: 0, message: '',
      ),
    );
    if (msg.id == -1) return;
    // Hapus yang failed, send ulang (akan bikin tempId baru).
    final list = state.messages.where((m) => m.tempId != tempId).toList();
    state = state.copyWith(messages: list, clearError: true);
    await send(msg.message);
  }

  void clearError() {
    if (state.error != null) {
      state = state.copyWith(clearError: true);
    }
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    ChatPusherService.instance.unsubscribeChat(orderId);
    super.dispose();
  }
}

/// Family per orderId. autoDispose supaya pas user keluar chat → unsubscribe
/// channel + free resource. Buka ulang chat untuk order sama → state baru
/// (refetch history dari HTTP — broadcast event yang ke-skip selama gak
/// listen tetap kena via reconciliation HTTP).
final chatNotifierProvider = StateNotifierProvider.autoDispose
    .family<ChatNotifier, ChatState, int>((ref, orderId) {
  return ChatNotifier(ref, orderId);
});
