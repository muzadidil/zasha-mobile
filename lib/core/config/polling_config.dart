import 'package:flutter/foundation.dart';
import '../api/api_client.dart';
import '../api/endpoints.dart';

/// Kill-switch polling fallback — dikontrol admin via Filament
/// (Pengaturan → tab Polling), dibaca app SEKALI saat start dari
/// `GET /v1/app-config` (public, no-auth).
///
/// Default TRUE (fail-open): kalau fetch gagal (offline saat cold start,
/// endpoint belum ke-deploy, dll), polling fallback tetap aktif — jangan
/// sampai kegagalan network membisukan jaring pengaman yang justru
/// dibutuhkan saat network/realtime bermasalah.
///
/// TIDAK live — admin matikan toggle baru kebaca sesi berikutnya (app
/// restart). Sengaja: fetch berkala untuk config ini sendiri = nambah
/// polling baru, ironis untuk fitur yang tujuannya kontrol polling.
class PollingConfig {
  PollingConfig._();

  static bool _enabled = true;

  static bool get enabled => _enabled;

  static Future<void> fetch() async {
    try {
      final dio = ApiClient.createDio();
      final res = await dio.get(ApiEndpoints.appConfig);
      final val = res.data is Map ? res.data['polling_enabled'] : null;
      if (val is bool) _enabled = val;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PollingConfig] fetch gagal, default enabled=true: $e');
      }
      // fail-open — _enabled tetap true.
    }
  }
}
