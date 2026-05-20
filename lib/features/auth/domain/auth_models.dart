class AuthResponse {
  final String token;
  final UserData user;

  AuthResponse({required this.token, required this.user});

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    return AuthResponse(
      token: json['token'] as String,
      user: UserData.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}

class UserData {
  final int id;
  final String nama;
  final String hp;
  final String? email;
  final String? avatarUrl;
  final String role;

  UserData({
    required this.id,
    required this.nama,
    required this.hp,
    this.email,
    this.avatarUrl,
    required this.role,
  });

  factory UserData.fromJson(Map<String, dynamic> json) {
    return UserData(
      id: json['id'] as int,
      nama: json['nama'] as String,
      hp: json['hp'] as String,
      email: json['email'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      role: json['role'] as String,
    );
  }
}
