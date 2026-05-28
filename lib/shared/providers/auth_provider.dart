import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/storage/auth_storage.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/domain/auth_models.dart';
import '../../features/pelanggan/akun/profile_provider.dart';

class AuthState {
  final bool isLoading;
  final UserData? user;
  final String? error;

  const AuthState({
    this.isLoading = false,
    this.user,
    this.error,
  });

  AuthState copyWith({
    bool? isLoading,
    UserData? user,
    String? error,
    bool clearError = false,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      user: user ?? this.user,
      error: clearError ? null : (error ?? this.error),
    );
  }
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
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString().replaceAll('Exception: ', ''),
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
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString().replaceAll('Exception: ', ''),
      );
      return false;
    }
  }

  Future<void> logout() async {
    await _repo.logout();
    await AuthStorage.clear();
    state = const AuthState();
    // ProfileProvider in-memory orphan kalau nyangkut — buang juga supaya
    // login berikutnya gak inherit namaOverride / avatarPath dari user lama.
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
