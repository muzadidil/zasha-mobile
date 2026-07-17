import 'package:flutter/foundation.dart';
import '../api/api_client.dart';
import '../api/endpoints.dart';

/// Kontrol polling fallback — dikontrol admin via Filament (Pengaturan →
/// tab Polling), dibaca app SEKALI saat start dari `GET /v1/app-config`
/// (public, no-auth).
///
/// Toggle terpisah per layar ([radarEnabled], [matchedEnabled],
/// [chatEnabled]) — masing-masing jaring pengaman untuk channel Pusher
/// tertentu (lihat SettingSeeder backend untuk detail channel/event).
/// [interval] SATU angka berlaku untuk ketiga layar (jeda-nya, bukan
/// on/off-nya — granular ada di toggle).
///
/// Default fail-open (semua enabled=true, interval=5s): kalau fetch gagal
/// (offline saat cold start, endpoint belum ke-deploy, dll), polling
/// fallback tetap aktif — jangan sampai kegagalan network membisukan
/// jaring pengaman yang justru dibutuhkan saat network/realtime bermasalah.
///
/// TIDAK live — admin ubah nilai baru kebaca sesi berikutnya (app restart).
/// Sengaja: fetch berkala untuk config ini sendiri = nambah polling baru,
/// ironis untuk fitur yang tujuannya kontrol polling.
class PollingConfig {
  PollingConfig._();

  static bool _radarEnabled = true;
  static bool _matchedEnabled = true;
  static bool _chatEnabled = true;
  static int _intervalSeconds = 5;

  static bool get radarEnabled => _radarEnabled;
  static bool get matchedEnabled => _matchedEnabled;
  static bool get chatEnabled => _chatEnabled;
  static Duration get interval => Duration(seconds: _intervalSeconds);

  static Future<void> fetch() async {
    try {
      final dio = ApiClient.createDio();
      final res = await dio.get(ApiEndpoints.appConfig);
      final data = res.data;
      if (data is! Map) return;

      final radarVal = data['polling_radar_enabled'];
      if (radarVal is bool) _radarEnabled = radarVal;
      final matchedVal = data['polling_matched_enabled'];
      if (matchedVal is bool) _matchedEnabled = matchedVal;
      final chatVal = data['polling_chat_pelanggan_enabled'];
      if (chatVal is bool) _chatEnabled = chatVal;

      final intervalVal = data['polling_pelanggan_interval_seconds'];
      if (intervalVal is num && intervalVal >= 1) {
        _intervalSeconds = intervalVal.toInt();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PollingConfig] fetch gagal, pakai default: $e');
      }
      // fail-open — nilai tetap default.
    }
  }
}
