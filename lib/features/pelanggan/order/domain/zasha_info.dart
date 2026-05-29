class ZashaInfo {
  final int id;
  final String nama;
  final String? hp;
  final double ratingAvg;
  final int totalOrder;

  /// URL foto profil. Backend kirim `avatar_url` (Storage::disk('public')->url).
  /// Null kalau mitra belum upload — UI fallback ke inisial + gradient warna.
  final String? avatarUrl;

  /// Jarak mitra → pelanggan dalam KM (haversine server-side dari mitra
  /// alamat default vs Order.lokasi_lat/lng). Null kalau mitra belum punya
  /// alamat default — UI hide row jarak.
  final double? jarakKm;

  /// Snippet kota/kelurahan mitra (max 25 char, alamat lengkap tidak
  /// dikirim — privacy guard). Null kalau mitra belum punya alamat default.
  final String? kotaSnippet;

  const ZashaInfo({
    required this.id,
    required this.nama,
    this.hp,
    required this.ratingAvg,
    required this.totalOrder,
    this.avatarUrl,
    this.jarakKm,
    this.kotaSnippet,
  });

  factory ZashaInfo.fromJson(Map<String, dynamic> json) {
    final avatarRaw = json['avatar_url'];
    final kotaRaw = json['kota_snippet'];
    final kotaTrim = kotaRaw is String ? kotaRaw.trim() : null;
    return ZashaInfo(
      id: (json['id'] as num).toInt(),
      nama: (json['nama'] ?? '') as String,
      hp: json['hp'] as String?,
      ratingAvg: _toDouble(json['rating_avg']),
      totalOrder: (json['total_order'] as num?)?.toInt() ?? 0,
      avatarUrl: avatarRaw is String && avatarRaw.isNotEmpty ? avatarRaw : null,
      jarakKm:
          json['jarak_km'] is num ? (json['jarak_km'] as num).toDouble() : null,
      kotaSnippet:
          (kotaTrim != null && kotaTrim.isNotEmpty) ? kotaTrim : null,
    );
  }

  static double _toDouble(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }
}
