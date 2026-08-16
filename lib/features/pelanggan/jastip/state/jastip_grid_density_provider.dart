import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kepadatan grid produk — dipilih MANUAL oleh user lewat tombol toggle di
/// beranda (case-5). Bukan breakpoint otomatis per ukuran layar: user yang
/// menentukan mau kartu besar (2 kolom, foto jelas) atau padat (4 kolom,
/// lebih banyak produk sekali lihat).
///
/// `cols` & `aspectRatio` sengaja nempel di enum supaya grid asli dan
/// skeleton loading TIDAK MUNGKIN pakai angka beda (penyebab layout
/// "loncat" pas data selesai load).
enum JastipGridDensity {
  /// 2 kolom — default, rasio ini sudah ter-tuning sejak sebelum case-5.
  besar(cols: 2, aspectRatio: 0.68),

  /// 4 kolom — kartu ~separuh lebar; butuh sel lebih jangkung karena nama
  /// 2 baris + harga tetap harus muat di lebar sempit. Kartu otomatis
  /// pakai mode `compact` (font & tombol + lebih kecil), lihat
  /// [JastipProdukTile].
  padat(cols: 4, aspectRatio: 0.52);

  const JastipGridDensity({required this.cols, required this.aspectRatio});

  final int cols;
  final double aspectRatio;

  /// Kartu perlu versi ringkas (font kecil, tanpa baris "Terjual") mulai
  /// dari 3 kolom ke atas — di bawah itu ruang masih lega.
  bool get compact => cols >= 3;

  JastipGridDensity get toggled =>
      this == JastipGridDensity.besar ? padat : besar;
}

/// Notifier kepadatan grid + persist pilihan user.
///
/// Pakai `shared_preferences` (sudah ada di pubspec) — tanpa persist,
/// pilihan reset tiap buka app. Restore dijalankan async di constructor:
/// state awal selalu [JastipGridDensity.besar] (default lama, aman untuk
/// frame pertama), lalu di-override kalau ternyata user pernah memilih
/// `padat`.
///
/// SENGAJA bukan autoDispose — pilihan harus bertahan saat user pindah
/// layar (detail produk → balik ke beranda) tanpa baca prefs ulang.
class JastipGridDensityNotifier extends StateNotifier<JastipGridDensity> {
  JastipGridDensityNotifier() : super(JastipGridDensity.besar) {
    _restore();
  }

  static const String _prefsKey = 'jastip_grid_density';

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved == null) return;
      for (final d in JastipGridDensity.values) {
        if (d.name == saved) {
          if (mounted && d != state) state = d;
          return;
        }
      }
    } catch (_) {
      // Prefs gagal dibaca (storage bermasalah) → diam saja, pakai default.
      // Kepadatan grid bukan hal kritis, tidak perlu ganggu user dengan error.
    }
  }

  Future<void> toggle() async {
    state = state.toggled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, state.name);
    } catch (_) {
      // Gagal simpan → pilihan tetap berlaku untuk sesi ini, cuma tidak
      // bertahan setelah app ditutup. Tidak perlu rollback state.
    }
  }
}

final jastipGridDensityProvider =
    StateNotifierProvider<JastipGridDensityNotifier, JastipGridDensity>(
  (ref) => JastipGridDensityNotifier(),
);
