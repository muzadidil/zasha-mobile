import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Legacy model — alamat tersimpan sekarang di-fetch dari backend
/// (alamat_repository.dart → AlamatPelanggan). Class ini dipertahankan
/// hanya supaya form_order_screen tetap compile sampai dia di-migrate
/// ke AlamatPelanggan di fase berikutnya. Field `alamatList` di
/// ProfileState selalu kosong — tidak ada lagi mutator-nya.
class SavedAlamat {
  final String id;
  final String label;
  final String detail;
  final String iconKey;
  final bool isDefault;

  const SavedAlamat({
    required this.id,
    required this.label,
    required this.detail,
    required this.iconKey,
    this.isDefault = false,
  });
}

class ProfileState {
  final String? namaOverride;
  final String? emailOverride;
  // Mobile: pakai file path. Web: pakai bytes (file path tidak ada di web).
  final String? avatarPath;
  final Uint8List? avatarBytes;
  // Selalu kosong — sumber alamat sekarang dari API. Lihat
  // alamatsProvider di alamat_repository.dart.
  final List<SavedAlamat> alamatList;

  const ProfileState({
    this.namaOverride,
    this.emailOverride,
    this.avatarPath,
    this.avatarBytes,
    this.alamatList = const [],
  });

  bool get hasAvatar => avatarBytes != null || avatarPath != null;

  ProfileState copyWith({
    String? namaOverride,
    String? emailOverride,
    String? avatarPath,
    Uint8List? avatarBytes,
    bool clearAvatar = false,
  }) {
    return ProfileState(
      namaOverride: namaOverride ?? this.namaOverride,
      emailOverride: emailOverride ?? this.emailOverride,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
      avatarBytes: clearAvatar ? null : (avatarBytes ?? this.avatarBytes),
      alamatList: alamatList,
    );
  }
}

class ProfileNotifier extends StateNotifier<ProfileState> {
  ProfileNotifier() : super(const ProfileState());

  void setNama(String? nama) {
    state = state.copyWith(namaOverride: nama);
  }

  void setEmail(String? email) {
    state = state.copyWith(emailOverride: email);
  }

  // Mobile (Android/iOS): pakai file path. Lebih efisien (lazy load dari disk).
  void setAvatarPath(String path) {
    state = state.copyWith(
      avatarPath: path,
      avatarBytes: null,
    );
  }

  // Web: pakai bytes karena Flutter Web tidak support Image.file.
  void setAvatarBytes(Uint8List bytes) {
    state = state.copyWith(
      avatarBytes: bytes,
      avatarPath: null,
    );
  }

  void clearAvatar() {
    state = state.copyWith(clearAvatar: true);
  }
}

final profileProvider =
    StateNotifierProvider<ProfileNotifier, ProfileState>((ref) {
  return ProfileNotifier();
});
