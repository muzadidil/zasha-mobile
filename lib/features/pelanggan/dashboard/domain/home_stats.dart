class HomeStats {
  final int mitraAktif;
  final int totalTerdaftar;
  final List<OrderTerbaru> orderanTerbaru;

  const HomeStats({
    required this.mitraAktif,
    required this.totalTerdaftar,
    required this.orderanTerbaru,
  });

  factory HomeStats.fromJson(Map<String, dynamic> json) {
    final list = (json['orderan_terbaru'] as List? ?? const []);
    return HomeStats(
      mitraAktif: (json['mitra_aktif'] as num?)?.toInt() ?? 0,
      totalTerdaftar: (json['total_terdaftar'] as num?)?.toInt() ?? 0,
      orderanTerbaru: list
          .map((e) => OrderTerbaru.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class OrderTerbaru {
  final String uuid;
  final String? title;
  final String kategori;
  final String status;
  final DateTime createdAt;

  const OrderTerbaru({
    required this.uuid,
    required this.title,
    required this.kategori,
    required this.status,
    required this.createdAt,
  });

  factory OrderTerbaru.fromJson(Map<String, dynamic> json) {
    final raw = (json['title'] as String?)?.trim();
    return OrderTerbaru(
      uuid: (json['uuid'] ?? '') as String,
      title: (raw == null || raw.isEmpty) ? null : raw,
      kategori: (json['kategori'] ?? '') as String,
      status: (json['status'] ?? '') as String,
      createdAt: DateTime.tryParse((json['created_at'] ?? '') as String)
              ?.toLocal() ??
          DateTime.now(),
    );
  }
}
