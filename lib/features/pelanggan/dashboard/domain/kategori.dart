import 'package:flutter/material.dart';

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

  /// Jumlah mitra aktif yang melayani kategori ini (dari backend).
  final int mitraCount;

  /// Jumlah order yang pernah dibuat di kategori ini (dari backend).
  final int orderCount;

  const Kategori({
    required this.id,
    required this.nama,
    required this.slug,
    required this.hargaMinimum,
    this.butuhAlamatPickup = false,
    this.estimasiHargaAktif = false,
    this.tarifPerKm = 0,
    this.mitraCount = 0,
    this.orderCount = 0,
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
      mitraCount: (json['mitra_count'] as num?)?.toInt() ?? 0,
      orderCount: (json['order_count'] as num?)?.toInt() ?? 0,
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
