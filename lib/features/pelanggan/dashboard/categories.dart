class Category {
  final String id;
  final String emoji;
  final String name;
  final String desc;

  const Category({
    required this.id,
    required this.emoji,
    required this.name,
    required this.desc,
  });
}

const List<Category> kCategories = [
  Category(id: 'jastip', emoji: '🛍️', name: 'Jastip Beli', desc: 'Titip belanja'),
  Category(id: 'antar-makanan', emoji: '🍜', name: 'Antar Makanan', desc: 'Pesan & antar'),
  Category(id: 'ojek', emoji: '🛵', name: 'Ojek Motor', desc: 'Antar-jemput'),
  Category(id: 'pindahan', emoji: '📦', name: 'Pindahan', desc: 'Angkut barang'),
  Category(id: 'tukang', emoji: '🔨', name: 'Tukang', desc: 'Perbaikan rumah'),
  Category(id: 'bersih', emoji: '🧹', name: 'Bersih Rumah', desc: 'Cleaning service'),
  Category(id: 'koder', emoji: '💻', name: 'Jasa Koder', desc: 'Web & app'),
  Category(id: 'desain', emoji: '🎨', name: 'Desain', desc: 'Grafis & UI'),
  Category(id: 'servis-elektronik', emoji: '🔧', name: 'Servis Elektronik', desc: 'Reparasi gadget'),
  Category(id: 'laundry', emoji: '👕', name: 'Laundry', desc: 'Cuci & setrika'),
  Category(id: 'tani', emoji: '🌾', name: 'Jasa Tani', desc: 'Bantu ladang'),
  Category(id: 'lainnya', emoji: '✨', name: 'Lainnya', desc: 'Custom request'),
];
