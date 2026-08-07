import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';
import '../../../../core/utils/polyline_decoder.dart';

/// Saran alamat dari Places Autocomplete.
class PlaceSuggestion {
  final String placeId;
  final String description;
  final String mainText;
  final String secondaryText;

  const PlaceSuggestion({
    required this.placeId,
    required this.description,
    required this.mainText,
    required this.secondaryText,
  });

  factory PlaceSuggestion.fromJson(Map<String, dynamic> json) {
    final structured = (json['structured_formatting'] as Map?) ?? const {};
    return PlaceSuggestion(
      placeId: (json['place_id'] ?? '') as String,
      description: (json['description'] ?? '') as String,
      mainText: (structured['main_text'] ?? json['description'] ?? '') as String,
      secondaryText: (structured['secondary_text'] ?? '') as String,
    );
  }
}

/// Detail tempat (lat/lng + formatted address) dari place_id.
class PlaceDetails {
  final String formattedAddress;
  final double lat;
  final double lng;

  const PlaceDetails({
    required this.formattedAddress,
    required this.lat,
    required this.lng,
  });
}

class PlacesRepository {
  final Dio _dio = ApiClient.createDio();

  /// Cari saran alamat. Min 3 karakter (server-side validate juga). Session
  /// token wajib 36 char UUID — kelompokkan autocomplete + details dalam
  /// satu billing session (Google best practice).
  Future<List<PlaceSuggestion>> autocomplete(
    String query,
    String session,
  ) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.placesAutocomplete,
        queryParameters: {'q': query, 'session': session},
      );
      final data = res.data as Map<String, dynamic>;
      final preds = (data['predictions'] as List? ?? const []);
      return preds
          .map((p) => PlaceSuggestion.fromJson(p as Map<String, dynamic>))
          .toList(growable: false);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal mencari alamat.');
    }
  }

  /// Ambil lat/lng dari place_id. Returns null kalau Google kembalikan
  /// hasil kosong (mis. place_id expired).
  Future<PlaceDetails?> details(String placeId, String session) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.placesDetails,
        queryParameters: {'place_id': placeId, 'session': session},
      );
      final data = res.data as Map<String, dynamic>;
      final result = data['result'];
      if (result is! Map<String, dynamic>) return null;
      final geometry = result['geometry'];
      if (geometry is! Map) return null;
      final location = geometry['location'];
      if (location is! Map) return null;
      final lat = (location['lat'] as num?)?.toDouble();
      final lng = (location['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;
      return PlaceDetails(
        formattedAddress:
            (result['formatted_address'] ?? result['name'] ?? '') as String,
        lat: lat,
        lng: lng,
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat detail lokasi.');
    }
  }

  /// Reverse geocode: koord → formatted address. Null kalau Google gak punya
  /// alamat untuk koord tsb (mis. tengah laut).
  Future<String?> reverse(double lat, double lng) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.placesReverse,
        queryParameters: {'lat': lat, 'lng': lng},
      );
      final data = res.data as Map<String, dynamic>;
      final addr = data['address'];
      return addr is String ? addr : null;
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat alamat dari koordinat.');
    }
  }

  /// Rute jalan (bukan garis lurus) antara 2 titik — dipakai gambar polyline
  /// biru di peta form order (kategori Ojek/Jastip/Kurir dgn 2 titik lokasi).
  /// SENGAJA tidak melempar exception (beda dari autocomplete/details/
  /// reverse di atas) — gagal ambil rute cukup berarti "jangan gambar
  /// polyline", bukan error yang perlu ditampilkan ke pelanggan. Return list
  /// kosong kalau request gagal (network/timeout/4xx/5xx) atau backend
  /// kirim `polyline: null` (Google gagal resolve rute, mis. titik di
  /// tengah laut).
  /// `waypoints` (opsional) — titik mampir berurutan DI ANTARA origin dan
  /// dest, dipakai jastip multi-lokasi (master spec §3) supaya polyline
  /// lewat semua titik jemput sesuai urutan input pelanggan (BUKAN TSP).
  /// Backend `PlacesController::directions` sudah wired terima
  /// `waypoints[i][lat]`/`waypoints[i][lng]` (max 10) dan meneruskan ke
  /// `GoogleMapsService::directions($waypoints)`. Kosong/null = perilaku
  /// lama (2 titik origin-dest saja).
  Future<List<LatLng>> directions({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
    List<LatLng>? waypoints,
  }) async {
    // SEMENTARA — debug lapangan bug "polyline tidak muncul di release
    // build". Callback statis (bukan context) karena repository ini
    // bukan widget. HAPUS blok debug ini setelah root cause ketemu.
    onDirectionsDebug?.call(
      '[DEBUG] directions() ENTERED baseUrl=${_dio.options.baseUrl} '
      'origin=$originLat,$originLng dest=$destLat,$destLng '
      'waypoints=${waypoints?.length ?? 0}',
    );
    try {
      final query = <String, dynamic>{
        'origin_lat': originLat,
        'origin_lng': originLng,
        'dest_lat': destLat,
        'dest_lng': destLng,
      };
      if (waypoints != null && waypoints.isNotEmpty) {
        for (var i = 0; i < waypoints.length; i++) {
          query['waypoints[$i][lat]'] = waypoints[i].latitude;
          query['waypoints[$i][lng]'] = waypoints[i].longitude;
        }
      }
      final res = await _dio.get(
        ApiEndpoints.placesDirections,
        queryParameters: query,
      );
      onDirectionsDebug?.call(
        '[DEBUG] directions() response status=${res.statusCode} '
        'data=${res.data}',
      );
      final data = res.data;
      if (data is! Map<String, dynamic>) return const [];
      final encoded = data['polyline'];
      if (encoded is! String || encoded.isEmpty) return const [];
      return decodePolyline(encoded);
    } catch (e, st) {
      onDirectionsDebug?.call('[DEBUG] directions() EXCEPTION: $e');
      // ignore: avoid_print
      print('[DEBUG-POLYLINE] EXCEPTION: $e\n$st');
      // Telan semua error (DioException, parse error, dll) — caller
      // (map widget) treat sebagai "tidak ada rute", tidak pernah crash.
      return const [];
    }
  }

  /// SEMENTARA — hook debug lapangan, di-set dari OrderFormContent supaya
  /// bisa tampilkan SnackBar (repository ini bukan widget, tidak punya
  /// context). HAPUS setelah root cause bug polyline ketemu.
  static void Function(String message)? onDirectionsDebug;

  ApiException _toApiException(DioException e, {required String fallback}) {
    final res = e.response;
    if (res == null) {
      return ApiException('Koneksi gagal. Cek internet kamu.');
    }
    final code = res.statusCode;
    if (code == 422) {
      final errors = res.data is Map ? res.data['errors'] : null;
      if (errors is Map && errors.isNotEmpty) {
        final firstList = errors.values.first;
        if (firstList is List && firstList.isNotEmpty) {
          return ApiException(
            firstList.first.toString(),
            statusCode: code,
            data: res.data,
          );
        }
      }
      return ApiException('Validasi gagal.', statusCode: code, data: res.data);
    }
    if (res.data is Map && res.data['message'] is String) {
      return ApiException(
        res.data['message'] as String,
        statusCode: code,
        data: res.data,
      );
    }
    return ApiException(fallback, statusCode: code, data: res.data);
  }
}

final placesRepositoryProvider = Provider<PlacesRepository>((ref) {
  return PlacesRepository();
});

/// Generate UUID v4 (36 char dgn dashes) untuk session token Places
/// autocomplete + details. Tidak perlu cryptographically secure — Google
/// cuma butuh string unik per session.
String generatePlacesSessionToken() {
  final r = Random.secure();
  String hex(int n) {
    final buf = StringBuffer();
    for (int i = 0; i < n; i++) {
      buf.write(r.nextInt(16).toRadixString(16));
    }
    return buf.toString();
  }

  final variant = const ['8', '9', 'a', 'b'][r.nextInt(4)];
  return '${hex(8)}-${hex(4)}-4${hex(3)}-$variant${hex(3)}-${hex(12)}';
}
