import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/storage/auth_storage.dart';

class AuthState {
  final String? token;
  final String? role;

  const AuthState({this.token, this.role});

  bool get isAuthenticated => token != null;

  AuthState copyWith({String? token, String? role}) =>
      AuthState(token: token ?? this.token, role: role ?? this.role);
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState()) {
    _load();
  }

  Future<void> _load() async {
    final token = await AuthStorage.getToken();
    final role = await AuthStorage.getUserRole();
    state = AuthState(token: token, role: role);
  }

  Future<void> setAuth(String token, String role) async {
    await AuthStorage.saveToken(token);
    await AuthStorage.saveUserRole(role);
    state = AuthState(token: token, role: role);
  }

  Future<void> logout() async {
    await AuthStorage.clear();
    state = const AuthState();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier();
});
