import 'dart:convert';

import 'package:dart_pusher_channels/dart_pusher_channels.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../storage/auth_storage.dart';

/// Custom authorizer untuk private channel — dipakai dual:
/// 1. PusherService (Reverb) → endpoint `/broadcasting/auth`
/// 2. ChatPusherService (Pusher Cloud) → endpoint `/chat/broadcasting/auth`
///
/// POST ke endpoint configurable dgn Bearer Sanctum (auto via Dio
/// interceptor) + body form-encoded `{socket_id, channel_name}` — canonical
/// Pusher auth shape. Backend balikin `{"auth":"key:signature"}` → bungkus
/// jadi `PrivateChannelAuthorizationData(authKey: auth)`.
///
/// Kenapa custom (bukan built-in `EndpointAuthorizableChannelTokenAuthorization
/// Delegate.forPrivateChannel`): built-in cuma terima headers STATIS di init,
/// padahal Sanctum token bisa rotate. Custom delegate baca token segar tiap
/// auth call lewat `AuthStorage.getToken()`.
class ZashaPrivateAuthDelegate
    implements EndpointAuthorizableChannelAuthorizationDelegate<
        PrivateChannelAuthorizationData> {
  /// Path relatif ke ApiClient base URL. Mis. `/broadcasting/auth` atau
  /// `/chat/broadcasting/auth`.
  final String endpointPath;

  /// Label log untuk distinguish dua client di console (mis. "reverb" / "chat").
  final String label;

  const ZashaPrivateAuthDelegate({
    required this.endpointPath,
    required this.label,
  });

  @override
  EndpointAuthFailedCallback? get onAuthFailed => (exception, trace) {
        if (kDebugMode) {
          debugPrint(
              '[$label] private-channel auth failed: $exception');
        }
      };

  @override
  Future<PrivateChannelAuthorizationData> authorizationData(
    String socketId,
    String channelName,
  ) async {
    final token = await AuthStorage.getToken();
    if (token == null || token.isEmpty) {
      throw StateError('[$label] No auth token for $channelName');
    }
    final dio = ApiClient.createDio();
    final resp = await dio.post<dynamic>(
      endpointPath,
      data: {
        'socket_id': socketId,
        'channel_name': channelName,
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
      ),
    );
    final body = resp.data;
    Map<String, dynamic>? decoded;
    if (body is Map) {
      decoded = Map<String, dynamic>.from(body);
    } else if (body is String) {
      try {
        final parsed = jsonDecode(body);
        if (parsed is Map) decoded = Map<String, dynamic>.from(parsed);
      } catch (_) {}
    }
    final auth = decoded?['auth'];
    if (auth is! String || auth.isEmpty) {
      throw StateError(
        '[$label] Invalid auth response shape for $channelName: '
        '${body.runtimeType}, keys=${decoded?.keys.toList()}',
      );
    }
    return PrivateChannelAuthorizationData(authKey: auth);
  }
}
