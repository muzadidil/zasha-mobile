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

/// Toko jastip asal order — non-null hanya untuk order kategori Jastip
/// (backend: `BiddingPresenter::order()`, field `jastip_toko`). Null untuk
/// order kategori Umum.
class JastipTokoRef {
  final int id;
  final String nama;
  final double lat;
  final double lng;

  const JastipTokoRef({
    required this.id,
    required this.nama,
    required this.lat,
    required this.lng,
  });

  factory JastipTokoRef.fromJson(Map<String, dynamic> json) {
    return JastipTokoRef(
      id: (json['id'] as num).toInt(),
      nama: (json['nama'] ?? '') as String,
      lat: BiddingOrder._toDouble(json['lat']),
      lng: BiddingOrder._toDouble(json['lng']),
    );
  }
}

/// Satu titik lokasi (alamat + koord) — dipakai TitikLokasi di bawah.
class TitikPoint {
  final String alamat;
  final double lat;
  final double lng;

  const TitikPoint({required this.alamat, required this.lat, required this.lng});

  factory TitikPoint.fromJson(Map<String, dynamic> json) {
    return TitikPoint(
      alamat: (json['alamat'] ?? '') as String,
      lat: BiddingOrder._toDouble(json['lat']),
      lng: BiddingOrder._toDouble(json['lng']),
    );
  }
}

/// Detail 3-titik (ojek/jastip/kurir) — backend: `BiddingPresenter::order()`,
/// field `titik_lokasi`. Null untuk kategori biasa / legacy alamat_pickup.
/// `jemput` + `kedua` immutable sepanjang order berjalan (BUKAN posisi live
/// mitra — itu di `mitraLocation` terpisah) — lihat
/// docs/rencana/refactor-3-titik-jastip-ojek.md §1 soal kenapa keduanya
/// wajib dipisah, jangan sampai tertukar.
class TitikLokasi {
  final String tipe;
  final TitikPoint jemput;
  final TitikPoint kedua;

  const TitikLokasi({required this.tipe, required this.jemput, required this.kedua});

  factory TitikLokasi.fromJson(Map<String, dynamic> json) {
    return TitikLokasi(
      tipe: (json['tipe'] ?? '') as String,
      jemput: TitikPoint.fromJson(json['jemput'] as Map<String, dynamic>),
      kedua: TitikPoint.fromJson(json['kedua'] as Map<String, dynamic>),
    );
  }
}

/// Lokasi live mitra yang lagi menuju pelanggan. Backend kirim payload ini
/// hanya pas order.status='sepakat' (mitra sudah ambil + lagi sampling GPS).
/// Kalau mitra belum kirim posisi, field-nya null di response.
class MitraLocation {
  final double lat;
  final double lng;
  final DateTime? updatedAt;

  const MitraLocation({
    required this.lat,
    required this.lng,
    this.updatedAt,
  });

  factory MitraLocation.fromJson(Map<String, dynamic> json) {
    return MitraLocation(
      lat: BiddingOrder._toDouble(json['lat']),
      lng: BiddingOrder._toDouble(json['lng']),
      updatedAt: BiddingOrder._parseDate(json['updated_at']),
    );
  }
}

class BiddingOrder {
  /// Integer primary key dari backend. Dipakai oleh endpoint chat
  /// (`/v1/chat/{order}/...` + channel `private-chat.order.{id}`) yang
  /// pakai numeric ID, bukan uuid. Default 0 kalau backend tidak kirim
  /// — UI yang butuh chat harus cek `id > 0` sebelum buka.
  final int id;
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

  /// Jadwal pelaksanaan/acara (kategori `butuh_jadwal`, mis. travel/charter).
  /// Backend: `BiddingPresenter`, field `jadwal_mulai` (ISO8601, nullable).
  final DateTime? jadwalMulai;
  final double lokasiLat;
  final double lokasiLng;
  final String alamat;
  final String? pin;
  final ZashaInfo? zasha;
  final MitraLocation? mitraLocation;
  final JastipTokoRef? jastipToko;
  final TitikLokasi? titikLokasi;

