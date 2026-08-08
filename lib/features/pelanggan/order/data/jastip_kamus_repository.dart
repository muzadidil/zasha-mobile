import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/api/endpoints.dart';

/// Saran item dari kamus autocomplete Jastip (case 13) — nama item +
/// harga referensi (ketikan pelanggan terakhir, bukan rata-rata).
class JastipKamusSuggestion {
  final String namaItem;
  final int hargaSatuan;

  const JastipKamusSuggestion({
    required this.namaItem,
    required this.hargaSatuan,
  });

  factory JastipKamusSuggestion.fromJson(Map<String, dynamic> json) {
    return JastipKamusSuggestion(
      namaItem: (json['nama_item'] ?? '') as String,
      hargaSatuan: (json['harga_satuan'] as num?)?.toInt() ?? 0,
    );
  }
}

class JastipKamusRepository {
  final Dio _dio = ApiClient.createDio();

  /// Cari saran nama item + harga referensi. Gagal (network/4xx/5xx) tidak
  /// perlu ditampilkan ke pelanggan sebagai error — ini cuma bantuan
  /// auto-fill opsional, jadi telan exception dan return list kosong
  /// (sama pola dengan PlacesRepository.directions).
  Future<List<JastipKamusSuggestion>> autocomplete(String query) async {
    try {
      final res = await _dio.get(
        ApiEndpoints.jastipItemKamus,
        queryParameters: {'q': query},
      );
      final data = res.data as Map<String, dynamic>;
      final list = (data['data'] as List? ?? const []);
      return list
          .map((e) => JastipKamusSuggestion.fromJson(e as Map<String, dynamic>))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }
}

final jastipKamusRepositoryProvider = Provider<JastipKamusRepository>((ref) {
  return JastipKamusRepository();
});
