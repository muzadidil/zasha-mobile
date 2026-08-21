import 'zasha_info.dart';

class OrderKategori {
  final int id;
  final String nama;
  final String? icon;
  final int hargaMinimum;
  // 'jastip' | 'ojek' | 'kurir' | null (kategori Umum). Dipakai untuk
  // caption kartu PIN pertama — jastip/ojek pakai gerbang 4-digit
  // verbal-only (case 14), selain itu 6-digit tervalidasi.
  final String? tipeLokasi;

  const OrderKategori({
    required this.id,
    required this.nama,
    this.icon,
    required this.hargaMinimum,
    this.tipeLokasi,
  });

  bool get isJastipAtauOjek => tipeLokasi == 'jastip' || tipeLokasi == 'ojek';

  factory OrderKategori.fromJson(Map<String, dynamic> json) {
    return OrderKategori(
      id: (json['id'] as num).toInt(),
      nama: (json['nama'] ?? '') as String,
      icon: json['icon'] as String?,
      hargaMinimum: (json['harga_minimum'] as num?)?.toInt() ?? 0,
      tipeLokasi: json['tipe_lokasi'] as String?,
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

/// Satu item rincian belanja di dalam satu titik pickup (jastip
/// multi-lokasi) — backend: `BiddingPresenter::order()`, field
/// `pickups[].items[]`. `status` = `statusEfektif()` server (string, sudah
/// resolve lazy-timeout, misal 'menunggu' | 'dikunci' | 'sepakat').
class PickupItem {
  final int id;
  final String namaItem;
  final int qty;
  final int hargaSatuan;
  final int subtotal;
  final int urutan;
  final String status;
  final DateTime? koreksiExpiredAt;

  const PickupItem({
    required this.id,
    required this.namaItem,
    required this.qty,
    required this.hargaSatuan,
    required this.subtotal,
    required this.urutan,
    required this.status,
    this.koreksiExpiredAt,
  });

  factory PickupItem.fromJson(Map<String, dynamic> json) {
    return PickupItem(
      id: (json['id'] as num).toInt(),
      namaItem: (json['nama_item'] ?? '') as String,
      qty: (json['qty'] as num?)?.toInt() ?? 0,
      hargaSatuan: (json['harga_satuan'] as num?)?.toInt() ?? 0,
      subtotal: (json['subtotal'] as num?)?.toInt() ?? 0,
      urutan: (json['urutan'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? '') as String,
      koreksiExpiredAt: BiddingOrder._parseDate(json['koreksi_expired_at']),
    );
  }

  PickupItem copyWith({
    int? hargaSatuan,
    int? subtotal,
    String? status,
    DateTime? koreksiExpiredAt,
  }) {
    return PickupItem(
      id: id,
      namaItem: namaItem,
      qty: qty,
      hargaSatuan: hargaSatuan ?? this.hargaSatuan,
      subtotal: subtotal ?? this.subtotal,
      urutan: urutan,
      status: status ?? this.status,
      koreksiExpiredAt: koreksiExpiredAt ?? this.koreksiExpiredAt,
    );
  }
}

/// Satu titik pickup jastip multi-lokasi — backend: `BiddingPresenter::
/// order()`, field `pickups[]` (dari tabel `order_jastip_pickups`).
/// STATIS sepanjang order berjalan (immutable lokasi, lihat catatan di
/// `BiddingOrder.pickups` soal kenapa ini WAJIB dipisah dari `mitraLocation`
/// posisi live mitra — jangan sampai satu update field yang lain).
class PickupPoint {
  final int id;
  final String alamat;
  final double lat;
  final double lng;
  final int urutan;
  final DateTime? visitedAt;
  final List<PickupItem> items;
  final int totalItems;

  const PickupPoint({
    required this.id,
    required this.alamat,
    required this.lat,
    required this.lng,
    required this.urutan,
    this.visitedAt,
    this.items = const [],
    this.totalItems = 0,
  });

  factory PickupPoint.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return PickupPoint(
      id: (json['id'] as num).toInt(),
      alamat: (json['alamat'] ?? '') as String,
      lat: BiddingOrder._toDouble(json['lat']),
      lng: BiddingOrder._toDouble(json['lng']),
      urutan: (json['urutan'] as num?)?.toInt() ?? 0,
      visitedAt: BiddingOrder._parseDate(json['visited_at']),
      items: rawItems is List
          ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(PickupItem.fromJson)
              .toList(growable: false)
          : const [],
      totalItems: (json['total_items'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Satu titik jemput (warung) untuk order jastip KATALOG — case-28.
///
/// Satu toko boleh punya banyak warung, jadi 1 order bisa perlu mampir ke
/// beberapa lokasi fisik. Diturunkan backend dari `warung_id` tiap item
/// (`JastipTitikJemputService`), BUKAN dari [PickupPoint] milik Jastip
/// Custom — dua jalur data yang sengaja dipisah.
class JastipTitikJemput {
  /// Penanda titik dari backend: 'w{warung_id}' atau 'toko'.
  final String kunci;
  final int? warungId;
  final String? warungNama;
  final String? alamat;
  final double lat;
  final double lng;
  final int urutan;

  /// Null = kurir belum menandai mampir ke titik ini (case-28).
  final DateTime? visitedAt;

  const JastipTitikJemput({
    required this.kunci,
    required this.lat,
    required this.lng,
    required this.urutan,
    this.warungId,
    this.warungNama,
    this.alamat,
    this.visitedAt,
  });

  bool get sudahMampir => visitedAt != null;

  String get label =>
      warungNama ?? (warungId != null ? 'Warung #$warungId' : 'Toko');

  /// Null kalau koordinatnya tidak lengkap — titik begitu tidak berguna
  /// untuk peta dan JANGAN dipaksa jadi 0,0 (marker di tengah laut).
  static JastipTitikJemput? fromJson(Map<String, dynamic> json) {
    final lat = (json['lat'] as num?)?.toDouble();
    final lng = (json['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;

    return JastipTitikJemput(
      kunci: (json['kunci'] ?? '') as String,
      warungId: (json['warung_id'] as num?)?.toInt(),
      warungNama: json['warung_nama'] as String?,
      alamat: json['alamat'] as String?,
      lat: lat,
      lng: lng,
      urutan: (json['urutan'] as num?)?.toInt() ?? 0,
      visitedAt: BiddingOrder._parseDate(json['visited_at']),
    );
  }
}

/// Satu item produk katalog di dalam order Jastip (case-19) — versi TYPED
/// dari data yang sebelumnya cuma masuk `BiddingOrder.rincian` (dynamic,
/// diparse ad-hoc jadi `_ItemVm` di jastip_order_screen.dart tanpa id/
/// status ajuan). Dipakai KHUSUS untuk banner koreksi harga kurir — beda
/// dari [PickupItem] (Jastip Custom, case-32): field beda nama
/// (`produk_id`/`warung_id` vs teks bebas), endpoint kunci/tolak beda.
class JastipItemRef {
  final int id;
  final int? produkId;
  final int? warungId;
  final String nama;
  final String? fotoUrl;
  final int qty;
  final int harga;
  final int subtotal;
  final int? hargaAjuan;
  final String? statusAjuan;
  final DateTime? koreksiExpiredAt;

  const JastipItemRef({
    required this.id,
    required this.nama,
    required this.qty,
    required this.harga,
    required this.subtotal,
    this.produkId,
    this.warungId,
    this.fotoUrl,
    this.hargaAjuan,
    this.statusAjuan,
    this.koreksiExpiredAt,
  });

  /// Status efektif — lazy-expiry SAMA seperti backend
  /// (OrderJastipItem::statusEfektif()): 'pending' yang koreksiExpiredAt
  /// sudah lewat dianggap 'dikunci' otomatis.
  String? get statusAjuanEfektif {
    if (statusAjuan == 'pending' &&
        koreksiExpiredAt != null &&
        DateTime.now().isAfter(koreksiExpiredAt!)) {
      return 'dikunci';
    }
    return statusAjuan;
  }

  bool get ajuanMasihPending => statusAjuanEfektif == 'pending';

  factory JastipItemRef.fromJson(Map<String, dynamic> json) {
    return JastipItemRef(
      id: (json['id'] as num?)?.toInt() ?? 0,
      produkId: (json['produk_id'] as num?)?.toInt(),
      warungId: (json['warung_id'] as num?)?.toInt(),
      nama: (json['nama'] ?? '') as String,
      fotoUrl: json['foto_url'] as String?,
      qty: (json['qty'] as num?)?.toInt() ?? 0,
      harga: (json['harga'] as num?)?.toInt() ?? 0,
      subtotal: (json['subtotal'] as num?)?.toInt() ?? 0,
      hargaAjuan: (json['harga_ajuan'] as num?)?.toInt(),
      statusAjuan: json['status_ajuan'] as String?,
      koreksiExpiredAt: BiddingOrder._parseDate(json['koreksi_expired_at']),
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
  // Case-19 — versi TYPED dari `rincian` untuk order katalog SAJA (null
  // untuk Jastip Custom/bidding biasa yang tidak punya jastip_items).
  // Dipakai banner koreksi harga — JANGAN dipakai untuk render rincian
  // biasa, `rincian`/`_ItemVm` yang sudah ada tetap sumber tampilan utama
  // supaya tidak dobel-refactor di luar scope case-19.
  final List<JastipItemRef>? jastipItems;

  /// Case-28 — semua titik jemput (warung) order katalog. Null untuk order
  /// non-katalog / backend lama; peta jatuh balik ke alamat_pickup tunggal.
  final List<JastipTitikJemput>? titikJemput;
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

  /// PIN handover (Jastip multi-lokasi, gerbang serah terima KEDUA) — 4
  /// digit, TAMPILAN SAJA, TIDAK PERNAH divalidasi backend. Kolom
  /// TERPISAH dari [pin] (PIN pertama, 6-digit, tervalidasi) — sengaja
  /// dipisah supaya dua mekanisme ini tidak pernah tertukar. Null sampai
  /// mitra check-in titik pickup terakhir. Lihat
  /// prompts/koreksi-2-handover-pin-masih-salah.md.
  final String? pinHandover;
  final ZashaInfo? zasha;
  final MitraLocation? mitraLocation;
  final JastipTokoRef? jastipToko;
  final TitikLokasi? titikLokasi;

  /// Titik-titik pickup jastip multi-lokasi (>1 = multi-pickup aktif) —
  /// backend: `BiddingPresenter::order()`, field `pickups[]`. Null untuk
  /// order non-jastip atau jastip 1-titik lama.
  ///
  /// STATIS — WAJIB tidak pernah ter-overwrite oleh update posisi live
  /// mitra (`mitraLocation`). `copyWith` di bawah TIDAK punya parameter
  /// `pickups` sama sekali, jadi tiap panggilan copyWith (termasuk dari
  /// `MitraLocationUpdatedEvent` handler) otomatis mempertahankan nilai
  /// lama lewat body constructor `pickups: pickups` (bukan parameter) —
  /// lihat §4.2 master spec soal kenapa 2 state ini wajib terpisah.
  final List<PickupPoint>? pickups;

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
    this.jastipItems,
    this.titikJemput,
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
    this.pinHandover,
    this.zasha,
    this.mitraLocation,
    this.jastipToko,
    this.titikLokasi,
    this.pickups,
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
      titikJemput: json['titik_jemput'] is List
          ? (json['titik_jemput'] as List)
              .whereType<Map<String, dynamic>>()
              .map(JastipTitikJemput.fromJson)
              .whereType<JastipTitikJemput>()
              .toList(growable: false)
          : null,
      jastipItems: json['jastip_items'] is List
          ? (json['jastip_items'] as List)
              .whereType<Map<String, dynamic>>()
              .map(JastipItemRef.fromJson)
              .toList(growable: false)
          : null,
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
      pinHandover: json['pin_handover'] as String?,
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
      pickups: json['pickups'] is List
          ? (json['pickups'] as List)
              .whereType<Map<String, dynamic>>()
              .map(PickupPoint.fromJson)
              .toList(growable: false)
          : null,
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
    String? pinHandover,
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
      pinHandover: pinHandover ?? this.pinHandover,
      zasha: zasha ?? this.zasha,
      mitraLocation: mitraLocation ?? this.mitraLocation,
      jastipToko: jastipToko,
      titikLokasi: titikLokasi,
      // SENGAJA tidak ada parameter `pickups` di copyWith() — titik pickup
      // statis, tidak pernah dipatch lewat event live (MitraLocationUpdated
      // dkk). Kalau perlu update item terkunci, pakai
      // `withPickupItemLocked()` di bawah, bukan copyWith.
      pickups: pickups,
      alamatPickupLat: alamatPickupLat,
      alamatPickupLng: alamatPickupLng,
      menungguKurir: menungguKurir,
      pesananDibawa: pesananDibawa ?? this.pesananDibawa,
    );
  }

  /// Patch lokal satu `PickupItem` (dipakai setelah customer sukses "Kunci"
  /// harga koreksi via `kunciPickupItem` — lihat matched_screen.dart) tanpa
  /// full re-fetch /status. Cuma item bersangkutan yang diganti; sisanya
  /// (termasuk `pickups` titik statis lain) apa adanya.
  BiddingOrder withPickupItemLocked({
    required int itemId,
    required int hargaSatuanBaru,
    required String statusBaru,
  }) {
    if (pickups == null) return this;
    final newPickups = [
      for (final p in pickups!)
        PickupPoint(
          id: p.id,
          alamat: p.alamat,
          lat: p.lat,
          lng: p.lng,
          urutan: p.urutan,
          visitedAt: p.visitedAt,
          totalItems: p.totalItems,
          items: [
            for (final it in p.items)
              if (it.id == itemId)
                it.copyWith(
                  hargaSatuan: hargaSatuanBaru,
                  subtotal: hargaSatuanBaru * it.qty,
                  status: statusBaru,
                )
              else
                it,
          ],
        ),
    ];
    return BiddingOrder(
      id: id,
      uuid: uuid,
      status: status,
      kategori: kategori,
      title: title,
      deskripsi: deskripsi,
      rincian: rincian,
      hargaAjuan: hargaAjuan,
      hargaSepakat: hargaSepakat,
      komisi: komisi,
      metodeBayar: metodeBayar,
      timeoutAt: timeoutAt,
      matchedAt: matchedAt,
      pinConfirmedAt: pinConfirmedAt,
      batalAt: batalAt,
      batalReason: batalReason,
      createdAt: createdAt,
      jadwalMulai: jadwalMulai,
      lokasiLat: lokasiLat,
      lokasiLng: lokasiLng,
      alamat: alamat,
      pin: pin,
      pinHandover: pinHandover,
      zasha: zasha,
      mitraLocation: mitraLocation,
      jastipToko: jastipToko,
      titikLokasi: titikLokasi,
      pickups: newPickups,
      alamatPickupLat: alamatPickupLat,
      alamatPickupLng: alamatPickupLng,
      menungguKurir: menungguKurir,
      pesananDibawa: pesananDibawa,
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