  /// Titik pickup SEBENARNYA untuk order Jastip Produk (katalog) —
  /// backend: `BiddingPresenter::order()`, field `alamat_pickup_lat/lng`.
  /// Untuk order multi-warung, ini adalah warung ANCHOR (warung terjauh
  /// dari pelanggan di antara semua produk di keranjang, dihitung
  /// `JastipMultiWarungOngkirService::anchor()`) — BUKAN lokasi akun toko
  /// (`jastipToko.lat/lng`), yang bisa beda jauh dari warung asal produk.
  /// Null untuk order lama sebelum field ini ada di backend, atau kategori
  /// non-jastip — pemakai (mis. peta tracking) harus fallback ke jastipToko.
  final double? alamatPickupLat;
  final double? alamatPickupLng;

  /// Order toko sudah dilempar ke kurir lain (pemilik toko sedang mengantar
  /// order lain) tapi belum ada kurir yang mengambil.
  ///
  /// Status DB tetap `nego`, jadi tanpa flag ini layar akan menampilkan lagi
  /// tombol Terima/Tolak Ongkir seolah tawarannya belum direspons — padahal
  /// pelanggan sudah menekan Terima. Backend: `BiddingPresenter.menunggu_kurir`.
  final bool menungguKurir;

  /// Berapa pesanan yang sedang dibawa mitra/kurir ini SEKALIGUS (multi-order
  /// satu toko — kurir menunggu di toko lalu menerima pesanan tambahan dari
  /// toko yang sama, diantar satu per satu ala kurir JNT).
  ///
  /// Dipakai untuk label "Kurir membawa N pesanan" supaya pelanggan yang
  /// diantar belakangan tidak panik melihat kurirnya menjauh di peta.
  /// SENGAJA bukan nomor antrean — kurir bebas memilih urutan antar sesuai
  /// kondisi jalan, jadi nomor apa pun pasti sering meleset.
  ///
  /// 1 = normal (cuma pesanan ini). Backend hanya mengirim saat status
  /// sepakat/berjalan; absent/lama → default 1 (perilaku lama).
  final int pesananDibawa;

  const BiddingOrder({
    this.id = 0,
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
    this.jadwalMulai,
    required this.lokasiLat,
    required this.lokasiLng,
    required this.alamat,
    this.pin,
    this.zasha,
    this.mitraLocation,
    this.jastipToko,
    this.titikLokasi,
    this.alamatPickupLat,
    this.alamatPickupLng,
    this.menungguKurir = false,
    this.pesananDibawa = 1,
  });

  // ── Status canonical (sumber: backend Order model) ──────────────────────
  // Legacy FCFS:
  static const String statusPending  = 'pending';
  // Bidding lifecycle:
  static const String statusMencari  = 'mencari';
  static const String statusNego     = 'nego';
  static const String statusSepakat  = 'sepakat';
  static const String statusBerjalan = 'berjalan';
  static const String statusSelesai  = 'selesai';
  static const String statusBatal    = 'batal';
  static const String statusExpired  = 'expired';

  /// Order masih menerima offer baru dari mitra — polling tetap jalan.
  bool get isBiddable =>
      status == statusMencari || status == statusNego;

  bool get isSepakat  => status == statusSepakat;
  bool get isBerjalan => status == statusBerjalan;

  /// True kalau order ini kategori Jastip (belanja/titip beli dari toko),
  /// bukan kategori Umum.
  bool get isJastip => jastipToko != null;

  /// Order sudah selesai / dibatalkan / expired — polling stop, tidak akan
  /// berubah status lagi.
  bool get isFinal =>
      status == statusSelesai ||
      status == statusBatal ||
      status == statusExpired;

