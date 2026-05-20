import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/storage/auth_storage.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/domain/auth_models.dart';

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

  AuthNotifier(this._repo) : super(const AuthState());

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
  }

  Future<bool> checkAuth() async {
    final token = await AuthStorage.getToken();
    return token != null && token.isNotEmpty;
  }
}

final authRepositoryProvider = Provider((ref) => AuthRepository());

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref.read(authRepositoryProvider));
});
