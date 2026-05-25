import 'zasha_info.dart';

class OrderOffer {
  final int id;
  final int hargaTawar;
  final String status;
  final ZashaInfo zasha;
  final DateTime? createdAt;

  const OrderOffer({
    required this.id,
    required this.hargaTawar,
    required this.status,
    required this.zasha,
    this.createdAt,
  });

  factory OrderOffer.fromJson(Map<String, dynamic> json) {
    return OrderOffer(
      id: (json['id'] as num).toInt(),
      hargaTawar: (json['harga_tawar'] as num).toInt(),
      status: (json['status'] ?? '') as String,
      zasha: ZashaInfo.fromJson(json['zasha'] as Map<String, dynamic>),
      createdAt: _parseDate(json['created_at']),
    );
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }
}