  factory BiddingOrder.fromJson(Map<String, dynamic> json) {
    return BiddingOrder(
      id: (json['id'] as num?)?.toInt() ?? 0,
      uuid: json['uuid'] as String,
      status: (json['status'] ?? 'pending') as String,
      kategori: OrderKategori.fromJson(
        json['kategori'] as Map<String, dynamic>,
      ),
      title: json['title'] as String?,
      deskripsi: json['deskripsi'] as String?,
      rincian: json['rincian'] ?? json['jastip_items'],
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
      jadwalMulai: _parseDate(json['jadwal_mulai']),
      lokasiLat: _toDouble(json['lokasi_lat']),
      lokasiLng: _toDouble(json['lokasi_lng']),
      alamat: (json['alamat'] ?? '') as String,
      pin: json['pin'] as String?,
      zasha: json['zasha'] == null
          ? null
          : ZashaInfo.fromJson(json['zasha'] as Map<String, dynamic>),
      mitraLocation: json['mitra_location'] == null
          ? null
          : MitraLocation.fromJson(
              json['mitra_location'] as Map<String, dynamic>,
            ),
      jastipToko: json['jastip_toko'] == null
          ? null
          : JastipTokoRef.fromJson(
              json['jastip_toko'] as Map<String, dynamic>,
            ),
      titikLokasi: json['titik_lokasi'] == null
          ? null
          : TitikLokasi.fromJson(json['titik_lokasi'] as Map<String, dynamic>),
      alamatPickupLat: json['alamat_pickup_lat'] == null
          ? null
          : _toDouble(json['alamat_pickup_lat']),
      alamatPickupLng: json['alamat_pickup_lng'] == null
          ? null
          : _toDouble(json['alamat_pickup_lng']),
      // Absent di backend lama → false (perilaku lama, tidak ada jalur kurir).
      menungguKurir: json['menunggu_kurir'] == true,
      // Absent (backend lama / status di luar sepakat-berjalan) → 1 = normal.
      // Clamp minimal 1 supaya UI tidak pernah menampilkan "0 pesanan".
      pesananDibawa: ((json['pesanan_dibawa'] as num?)?.toInt() ?? 1)
          .clamp(1, 999),
    );
  }

  /// Partial patch — dipakai consumer Pusher event untuk update field tanpa
  /// re-fetch dari server (mis. MitraLocationUpdated → cuma mitraLocation,
  /// OrderStatusChanged → cuma status + matchedAt + zasha).
  ///
  /// LIMITATION: nullable field pakai `?? this.field` jadi gak bisa null-out
  /// existing value lewat copyWith. Tidak relevan untuk Pusher flow saat ini
  /// (semua event monotonik: status maju, mitraLocation makin akurat). Kalau
  /// nanti perlu clear-to-null, refetch /status aja (full reload).
  BiddingOrder copyWith({
    String? status,
    int? hargaSepakat,
    DateTime? matchedAt,
    DateTime? pinConfirmedAt,
    DateTime? batalAt,
    String? batalReason,
    String? pin,
    ZashaInfo? zasha,
    MitraLocation? mitraLocation,
    int? pesananDibawa,
  }) {
    return BiddingOrder(
      id: id,
      uuid: uuid,
      status: status ?? this.status,
      kategori: kategori,
      title: title,
      deskripsi: deskripsi,
      rincian: rincian,
      hargaAjuan: hargaAjuan,
      hargaSepakat: hargaSepakat ?? this.hargaSepakat,
      komisi: komisi,
      metodeBayar: metodeBayar,
      timeoutAt: timeoutAt,
      matchedAt: matchedAt ?? this.matchedAt,
      pinConfirmedAt: pinConfirmedAt ?? this.pinConfirmedAt,
      batalAt: batalAt ?? this.batalAt,
      batalReason: batalReason ?? this.batalReason,
      createdAt: createdAt,
      jadwalMulai: jadwalMulai,
      lokasiLat: lokasiLat,
      lokasiLng: lokasiLng,
      alamat: alamat,
      pin: pin ?? this.pin,
      zasha: zasha ?? this.zasha,
      mitraLocation: mitraLocation ?? this.mitraLocation,
      jastipToko: jastipToko,
      titikLokasi: titikLokasi,
      alamatPickupLat: alamatPickupLat,
      alamatPickupLng: alamatPickupLng,
      menungguKurir: menungguKurir,
      pesananDibawa: pesananDibawa ?? this.pesananDibawa,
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
