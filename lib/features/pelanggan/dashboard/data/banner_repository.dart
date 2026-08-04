import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../domain/banner.dart';

/// Banner carousel beranda — GET /v1/banners (public, tanpa auth).
class BannerRepository {
  final Dio _dio = ApiClient.createDio();

  Future<List<Banner>> fetchBanners() async {
    try {
      final res = await _dio.get(ApiEndpoints.banners);
      final raw = res.data;
      final items = raw is Map ? raw['items'] as List? : null;
      if (items == null) return const [];
      return items
          .whereType<Map>()
          .map((e) => Banner.fromJson(e.cast<String, dynamic>()))
          .toList(growable: false);
    } on DioException {
      // Non-kritis (murni promosi) — sembunyikan carousel daripada
      // menampilkan error ke pelanggan. Caller treat sebagai list kosong.
      return const [];
    }
  }
}

final bannerRepositoryProvider = Provider<BannerRepository>((ref) {
  return BannerRepository();
});

final bannersProvider = FutureProvider<List<Banner>>((ref) {
  return ref.read(bannerRepositoryProvider).fetchBanners();
});
