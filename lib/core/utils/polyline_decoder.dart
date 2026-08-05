import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

/// Decode Google encoded polyline string (algoritma standar Google Maps
/// Directions API `overview_polyline.points`) jadi list titik LatLng.
///
/// Dependency-free — sengaja hand-roll, bukan pakai package tambahan.
/// Return list kosong kalau `encoded` kosong atau malformed (index out of
/// range dst.) — caller treat sebagai "tidak ada rute", bukan exception.
List<LatLng> decodePolyline(String encoded) {
  if (encoded.isEmpty) return const [];
  final points = <LatLng>[];
  int index = 0;
  final len = encoded.length;
  int lat = 0;
  int lng = 0;

  try {
    while (index < len) {
      int shift = 0;
      int result = 0;
      int b;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dlat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lat += dlat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dlng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lng += dlng;

      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
  } catch (_) {
    return points;
  }

  return points;
}
