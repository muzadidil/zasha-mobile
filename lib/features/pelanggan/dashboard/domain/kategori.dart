import 'package:flutter/material.dart';

class Kategori {
  final int id;
  final String nama;
  final String slug;
  final int hargaMinimum;

  const Kategori({
    required this.id,
    required this.nama,
    required this.slug,
    required this.hargaMinimum,
  });

  factory Kategori.fromJson(Map<String, dynamic> json) {
    return Kategori(
      id: (json['id'] as num).toInt(),
      nama: (json['nama'] ?? '') as String,
      slug: (json['slug'] ?? '') as String,
      hargaMinimum: (json['harga_minimum'] as num?)?.toInt() ?? 0,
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
