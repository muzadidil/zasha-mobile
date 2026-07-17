import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/polling_config.dart';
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

  StreamSubscription<ChatRealtimeEvent>? _rtSub;
  int _tempCounter = 0;

  // Static instance — 1 player reusable se-aplikasi. AudioPlayer punya
  // overhead allocate native resource (AudioFocus, MediaPlayer instance);
  // bikin baru tiap pesan boros + sering ngebug di Android (max-instance
  // exceeded). PLAYER_ID="chat-notif" supaya gampang debug di log.
  // ReleaseMode.stop = auto-stop di akhir, posisi reset tiap play.
  static final AudioPlayer _notifPlayer = AudioPlayer(playerId: 'chat-notif')
    ..setReleaseMode(ReleaseMode.stop);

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
    // Polling fallback — Pusher Cloud bisa gagal connect (network/quota/
    // config) dan fail-nya silent. Tanpa fallback, pesan masuk & ceklist
    // read TIDAK PERNAH update sampai chat dibuka ulang. Pusher tetap
    // jalur utama (instan); polling jaring pengaman (interval dari
    // PollingConfig — admin atur via Filament).
    _pollTimer = Timer.periodic(
      PollingConfig.interval,
      (_) => _pollHistory(),
    );
    // Mark-read incoming messages — fail silent (chat tetap jalan tanpa
    // ceklist). Backend juga broadcast `chat.read` ke channel sehingga
    // sisi lawan (mitra) langsung dapat update ceklist biru. Listener
    // `chat.read` di pelanggan dipasang juga untuk self-sync (mis. open
    // chat di tab Chrome lain).
    _markReadOnOpen();
  }

  Timer? _pollTimer;
  bool _pollBusy = false;

  /// Refetch riwayat + merge diam-diam. Server = source of truth untuk
  /// pesan confirmed (id>0, termasuk readAt utk ceklist); pesan lokal
  /// optimistic (id==0, pending/failed) dipertahankan di ekor list.
  Future<void> _pollHistory() async {
    if (!PollingConfig.chatEnabled) return;
    if (_pollBusy || state.loadingInitial || state.sending) return;
    _pollBusy = true;
    try {
      final page =
          await _ref.read(chatRepositoryProvider).loadHistory(orderId);
      if (!mounted) return;
      _mergeServerMessages(page.messages);
    } catch (_) {
      // silent — poll berikutnya coba lagi.
    } finally {
      _pollBusy = false;
    }
  }

  void _mergeServerMessages(List<ChatMessage> server) {
    final local = state.messages;
    final localIds = local.where((m) => m.id > 0).map((m) => m.id).toSet();
    final pendingLocal =
        local.where((m) => m.id == 0).toList(growable: false);

    // Pesan BARU dari lawan (mitra) yang belum ada di state?
    final hasNewFromLawan = server.any(
      (m) =>
          m.id > 0 &&
          !localIds.contains(m.id) &&
          m.sender == ChatSender.mitra,
    );

    // Deteksi perubahan murah: jumlah pesan confirmed beda, pesan baru,
    // atau readAt berubah (ceklist abu → biru).
    var changed =
        hasNewFromLawan || server.length != localIds.length;
    if (!changed) {
      final serverById = {for (final m in server) m.id: m};
      for (final m in local) {
        if (m.id <= 0) continue;
        final s = serverById[m.id];
        if (s == null || (s.readAt != null) != (m.readAt != null)) {
          changed = true;
          break;
        }
      }
    }
    if (!changed) return;

    state = state.copyWith(messages: [...server, ...pendingLocal]);

    if (hasNewFromLawan) {
      _markReadOnOpen();
      _playNotifSound();
    }
  }

  Future<void> _markReadOnOpen() async {
    try {
      final ids = await _ref
          .read(chatRepositoryProvider)
          .markRead(orderId);
      if (ids.isEmpty) return;
      // Optimistic self-update — backend belum tentu broadcast ke channel
      // pelanggan sendiri (sumber pembaca = pelanggan), jadi apply lokal.
      _applyReadIds(ids);
    } catch (_) {
      // ignore — ceklist tetap abu/null, tidak fatal.
    }
  }

  void _onBroadcast(ChatRealtimeEvent event) {
    switch (event) {
      case ChatMessageSentEvent(:final payload):
        _onMessageSent(payload);
      case ChatReadReceiptEvent(:final ids):
        _applyReadIds(ids);
    }
  }

  void _onMessageSent(Map<String, dynamic> payload) {
    // Hard guards — defense terhadap event yang salah route ke handler ini
    // (mis. backend rebroadcast chat.read dgn nama event chat.message.sent,
    // atau SDK prefix-match). Tanpa guard, payload chat.read
    // `{order_id, ids, reader_type}` bisa lolos jadi pesan kosong → bubble
    // kosong + auto-markRead → loop tak terhingga.
    //
    // Bentuk valid chat.message.sent: ada `message` (string non-empty)
    // DAN `sender_type` ∈ {'pelanggan','mitra'}. Kalau salah satu missing,
    // ini bukan pesan — drop.
    final rawMessage = payload['message'];
    if (rawMessage is! String || rawMessage.isEmpty) return;
    final rawSender = payload['sender_type'];
    if (rawSender != 'pelanggan' && rawSender != 'mitra') return;

    ChatMessage incoming;
    try {
      incoming = ChatMessage.fromJson(payload);
    } catch (_) {
      return;
    }
    if (incoming.id == 0) return;

    // Dedup berlapis. `isNew` gate: cuma true kalau pesan benar-benar belum
    // ada di state — supaya `_markReadOnOpen()` gak ke-trigger oleh replace
    // (idempotent re-delivery atau echo broadcast pesan sendiri).
    final list = [...state.messages];
    bool isNew = false;

    final existingIdx = list.indexWhere((m) => m.id == incoming.id);
    if (existingIdx >= 0) {
      // Layer 1: id-match → replace (idempotent re-delivery dari SDK).
      list[existingIdx] = incoming;
    } else {
      // Layer 2: optimistic-pending echo match. Pas pelanggan kirim pesan,
      // optimistic insert dgn id=0 status=pending. Broadcast `chat.message.sent`
      // echo balik DENGAN id valid — tanpa layer ini, optimistic + echo
      // jadi 2 bubble (DOUBLE bug). Hanya berlaku untuk sender=pelanggan
      // (echo pesan sendiri), bukan dari mitra.
      int pendingIdx = -1;
      if (incoming.sender == ChatSender.pelanggan) {
        pendingIdx = list.indexWhere(
          (m) =>
              m.id == 0 &&
              m.status == ChatMessageStatus.pending &&
              m.message == incoming.message,
        );
      }
      if (pendingIdx >= 0) {
        list[pendingIdx] = incoming;
      } else {
        // Layer 3: benar-benar pesan baru → append.
        list.add(incoming);
        isNew = true;
      }
    }
    state = state.copyWith(messages: list);

    // Auto-mark-read gate ketat: HANYA saat pesan beneran baru (isNew) +
    // dari mitra (lawan). Tanpa isNew, replace dari mitra (mis. server
    // re-deliver via reconnect) akan trigger markRead → loop. Tanpa
    // sender==mitra, pesan sendiri yang append (corner case) trigger
    // markRead → boros request.
    if (isNew && incoming.sender == ChatSender.mitra) {
      _markReadOnOpen();
      _playNotifSound();
    }
  }

  /// Play notif.mp3 untuk pesan masuk dari mitra. Fire-and-forget — gak
  /// await supaya UI gak ke-block kalau audio system lemot. Try-catch
  /// silent: kalau player gagal (file missing / audio focus rebut / device
  /// muted dgn permission denied), chat tetap jalan, cuma gak ada bunyi.
  void _playNotifSound() {
    () async {
      try {
        await _notifPlayer.stop();
        await _notifPlayer.play(AssetSource('sounds/notif.mp3'));
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[ChatNotifier] notif sound gagal: $e');
        }
      }
    }();
  }

  /// Set `readAt = now()` untuk semua pesan dgn id ∈ ids. Pesan yang sudah
  /// punya readAt non-null di-skip (idempotent). Identity pakai id, bukan
  /// tempId — read-receipt cuma berlaku untuk pesan yang sudah confirmed di
  /// server.
  void _applyReadIds(List<int> ids) {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final now = DateTime.now();
    var mutated = false;
    final list = <ChatMessage>[];
    for (final m in state.messages) {
      if (idSet.contains(m.id) && m.readAt == null) {
        list.add(m.copyWith(readAt: now));
        mutated = true;
      } else {
        list.add(m);
      }
    }
    if (mutated) {
      state = state.copyWith(messages: list);
    }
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
    _pollTimer?.cancel();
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
