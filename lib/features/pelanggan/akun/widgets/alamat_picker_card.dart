import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/colors.dart';
import '../data/alamat_repository.dart';

/// Mode pilihan alamat — sama persis dgn yang dipakai di
/// `form_order_screen.dart` (post order).
///   - `saved`: pakai alamat tersimpan default dari /v1/pelanggan/alamats
///   - `gps`: pakai lokasi saat ini (GPS device)
enum AlamatMode { saved, gps }

/// Komponen kartu pilihan alamat — diekstrak dari
/// `form_order_screen._buildAlamatCard()` supaya bisa di-reuse di layar lain
/// (jastip cart, dst). Visual & behavior dijaga identik dgn aslinya.
///
/// **Tidak menyimpan state internal** — caller pegang `mode` + reaksi via
/// `onModeChanged`. Provider data alamat (`alamatsProvider`) di-watch
/// internal supaya UI rebuild otomatis kalau user tambah/hapus alamat di
/// layar Profil dan balik ke sini.
///
/// **Warning state**: kalau `mode == saved` tapi alamat tersimpan tidak ada
/// koord valid (legacy alamat tanpa lat/lng), tampil banner merah dgn CTA
/// "Ke Profil" — submit di caller harus di-block (lihat
/// `AlamatPickerResult.isMissingCoordForSaved`).
class AlamatPickerCard extends ConsumerWidget {
  final AlamatMode mode;
  final ValueChanged<AlamatMode> onModeChanged;

  const AlamatPickerCard({
    super.key,
    required this.mode,
    required this.onModeChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = AlamatPickerResult.from(ref, mode);
    final showWarning =
        mode == AlamatMode.saved && result.savedCoord == null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'ALAMAT TUJUAN',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF8892B0),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _AlamatOption(
                  selected: mode == AlamatMode.saved,
                  icon: Icons.location_on_outlined,
                  title: 'Alamat tersimpan',
                  subtitle: result.savedLabel,
                  onTap: () => onModeChanged(AlamatMode.saved),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _AlamatOption(
                  selected: mode == AlamatMode.gps,
                  icon: Icons.gps_fixed,
                  title: 'Lokasi saat ini',
                  subtitle: 'GPS aktif',
                  onTap: () => onModeChanged(AlamatMode.gps),
                ),
              ),
            ],
          ),
          if (showWarning) ...[
            const SizedBox(height: 10),
            _AlamatWarning(),
          ],
        ],
      ),
    );
  }
}

/// Helper untuk caller — derive label/coord dari `alamatsProvider` tanpa
/// duplikasi logic. Sama signature dgn getter `_savedAlamatDefault` di
/// form_order_screen.
class AlamatPickerResult {
  final AlamatMode mode;
  final AlamatPelanggan? savedDefault;
  final ({double lat, double lng})? savedCoord;
  final String savedLabel;

  const AlamatPickerResult({
    required this.mode,
    required this.savedDefault,
    required this.savedCoord,
    required this.savedLabel,
  });

  factory AlamatPickerResult.from(WidgetRef ref, AlamatMode mode) {
    final list = ref.watch(alamatsProvider).value?.alamats ?? const [];
    AlamatPelanggan? def;
    if (list.isNotEmpty) {
      def = list.firstWhere(
        (a) => a.isDefault,
        orElse: () => list.first,
      );
    }
    ({double lat, double lng})? coord;
    if (def != null) {
      final lat = def.lokasiLat;
      final lng = def.lokasiLng;
      if (lat != null && lng != null) {
        coord = (lat: lat, lng: lng);
      }
    }
    return AlamatPickerResult(
      mode: mode,
      savedDefault: def,
      savedCoord: coord,
      savedLabel: def?.label ?? 'Belum ada',
    );
  }

  /// True kalau caller harus block submit (saved mode tapi gak ada koord).
  /// GPS mode selalu OK (fallback Gresik di GPS path).
  bool get isMissingCoordForSaved =>
      mode == AlamatMode.saved && savedCoord == null;

  /// Label string untuk display di body request order (saved label/detail
  /// gabungan atau "Lokasi saat ini (GPS)"). Bermirror dgn `_alamatLabel`
  /// getter di form_order_screen.
  String composeLabel() {
    if (mode == AlamatMode.gps) return 'Lokasi saat ini (GPS)';
    final detail = savedDefault?.alamat ?? 'Tambahkan alamat dulu di menu Profil';
    return '$savedLabel — $detail';
  }

  /// Resolve koordinat tujuan untuk submit body order. Logic identik dgn
  /// `form_order_screen._resolveLatLng()` — single source of truth lokasi
  /// pelanggan.
  ///
  ///   - mode saved + savedCoord != null → langsung pakai
  ///   - mode gps (atau saved fallback) → coba `getLastKnownPosition` dulu
  ///     (instan, native cache), fallback ke `getCurrentPosition` dgn
  ///     timeout 5s + accuracy.medium. Permission denied / timeout →
  ///     Gresik default
  ///
  /// Catatan: koordinat default `(-7.1556, 112.6531)` = Gresik, sama dgn
  /// form_order_screen. Untuk Jember-area mungkin perlu adjust nanti.
  static const double _defaultLat = -7.1556;
  static const double _defaultLng = 112.6531;

  Future<({double lat, double lng})> resolveCoord() async {
    if (mode == AlamatMode.saved && savedCoord != null) {
      return savedCoord!;
    }
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return (lat: _defaultLat, lng: _defaultLng);
      }
      // Fast path: last-known position (instan dari native cache).
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        return (lat: last.latitude, lng: last.longitude);
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 5),
      );
      return (lat: pos.latitude, lng: pos.longitude);
    } catch (_) {
      return (lat: _defaultLat, lng: _defaultLng);
    }
  }
}

class _AlamatOption extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _AlamatOption({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppColors.navy : Colors.white,
          border: Border.all(
            color: selected ? AppColors.navy : AppColors.slate200,
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? AppColors.gold : AppColors.navy,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : const Color(0xFF1A2240),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: selected
                    ? Colors.white.withValues(alpha: 0.75)
                    : const Color(0xFF8892B0),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline warning saat saved-mode tapi gak ada alamat tersimpan dgn koord
/// valid. CTA "Ke Profil" → /akun/alamat supaya user tau cara fix-nya.
class _AlamatWarning extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 18),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Tambahkan alamat dulu di Profil — pilih lokasi di peta.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => context.push('/akun/alamat'),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Ke Profil',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
