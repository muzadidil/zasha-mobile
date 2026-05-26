import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';
import '../../../../core/errors/api_exception.dart';
import '../domain/bidding_order.dart';
import '../domain/order_offer.dart';

class BiddingStatusResult {
  final BiddingOrder order;
  final List<OrderOffer> offers;
  const BiddingStatusResult({required this.order, required this.offers});
}

class BiddingRepository {
  final Dio _dio = ApiClient.createDio();

  Future<BiddingOrder> createOrder({
    required int kategoriId,
    String? title,
    String? deskripsi,
    required int hargaAjuan,
    required String alamat,
    required double lokasiLat,
    required double lokasiLng,
    String? metodeBayar,
    required int timeoutSeconds,
    dynamic rincian,
  }) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.biddingOrders,
        data: {
          'kategori_id': kategoriId,
          'title': ?((title?.isNotEmpty ?? false) ? title : null),
          'deskripsi':
              ?((deskripsi?.isNotEmpty ?? false) ? deskripsi : null),
          'harga_ajuan': hargaAjuan,
          'alamat': alamat,
          'lokasi_lat': lokasiLat,
          'lokasi_lng': lokasiLng,
          'metode_bayar': ?metodeBayar,
          'timeout_seconds': timeoutSeconds,
          'rincian': ?rincian,
        },
      );

      final data = response.data as Map<String, dynamic>;
      return BiddingOrder.fromJson(data['order'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal membuat order.');
    }
  }

  Future<BiddingStatusResult> getStatus(String uuid) async {
    try {
      final response = await _dio.get(ApiEndpoints.biddingStatus(uuid));
      final data = response.data as Map<String, dynamic>;
      final orderJson = data['order'] as Map<String, dynamic>;
      final offersJson = (data['offers'] as List? ?? const []);
      return BiddingStatusResult(
        order: BiddingOrder.fromJson(orderJson),
        offers: offersJson
            .map((o) => OrderOffer.fromJson(o as Map<String, dynamic>))
            .toList(growable: false),
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal memuat status order.');
    }
  }

  Future<BiddingOrder> acceptOffer(String uuid, int offerId) async {
    try {
      final response = await _dio.post(
        ApiEndpoints.biddingAcceptOffer(uuid),
        data: {'offer_id': offerId},
      );
      final data = response.data as Map<String, dynamic>;
      return BiddingOrder.fromJson(data['order'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal menerima tawaran.');
    }
  }

  Future<void> cancelOrder(String uuid, String reason) async {
    try {
      await _dio.post(
        ApiEndpoints.biddingCancel(uuid),
        data: {'reason': reason},
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal membatalkan order.');
    }
  }

  Future<void> rateOrder(
    String uuid, {
    required int bintang,
    String? komentar,
  }) async {
    try {
      await _dio.post(
        ApiEndpoints.biddingRate(uuid),
        data: {
          'bintang': bintang,
          if (komentar != null && komentar.isNotEmpty) 'komentar': komentar,
        },
      );
    } on DioException catch (e) {
      throw _toApiException(e, fallback: 'Gagal mengirim rating.');
    }
  }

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

final biddingRepositoryProvider = Provider<BiddingRepository>((ref) {
  return BiddingRepository();
});
