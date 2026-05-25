class ZashaInfo {
  final int id;
  final String nama;
  final String? hp;
  final double ratingAvg;
  final int totalOrder;

  const ZashaInfo({
    required this.id,
    required this.nama,
    this.hp,
    required this.ratingAvg,
    required this.totalOrder,
  });

  factory ZashaInfo.fromJson(Map<String, dynamic> json) {
    return ZashaInfo(
      id: (json['id'] as num).toInt(),
      nama: (json['nama'] ?? '') as String,
      hp: json['hp'] as String?,
      ratingAvg: _toDouble(json['rating_avg']),
      totalOrder: (json['total_order'] as num?)?.toInt() ?? 0,
    );
  }

  static double _toDouble(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }
}
