import 'package:flutter/foundation.dart';
import '../api/api_client.dart';
import '../api/endpoints.dart';

/// Kontrol polling fallback — dikontrol admin via Filament (Pengaturan →
/// tab Polling), dibaca app SEKALI saat start dari `GET /v1/app-config`
/// (public, no-auth).
///
/// [enabled]: kill-switch. [intervalSeconds]: SATU angka berlaku untuk
/// SEMUA layar polling di app pelanggan (radar tunggu tawaran, matched/
/// tracking, chat) — bukan per-layar, biar admin cukup atur 1 angka.
///
/// Default fail-open (enabled=true, intervalSeconds=5): kalau fetch gagal
/// (offline saat cold start, endpoint belum ke-deploy, dll), polling
/// fallback tetap aktif dengan interval wajar — jangan sampai kegagalan
/// network membisukan jaring pengaman yang justru dibutuhkan saat
/// network/realtime bermasalah.
///
/// TIDAK live — admin ubah angka baru kebaca sesi berikutnya (app restart).
/// Sengaja: fetch berkala untuk config ini sendiri = nambah polling baru,
/// ironis untuk fitur yang tujuannya kontrol polling.
class PollingConfig {
  PollingConfig._();

  static bool _enabled = true;
  static int _intervalSeconds = 5;

  static bool get enabled => _enabled;
  static Duration get interval => Duration(seconds: _intervalSeconds);

  static Future<void> fetch() async {
    try {
      final dio = ApiClient.createDio();
      final res = await dio.get(ApiEndpoints.appConfig);
      final data = res.data;
      if (data is! Map) return;
      final enabledVal = data['polling_enabled'];
      if (enabledVal is bool) _enabled = enabledVal;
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
