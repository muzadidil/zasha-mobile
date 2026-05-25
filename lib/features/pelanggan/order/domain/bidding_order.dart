import 'zasha_info.dart';

class OrderKategori {
  final int id;
  final String nama;
  final String? icon;
  final int hargaMinimum;

  const OrderKategori({
    required this.id,
    required this.nama,
    this.icon,
    required this.hargaMinimum,
  });

  factory OrderKategori.fromJson(Map<String, dynamic> json) {
    return OrderKategori(
      id: (json['id'] as num).toInt(),
      nama: (json['nama'] ?? '') as String,
      icon: json['icon'] as String?,
      hargaMinimum: (json['harga_minimum'] as num?)?.toInt() ?? 0,
    );
  }
}

class BiddingOrder {
  final String uuid;
  final String status; // pending | sepakat | berjalan | selesai | batal
  final OrderKategori kategori;
  final String? title;
  final String? deskripsi;
  final dynamic rincian;
  final int hargaAjuan;
  final int? hargaSepakat;
  final double komisi;
  final String? metodeBayar;
  final DateTime? timeoutAt;
  final DateTime? matchedAt;
  final DateTime? pinConfirmedAt;
  final DateTime? batalAt;
  final String? batalReason;
  final DateTime? createdAt;
  final double lokasiLat;
  final double lokasiLng;
  final String alamat;
  final String? pin;
  final ZashaInfo? zasha;

  const BiddingOrder({
    required this.uuid,
    required this.status,
    required this.kategori,
    this.title,
    this.deskripsi,
    this.rincian,
    required this.hargaAjuan,
    this.hargaSepakat,
    required this.komisi,
    this.metodeBayar,
    this.timeoutAt,
    this.matchedAt,
    this.pinConfirmedAt,
    this.batalAt,
    this.batalReason,
    this.createdAt,
    required this.lokasiLat,
    required this.lokasiLng,
    required this.alamat,
    this.pin,
    this.zasha,
  });

  bool get isPending => status == 'pending';
  bool get isSepakat => status == 'sepakat';
  bool get isFinal =>
      status == 'selesai' || status == 'batal' || status == 'expired';

  factory BiddingOrder.fromJson(Map<String, dynamic> json) {
    return BiddingOrder(
      uuid: json['uuid'] as String,
      status: (json['status'] ?? 'pending') as String,
      kategori: OrderKategori.fromJson(
        json['kategori'] as Map<String, dynamic>,
      ),
      title: json['title'] as String?,
      deskripsi: json['deskripsi'] as String?,
      rincian: json['rincian'],
      hargaAjuan: (json['harga_ajuan'] as num).toInt(),
      hargaSepakat: (json['harga_sepakat'] as num?)?.toInt(),
      komisi: _toDouble(json['komisi']),
      metodeBayar: json['metode_bayar'] as String?,
      timeoutAt: _parseDate(json['timeout_at']),
      matchedAt: _parseDate(json['matched_at']),
      pinConfirmedAt: _parseDate(json['pin_confirmed_at']),
      batalAt: _parseDate(json['batal_at']),
      batalReason: json['batal_reason'] as String?,
      createdAt: _parseDate(json['created_at']),
      lokasiLat: _toDouble(json['lokasi_lat']),
      lokasiLng: _toDouble(json['lokasi_lng']),
      alamat: (json['alamat'] ?? '') as String,
      pin: json['pin'] as String?,
      zasha: json['zasha'] == null
          ? null
          : ZashaInfo.fromJson(json['zasha'] as Map<String, dynamic>),
    );
  }

  static double _toDouble(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }
}
