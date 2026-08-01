import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/errors/api_exception.dart';
import '../../core/notif/fcm_service.dart';
import '../../core/realtime/rtdb_auth_service.dart';
import '../../core/storage/auth_storage.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/domain/auth_models.dart';
import '../../features/pelanggan/akun/profile_provider.dart';

class AuthState {
  final bool isLoading;
  final UserData? user;
  final String? error;
  // Errors per-field (key = nama field backend, mis. 'hp', 'nama', 'password'
  // → list pesan). Diisi pas 422 dari Laravel validator. Layar register/
  // login bisa nampilin error inline di samping field-nya.
  final Map<String, List<String>>? fieldErrors;

  const AuthState({
    this.isLoading = false,
    this.user,
    this.error,
    this.fieldErrors,
  });

  AuthState copyWith({
    bool? isLoading,
    UserData? user,
    String? error,
    Map<String, List<String>>? fieldErrors,
    bool clearError = false,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      user: user ?? this.user,
      error: clearError ? null : (error ?? this.error),
      fieldErrors: clearError ? null : (fieldErrors ?? this.fieldErrors),
    );
  }
}

// Parse errors map dari ApiException.data (Laravel 422 shape:
// { field: [msg1, msg2], ... }). Defensive cast karena value bisa
// dynamic dari Dio.
Map<String, List<String>>? _parseFieldErrors(dynamic data) {
  if (data is! Map) return null;
  final out = <String, List<String>>{};
  for (final entry in data.entries) {
    final key = entry.key?.toString();
    final value = entry.value;
    if (key == null) continue;
    if (value is List) {
      out[key] = value.map((e) => e.toString()).toList();
    } else if (value is String) {
      out[key] = [value];
    }
  }
  return out.isEmpty ? null : out;
}

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthRepository _repo;
  final Ref _ref;

  AuthNotifier(this._ref, this._repo) : super(const AuthState());

  Future<bool> login({required String hp, required String password}) async {
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final response = await _repo.loginPelanggan(hp: hp, password: password);

      await AuthStorage.saveToken(response.token);
      await AuthStorage.saveUserRole('pelanggan');

      state = state.copyWith(isLoading: false, user: response.user);
      // Sync FCM token ke backend SETELAH bearer Sanctum tersimpan (Dio
      // interceptor baca dari AuthStorage). Fire-and-forget — UI gak nunggu.
      unawaited(FcmService.instance.syncTokenToBackend());
      // Sign-in RTDB — sama alasan dgn FCM sync di atas (butuh bearer
      // Sanctum tersimpan dulu, endpoint /firebase/token pakai itu).
      unawaited(RtdbAuthService.instance.signIn());
      return true;
    } catch (e) {
      // Pesan bersih dari ApiException.message ("Nomor HP atau password
      // salah") — bukan toString-nya yang tampil "ApiException(401): ...".
      state = state.copyWith(
        isLoading: false,
        error: e is ApiException
            ? e.message
            : 'Terjadi kesalahan, coba lagi.',
        fieldErrors: e is ApiException ? _parseFieldErrors(e.data) : null,
      );
      return false;
    }
  }

  Future<bool> register({
    required String nama,
    required String hp,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final response = await _repo.registerPelanggan(
        nama: nama,
        hp: hp,
        password: password,
      );

      await AuthStorage.saveToken(response.token);
      await AuthStorage.saveUserRole('pelanggan');

      state = state.copyWith(isLoading: false, user: response.user);
      // Sync FCM token — sama alasan dgn login (lihat komen di sana).
      unawaited(FcmService.instance.syncTokenToBackend());
      unawaited(RtdbAuthService.instance.signIn());
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e is ApiException
            ? e.message
            : 'Terjadi kesalahan, coba lagi.',
        fieldErrors: e is ApiException ? _parseFieldErrors(e.data) : null,
      );
      return false;
    }
  }

  Future<void> logout() async {
    // Hapus FCM token di backend DULU — bearer Sanctum masih valid di
    // AuthStorage, Dio interceptor masih nempelin. Kalau urutan dibalik
    // (clear dulu), DELETE return 401 dan token nyangkut di DB → notif
    // bisa jatuh ke device user yang udah logout.
    await FcmService.instance.deleteServerToken();
    // RTDB signOut boleh SETELAH clear (tidak butuh Sanctum, cuma Firebase
    // Auth lokal) — tapi dipanggil di sini juga supaya sesi Firebase tidak
    // nyangkut hidup lebih lama dari sesi Sanctum-nya.
    await RtdbAuthService.instance.signOut();
    await _repo.logout();
    await AuthStorage.clear();
    state = const AuthState();
    // ProfileProvider in-memory orphan kalau nyangkut — buang juga supaya
    // login berikutnya gak inherit namaOverride / avatarPath dari user lama.
    _ref.invalidate(profileProvider);
  }

  /// Bersih-bersih LOKAL saat sesi berakhir (backend balas 401 — token
  /// kedaluwarsa/di-revoke). BEDA dari [logout]: tidak memanggil API apa pun
  /// (token sudah mati; DELETE fcm-token / POST logout pasti 401 lagi).
  /// Dipanggil dari SessionExpiry handler di app.dart.
  Future<void> sessionExpired() async {
    await AuthStorage.clear();
    // Sama seperti logout(): tidak boleh ada sesi Firebase Auth nyangkut
    // hidup setelah Sanctum mati. signOut() sendiri no-op kalau memang
    // belum pernah sign-in.
    unawaited(RtdbAuthService.instance.signOut());
    state = const AuthState(error: 'Sesi kamu berakhir. Silakan login ulang.');
    _ref.invalidate(profileProvider);
  }

  Future<bool> checkAuth() async {
    final token = await AuthStorage.getToken();
    return token != null && token.isNotEmpty;
  }

  /// Hydrate authProvider.user dari server. Dipanggil di splash setelah cek
  /// token tersimpan, supaya state.user terisi sebelum dashboard mount.
  /// Throws ApiException — caller harus tangani (401 = logout, lainnya =
  /// boleh bypass / offline-tolerant).
  Future<void> hydrateFromServer() async {
    final user = await _repo.fetchProfile();
    state = state.copyWith(user: user);
  }

  /// Replace state.user dengan data baru (mis. setelah upload avatar atau
  /// edit profile). Caller bertanggung jawab pass UserData hasil response
  /// server (sumber kebenaran), bukan composed locally.
  void setUser(UserData user) {
    state = state.copyWith(user: user);
  }
}

final authRepositoryProvider = Provider((ref) => AuthRepository());

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref, ref.read(authRepositoryProvider));
});
