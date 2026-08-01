import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/endpoints.dart';
import '../config/app_config.dart';
import '../storage/auth_storage.dart';

/// RtdbAuthService — jembatan Sanctum → Firebase custom token (RTDB).
///
/// Sanctum (bearer token biasa) tetap SATU-SATUNYA auth "asli" app ini —
/// login/logout, semua REST call, tidak berubah sama sekali. Firebase Auth
/// di sini cuma dipakai supaya client boleh baca Realtime Database LANGSUNG
/// (alasan RTDB dipakai: realtime tanpa polling) tanpa membuka database ke
/// publik — server (FirebaseAuthController) menerbitkan custom token yang
/// mengikat identitas Sanctum yang sudah tervalidasi ke sebuah Firebase uid,
/// security rules (database.rules.json di backend) yang menegakkan siapa
/// boleh baca node apa.
///
/// Pola singleton sama seperti FcmService.instance — init sekali, dipanggil
/// ulang di titik yang sama (login/register/app start), idempotent.
///
/// Fail-soft PENUH, sama seperti seluruh layer Firebase di project ini:
/// kalau gagal (RTDB belum aktif di backend, network, dsb), silent — fitur
/// yang baca RTDB nanti tinggal fallback ke Pusher/REST yang sudah ada,
/// tidak ada satu pun request pelanggan yang boleh gagal gara-gara ini.
class RtdbAuthService {
  RtdbAuthService._();
  static final RtdbAuthService instance = RtdbAuthService._();

  Timer? _refreshTimer;
  bool _signingIn = false;

  /// True kalau client sedang punya sesi Firebase Auth aktif — dipakai
  /// screen yang mau baca RTDB untuk skip kalau belum siap (fallback ke
  /// jalur lama) alih-alih menunggu/nge-block.
  bool get isSignedIn => FirebaseAuth.instance.currentUser != null;

  /// Login/refresh custom token lalu signInWithCustomToken. Idempotent —
  /// aman dipanggil berkali-kali (dari login/register flow, app start kalau
  /// token tersimpan, atau retry manual). Guard `_signingIn` mencegah dua
  /// panggilan konkuren nembak endpoint token dua kali (mis. login()
  /// dipanggil lagi sebelum call pertama selesai).
  Future<void> signIn() async {
    if (_signingIn) return;
    _signingIn = true;
    try {
      final authToken = await AuthStorage.getToken();
      if (authToken == null || authToken.isEmpty) {
        if (kDebugMode) {
          debugPrint('[RtdbAuthService] signIn skip: belum login Sanctum');
        }
        return;
      }

      final dio = ApiClient.createDio();
      final resp = await dio.get(ApiEndpoints.pelangganFirebaseToken);
      final data = resp.data is Map ? resp.data['data'] : null;
      final firebaseToken = data is Map ? data['firebase_token'] as String? : null;
      final expiresInSeconds =
          data is Map ? (data['expires_in_seconds'] as num?)?.toInt() : null;

      if (firebaseToken == null || firebaseToken.isEmpty) {
        if (kDebugMode) {
          debugPrint('[RtdbAuthService] signIn gagal: response shape tidak sesuai');
        }
        return;
      }

      await FirebaseAuth.instance.signInWithCustomToken(firebaseToken);

      if (kDebugMode) {
        debugPrint('[RtdbAuthService] signed in, uid=${data['uid']}');
      }

      _scheduleRefresh(expiresInSeconds ?? (55 * 60));
    } catch (e) {
      // 503 = layer RTDB belum aktif di backend — bukan error, cuma berarti
      // fitur realtime belum nyala. Kasus lain (network/5xx) juga silent,
      // sama seperti seluruh layer Firebase di project ini.
      if (kDebugMode) {
        debugPrint('[RtdbAuthService] signIn gagal (silent, fallback ke jalur lama): $e');
      }
    } finally {
      _signingIn = false;
    }
  }

  /// Jadwalkan refresh SEBELUM custom token Firebase kedaluwarsa (maks 1 jam,
  /// tidak bisa diperpanjang di sisi Firebase — client harus re-hit endpoint
  /// token). Buffer 5 menit dari expiry supaya tidak mepet.
  void _scheduleRefresh(int expiresInSeconds) {
    _refreshTimer?.cancel();
    final delay = Duration(seconds: (expiresInSeconds - 300).clamp(60, expiresInSeconds));
    _refreshTimer = Timer(delay, () {
      unawaited(signIn());
    });
  }

  /// Dipanggil di logout — SEBELUM AuthStorage.clear() (sama alasan dengan
  /// FcmService.deleteServerToken: setelah clear, endpoint token 401).
  /// Firebase signOut lokal saja, tidak ada API call ke backend untuk ini
  /// (custom token tidak bisa di-revoke manual, cukup expire alami / client
  /// stop refresh).
  Future<void> signOut() async {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    try {
      await FirebaseAuth.instance.signOut();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[RtdbAuthService] signOut gagal (silent): $e');
      }
    }
  }

  /// Referensi Database — WAJIB pakai `instanceFor(databaseURL:)`, BUKAN
  /// `FirebaseDatabase.instance` polos. Region kita asia-southeast1 (bukan
  /// us-central1 default Firebase), dan google-services.json project ini
  /// tidak menyertakan `database_url` (awalnya cuma dikonfigurasi untuk
  /// FCM) — instance default akan gagal resolve host tanpa parameter ini.
  FirebaseDatabase get database => FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: AppConfig.firebaseDatabaseUrl,
      );
}
