import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

/// Routing client untuk OSRM public demo (project-osrm.org).
/// GRATIS, no API key, tapi ada throttle implisit — caller WAJIB throttle
/// frekuensi panggil (lihat _MatchedScreenState._maybeUpdateRoute).
///
/// Endpoint: GET /route/v1/driving/{lng1},{lat1};{lng2},{lat2}?overview=full&geometries=geojson
/// Return: `List<LatLng>` polyline jalur jalan dari mitra → pelanggan,
///   atau null kalau gagal/timeout/parse error (UI fallback ke garis lurus).
class RouteRepository {
  RouteRepository({Dio? dio}) : _dio = dio ?? _defaultDio();

  static const String _base = 'https://router.project-osrm.org';

  final Dio _dio;

  static Dio _defaultDio() {
    return Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 8),
      sendTimeout: const Duration(seconds: 6),
      // Sengaja BUKAN api_client — OSRM external, no cookie/session,
      // no base URL Zasha.
    ));
  }

  /// Ambil rute driving dari `from` ke `to`. Return null kalau error/no route.
  Future<List<LatLng>?> getRoute(LatLng from, LatLng to) async {
    final coords =
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
    final url = '$_base/route/v1/driving/$coords';
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        url,
        queryParameters: const {
          'overview': 'full',
          'geometries': 'geojson',
        },
      );
      final data = res.data;
      if (data == null) return null;
      final routes = data['routes'];
      if (routes is! List || routes.isEmpty) return null;
      final first = routes.first;
      if (first is! Map) return null;
      final geometry = first['geometry'];
      if (geometry is! Map) return null;
      final coordsRaw = geometry['coordinates'];
      if (coordsRaw is! List) return null;
      final points = <LatLng>[];
      for (final c in coordsRaw) {
        if (c is! List || c.length < 2) continue;
        // GeoJSON: [lng, lat] — dibalik ke LatLng(lat, lng).
        final lng = (c[0] as num).toDouble();
        final lat = (c[1] as num).toDouble();
        points.add(LatLng(lat, lng));
      }
      if (points.length < 2) return null;
      return points;
    } catch (_) {
      // Telan semua error transient (timeout, 429, parse) — UI tampil
      // fallback garis lurus tipis. Polling 3 detik tetep jalan, marker
      // mitra tetep update.
      return null;
    }
  }
}

final routeRepositoryProvider = Provider<RouteRepository>((ref) {
  return RouteRepository();
});
