import 'package:flutter/material.dart';

/// Opsi dropdown jenis di form order (mis. Charter Mobil: "Avanza/Xenia"
/// vs "Elf"). Diisi admin per kategori via Filament. Kosong = kategori
/// tanpa dropdown, item rincian langsung tampil semua.
class KategoriRincianVarian {
  final int id;
  final String nama;

  const KategoriRincianVarian({required this.id, required this.nama});

  factory KategoriRincianVarian.fromJson(Map<String, dynamic> json) {
    return KategoriRincianVarian(
      id: (json['id'] as num).toInt(),
      nama: (json['nama'] ?? '') as String,
    );
  }
}

/// Item template rincian harga per kategori (diisi admin, bukan mitra —
/// saat pelanggan post order mitranya belum ada, bidding). `varianId` null
/// = item selalu tampil; terisi = hanya saat varian itu dipilih.
class KategoriRincianItem {
  final int id;
  final int? varianId;
  final String nama;
  final int hargaMinimum;
  final String satuan; // "hari" / "jam" / "unit" — label stepper jumlah

  const KategoriRincianItem({
    required this.id,
    this.varianId,
    required this.nama,
    required this.hargaMinimum,
    required this.satuan,
  });

  factory KategoriRincianItem.fromJson(Map<String, dynamic> json) {
    return KategoriRincianItem(
      id: (json['id'] as num).toInt(),
      varianId: (json['varian_id'] as num?)?.toInt(),
      nama: (json['nama'] ?? '') as String,
      hargaMinimum: (json['harga_minimum'] as num?)?.toInt() ?? 0,
      satuan: (json['satuan'] ?? '') as String,
    );
  }
}

class Kategori {
  final int id;
  final String nama;
  final String slug;
  final int hargaMinimum;

  /// Kategori jastip-style (mis. titip-beli) butuh alamat pickup terpisah
  /// dari alamat tujuan. Default `false` kalau backend belum kirim field —
  /// form jalan kayak biasa.
  final bool butuhAlamatPickup;

  /// Server bisa hitung estimasi harga dari jarak pickup → tujuan
  /// (`POST /v1/pelanggan/order/estimasi-harga`). Default `false`.
  final bool estimasiHargaAktif;

  /// Tarif Rp per km untuk preview UI. 0 = tidak ada.
  final int tarifPerKm;

  /// Label kartu titik A saat [butuhAlamatPickup] true (mis. ojek: "Jemput
  /// Saya Di"). Null = fallback copy default jastip ("Alamat Pickup").
  final String? labelAlamatPickup;

  /// Label field alamat utama saat [butuhAlamatPickup] true (mis. ojek:
  /// "Antar Ke"). Null = fallback copy default jastip.
  final String? labelAlamatTujuan;

  /// Mekanisme lokasi dua-titik BARU (data-driven, lihat CLAUDE.md §7.1.1) —
  /// null = kategori 1-titik biasa, `'ojek'` = jemput+tujuan, `'jastip'` /
  /// `'kurir'` = jemput+antar. MUTUALLY EXCLUSIVE dengan [butuhAlamatPickup]
  /// (mekanisme lama) — satu kategori cuma pakai salah satu, jangan pernah
  /// keduanya sekaligus.
  final String? tipeLokasi;

  /// Jumlah mitra aktif yang melayani kategori ini (dari backend).
  final int mitraCount;

  /// Jumlah order yang pernah dibuat di kategori ini (dari backend).
  final int orderCount;

  /// Form order tampilkan field tanggal & jam acara (travel/charter perlu,
  /// desain tidak). Default `false` kalau backend belum kirim field.
  final bool butuhJadwal;

  /// `true` = tombol minus harga tawaran aktif, boleh turun di bawah total
  /// template (harga template cuma patokan pasaran — charter/travel).
  /// `false` = total template jadi lantai, pelanggan cuma bisa naik
  /// (anti tawar ngawur, mis. kuli ditawar 5.000).
  final bool bolehTawarBawah;

  /// Judul dropdown varian rincian (mis. "Jenis Mobil"). Null = tanpa label
  /// khusus (fallback UI "Pilih Jenis").
  final String? labelVarian;

  final List<KategoriRincianVarian> rincianVarians;
  final List<KategoriRincianItem> rincianItems;

  /// URL gambar icon (WebP, upload admin via Filament). Null = belum
  /// diupload, tampilan fallback ke [icon] (Material icon lokal).
  final String? iconImageUrl;

  /// Kategori punya template rincian harga (diisi admin) — form order render
  /// ceklis item + stepper jumlah, bukan tabel manual.
  bool get hasTemplateRincian => rincianItems.isNotEmpty;

  const Kategori({
    required this.id,
    required this.nama,
    required this.slug,
    required this.hargaMinimum,
    this.butuhAlamatPickup = false,
    this.estimasiHargaAktif = false,
    this.tarifPerKm = 0,
    this.labelAlamatPickup,
    this.labelAlamatTujuan,
    this.tipeLokasi,
    this.mitraCount = 0,
    this.orderCount = 0,
    this.butuhJadwal = false,
    this.bolehTawarBawah = false,
    this.labelVarian,
    this.rincianVarians = const [],
    this.rincianItems = const [],
    this.iconImageUrl,
  });

