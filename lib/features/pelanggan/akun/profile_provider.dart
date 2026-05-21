import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SavedAlamat {
  final String id;
  final String label;
  final String detail;
  final String iconKey; // 'home' | 'work' | 'place'
  final bool isDefault;

  const SavedAlamat({
    required this.id,
    required this.label,
    required this.detail,
    required this.iconKey,
    this.isDefault = false,
  });

  SavedAlamat copyWith({
    String? label,
    String? detail,
    String? iconKey,
    bool? isDefault,
  }) {
    return SavedAlamat(
      id: id,
      label: label ?? this.label,
      detail: detail ?? this.detail,
      iconKey: iconKey ?? this.iconKey,
      isDefault: isDefault ?? this.isDefault,
    );
  }
}

class ProfileState {
  final String? namaOverride;
  final String? emailOverride;
  // Mobile: pakai file path. Web: pakai bytes (file path tidak ada di web).
  final String? avatarPath;
  final Uint8List? avatarBytes;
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
    List<SavedAlamat>? alamatList,
  }) {
    return ProfileState(
      namaOverride: namaOverride ?? this.namaOverride,
      emailOverride: emailOverride ?? this.emailOverride,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
      avatarBytes: clearAvatar ? null : (avatarBytes ?? this.avatarBytes),
      alamatList: alamatList ?? this.alamatList,
    );
  }
}

class ProfileNotifier extends StateNotifier<ProfileState> {
  ProfileNotifier()
      : super(const ProfileState(
          alamatList: [
            SavedAlamat(
              id: 'a1',
              label: 'Rumah',
              detail:
                  'Jl. Soekarno Hatta No. 123, Krajan, Kebomas, Gresik',
              iconKey: 'home',
              isDefault: true,
            ),
            SavedAlamat(
              id: 'a2',
              label: 'Kantor',
              detail: 'Jl. Veteran No. 45, GKB, Manyar, Gresik',
              iconKey: 'work',
            ),
          ],
        ));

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

  void addAlamat(SavedAlamat alamat) {
    state = state.copyWith(alamatList: [...state.alamatList, alamat]);
  }

  void updateAlamat(SavedAlamat updated) {
    state = state.copyWith(
      alamatList: [
        for (final a in state.alamatList)
          if (a.id == updated.id) updated else a,
      ],
    );
  }

  void deleteAlamat(String id) {
    state = state.copyWith(
      alamatList: state.alamatList.where((a) => a.id != id).toList(),
    );
  }

  void setDefaultAlamat(String id) {
    state = state.copyWith(
      alamatList: [
        for (final a in state.alamatList) a.copyWith(isDefault: a.id == id),
      ],
    );
  }
}

final profileProvider =
    StateNotifierProvider<ProfileNotifier, ProfileState>((ref) {
  return ProfileNotifier();
});
