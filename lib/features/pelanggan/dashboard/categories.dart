import 'package:flutter/material.dart';

class Category {
  final String id;
  final String emoji;
  final IconData icon;
  final String name;
  final String desc;

  const Category({
    required this.id,
    required this.emoji,
    required this.icon,
    required this.name,
    required this.desc,
  });
}

const List<Category> kCategories = [
  Category(id: 'jastip',            emoji: '🛍️', icon: Icons.shopping_bag_rounded,          name: 'Jastip Beli',       desc: 'Titip belanja'),
  Category(id: 'antar-makanan',     emoji: '🍜', icon: Icons.restaurant_rounded,            name: 'Antar Makanan',     desc: 'Pesan & antar'),
  Category(id: 'ojek',              emoji: '🛵', icon: Icons.two_wheeler_rounded,           name: 'Ojek Motor',        desc: 'Antar-jemput'),
  Category(id: 'pindahan',          emoji: '📦', icon: Icons.local_shipping_rounded,        name: 'Pindahan',          desc: 'Angkut barang'),
  Category(id: 'tukang',            emoji: '🔨', icon: Icons.handyman_rounded,              name: 'Tukang',            desc: 'Perbaikan rumah'),
  Category(id: 'bersih',            emoji: '🧹', icon: Icons.cleaning_services_rounded,     name: 'Bersih Rumah',      desc: 'Cleaning service'),
  Category(id: 'koder',             emoji: '💻', icon: Icons.code_rounded,                  name: 'Jasa Koder',        desc: 'Web & app'),
  Category(id: 'desain',            emoji: '🎨', icon: Icons.palette_rounded,               name: 'Desain',            desc: 'Grafis & UI'),
  Category(id: 'servis-elektronik', emoji: '🔧', icon: Icons.electrical_services_rounded,   name: 'Servis Elektronik', desc: 'Reparasi gadget'),
  Category(id: 'laundry',           emoji: '👕', icon: Icons.local_laundry_service_rounded, name: 'Laundry',           desc: 'Cuci & setrika'),
  Category(id: 'tani',              emoji: '🌾', icon: Icons.agriculture_rounded,           name: 'Jasa Tani',         desc: 'Bantu ladang'),
  Category(id: 'lainnya',           emoji: '✨', icon: Icons.more_horiz_rounded,            name: 'Lainnya',           desc: 'Custom request'),
];

// TODO: ganti ke GET /v1/kategoris kalau backend sudah expose list-nya.
// Sementara hardcode semua ke 1 supaya bisa di-test end-to-end.
const Map<String, int> kKategoriSlugToId = {
  'jastip': 1,
  'antar-makanan': 1,
  'ojek': 1,
  'pindahan': 1,
  'tukang': 1,
  'bersih': 1,
  'koder': 1,
  'desain': 1,
  'servis-elektronik': 1,
  'laundry': 1,
  'tani': 1,
  'lainnya': 1,
};

int kategoriBackendId(String slug) => kKategoriSlugToId[slug] ?? 1;