  factory Kategori.fromJson(Map<String, dynamic> json) {
    return Kategori(
      id: (json['id'] as num).toInt(),
      nama: (json['nama'] ?? '') as String,
      slug: (json['slug'] ?? '') as String,
      hargaMinimum: (json['harga_minimum'] as num?)?.toInt() ?? 0,
      butuhAlamatPickup: json['butuh_alamat_pickup'] == true,
      estimasiHargaAktif: json['estimasi_harga_aktif'] == true,
      tarifPerKm: (json['tarif_per_km'] as num?)?.toInt() ?? 0,
      labelAlamatPickup: (json['label_alamat_pickup'] as String?)?.trim().isEmpty ?? true
          ? null
          : (json['label_alamat_pickup'] as String).trim(),
      labelAlamatTujuan: (json['label_alamat_tujuan'] as String?)?.trim().isEmpty ?? true
          ? null
          : (json['label_alamat_tujuan'] as String).trim(),
      tipeLokasi: (json['tipe_lokasi'] as String?)?.trim().isEmpty ?? true
          ? null
          : (json['tipe_lokasi'] as String).trim(),
      mitraCount: (json['mitra_count'] as num?)?.toInt() ?? 0,
      orderCount: (json['order_count'] as num?)?.toInt() ?? 0,
      butuhJadwal: json['butuh_jadwal'] == true,
      bolehTawarBawah: json['boleh_tawar_bawah'] == true,
      labelVarian: (json['label_varian'] as String?)?.trim().isEmpty ?? true
          ? null
          : (json['label_varian'] as String).trim(),
      rincianVarians: (json['rincian_varians'] as List? ?? const [])
          .whereType<Map>()
          .map((e) =>
              KategoriRincianVarian.fromJson(e.cast<String, dynamic>()))
          .toList(growable: false),
      rincianItems: (json['rincian_items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => KategoriRincianItem.fromJson(e.cast<String, dynamic>()))
          .toList(growable: false),
      iconImageUrl: (json['icon_image_url'] as String?)?.trim().isEmpty ?? true
          ? null
          : (json['icon_image_url'] as String).trim(),
    );
  }

  IconData get icon => kSlugToIcon[slug] ?? Icons.category_rounded;
}

const Map<String, IconData> kSlugToIcon = {
  'pindahan':           Icons.local_shipping_rounded,
  'tukang_bangunan':    Icons.handyman_rounded,
  'bersih_rumah':       Icons.cleaning_services_rounded,
  'jasa_coding':        Icons.code_rounded,
  'jasa_desain':        Icons.palette_rounded,
  'jasa_tulis':         Icons.edit_note_rounded,
  'servis_hp_laptop':   Icons.devices_rounded,
  'servis_elektronik':  Icons.electrical_services_rounded,
  'pijat':              Icons.spa_rounded,
  'lainnya':            Icons.more_horiz_rounded,
};

/// Derive slug dari nama kategori. Backend convention: lowercase + replace
/// spasi / slash / ampersand jadi `_`, collapse repeated `_`, trim edges.
/// Contoh: "Servis HP/Laptop" → "servis_hp_laptop" (match backend slug).
///
/// Helper publik supaya layar yang hanya punya `nama` (mis. riwayat order,
/// dimana `kategori` embedded di BiddingOrder tidak include slug) bisa
/// lookup IconData lewat `iconForKategori`.
String slugifyKategori(String nama) {
  return nama
      .toLowerCase()
      .replaceAll(RegExp(r'[/\s&]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
}

/// Lookup `IconData` Material untuk kategori. Pakai slug kalau ada, kalau
/// gak fallback ke slugify(nama). Fallback terakhir `Icons.category_rounded`.
/// Konsisten dengan `Kategori.icon` getter (`kSlugToIcon[slug]`).
IconData iconForKategori({String? slug, String? nama}) {
  if (slug != null && slug.isNotEmpty) {
    final hit = kSlugToIcon[slug];
    if (hit != null) return hit;
  }
  if (nama != null && nama.isNotEmpty) {
    final hit = kSlugToIcon[slugifyKategori(nama)];
    if (hit != null) return hit;
  }
  return Icons.category_rounded;
}

/// Render icon kategori: gambar upload admin (WebP) kalau ada, kalau tidak
/// fallback ke Material icon lokal ([kSlugToIcon]). Dipakai di semua layar
/// yang sebelumnya cuma `Icon(kategori.icon)`.
class KategoriIconWidget extends StatelessWidget {
  final Kategori kategori;
  final double size;
  final Color color;

  const KategoriIconWidget({
    super.key,
    required this.kategori,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final url = kategori.iconImageUrl;
    // Ikon Material fallback dipakai ~72% dari `size` (bukan full) —
    // glyph Material biasanya sudah punya bounding box penuh persegi,
    // jadi kalau dipaksa 100% jadi mepet ke tepi kotak.
    if (url == null) {
      return Icon(kategori.icon, size: size * 0.72, color: color);
    }
    // BoxFit.contain (bukan cover) — admin upload campuran PNG solid dan
    // PNG transparan dengan rasio tidak selalu 1:1. Contain menjamin
    // gambar selalu utuh terlihat (tidak pernah kepotong), walau rasio
    // non-persegi bisa menyisakan sedikit ruang kosong di kotak.
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) =>
            Icon(kategori.icon, size: size * 0.55, color: color),
      ),
    );
  }
}
