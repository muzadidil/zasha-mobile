/// Style "neon glow" untuk Polyline rute (Google Map dark mode) — meniru
/// tampilan garis rute Gojek/Grab: cyan neon menyala di atas peta gelap.
///
/// Efek glow dibuat dengan MENUMPUK 3 Polyline id berbeda pada titik yang
/// sama: layer luar (lebar besar, alpha rendah) → layer tengah (lebar
/// sedang, alpha lebih tinggi) → layer inti (lebar asli, solid). zIndex
/// dipakai supaya inti selalu di atas.
library;

import 'dart:ui' show Color;

import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Warna neon utama — cyan terang, konsisten dipakai di seluruh app untuk
/// semua polyline rute (baik yang solid maupun dash fallback).
const Color neonRouteColor = Color(0xFF00E5FF);

/// Bangun 3 layer Polyline (glow luar, glow tengah, inti) untuk efek neon
/// menyala. [id] jadi prefix `PolylineId` tiap layer supaya tidak bentrok
/// dengan polyline lain di `Set<Polyline>` yang sama.
Set<Polyline> buildNeonPolyline({
  required String id,
  required List<LatLng> points,
  double baseWidth = 5,
}) {
  return {
    Polyline(
      polylineId: PolylineId('$id-glow-outer'),
      points: points,
      width: (baseWidth + 12).round(),
      color: neonRouteColor.withValues(alpha: 0.28),
      startCap: Cap.roundCap,
      endCap: Cap.roundCap,
      zIndex: 1,
    ),
    Polyline(
      polylineId: PolylineId('$id-glow-mid'),
      points: points,
      width: (baseWidth + 6).round(),
      color: neonRouteColor.withValues(alpha: 0.55),
      startCap: Cap.roundCap,
      endCap: Cap.roundCap,
      zIndex: 2,
    ),
    Polyline(
      polylineId: PolylineId('$id-core'),
      points: points,
      width: baseWidth.round(),
      color: neonRouteColor,
      startCap: Cap.roundCap,
      endCap: Cap.roundCap,
      zIndex: 3,
    ),
  };
}
