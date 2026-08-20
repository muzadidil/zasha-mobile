/// Model ringan untuk daftar toko di baris ikon beranda.
/// Sumber: GET /v1/jastip/toko — hanya id, nama_toko, foto.
class JastipTokoRingkas {
  final int id;
  final String namaToko;
  final String? foto;
  final bool sedangBuka;

  const JastipTokoRingkas({
    required this.id,
    required this.namaToko,
    this.foto,
    this.sedangBuka = true,
  });

  factory JastipTokoRingkas.fromJson(Map<String, dynamic> json) {
    return JastipTokoRingkas(
      id: (json['id'] as num).toInt(),
      namaToko: (json['nama_toko'] ?? '') as String,
      foto: json['foto'] as String?,
      sedangBuka: json['sedang_buka'] != false,
    );
  }
}

/// Model ringan untuk daftar WARUNG (lokasi fisik) di beranda — GANTI
/// [JastipTokoRingkas] di level presentasi pelanggan (case-6, lihat
/// solution_and_problem/case-6-warung-vs-toko-tampilan-pelanggan.md di
/// repo backend zasha-app): pelanggan browsing warung/lokasi fisik, BUKAN
/// toko/identitas reseller mitra — 1 warung fisik bisa "digabung-jualan"
/// banyak mitra sekaligus, produknya digabung tampil 1 halaman.
/// Sumber: GET /v1/jastip/warung.
class JastipWarungRingkas {
  final int id;
  final String nama;
  // Deskripsi warung (case-17, 21 Agustus 2026) — beda konsep dari
  // deskripsi toko, TIDAK fallback ke mana pun. Null/kosong = hidden di UI.
  final String? deskripsi;
  final String? alamat;
  final double? lat;
  final double? lng;
  // Fallback ke foto toko owner (warung belum punya kolom foto sendiri di
  // DB, lihat case-6 keputusan Bagian A poin 1) — nullable, UI fallback ke
  // inisial/ikon generik kalau kosong.
  final String? foto;
  // Foto sampul/cover warung (case-17) — header besar, TERPISAH dari
  // [foto] (profil kecil). TIDAK fallback ke toko (toko tidak punya kolom
  // ini) — null = tidak render section sampul sama sekali.
  final String? sampul;
  final String? jamBuka;
  final String? jamTutup;
  final bool sedangBuka;

  const JastipWarungRingkas({
    required this.id,
    required this.nama,
    this.deskripsi,
    this.alamat,
    this.lat,
    this.lng,
    this.foto,
    this.sampul,
    this.jamBuka,
    this.jamTutup,
    this.sedangBuka = true,
  });

  factory JastipWarungRingkas.fromJson(Map<String, dynamic> json) {
    return JastipWarungRingkas(
      id: (json['id'] as num?)?.toInt() ?? 0,
      nama: (json['nama'] ?? '') as String,
      deskripsi: JastipToko._nonEmptyString(json['deskripsi']),
      alamat: JastipToko._nonEmptyString(json['alamat']),
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      foto: JastipToko._nonEmptyString(json['foto']),
      sampul: JastipToko._nonEmptyString(json['sampul']),
      jamBuka: JastipToko._nonEmptyString(json['jam_buka']),
      jamTutup: JastipToko._nonEmptyString(json['jam_tutup']),
      sedangBuka: json['sedang_buka'] != false,
    );
  }
}

/// Domain model jastip — produk yang dijual toko, dengan toko inline.
///
/// Sumber: GET /v1/jastip/produk, /produk/promo, /produk/{id}.
/// Backend kirim toko inline (relasi eager-loaded) supaya UI gak perlu
/// roundtrip 2x untuk tampilan list.
class JastipToko {
  final int id;
  final String namaToko;
  final String? foto;
  // Foto background/cover toko (upload mitra) — dipakai header detail toko.
  final String? fotoCover;
  final String? alamat;
  // Alamat toko dari relasi produk.toko.alamat_toko — field baru backend.
  // Dipisah dari `alamat` (legacy, kemungkinan dari toko detail endpoint
  // dgn key berbeda) supaya tidak ada konflik nama; UI baru pakai
  // `alamatToko` per spek.
  final String? alamatToko;
  // Koordinat toko + tarif per km — dipakai client-side haversine untuk
  // estimasi ongkir di cart. Null = backend belum kirim (atau toko belum
  // setup alamat). UI hide ongkir + tampil pesan unavailable.
  final double? lat;
  final double? lng;
  final int? tarifPerKm;
  final String? deskripsi;
  // Status buka/tutup EFEKTIF — untuk produk, ini sudah resolve warung asal
  // produk itu (kalau ada) sebelum fallback ke toko. Lihat
  // docs/fitur/warung-per-produk.md di repo backend.
  final String? jamBuka;
  final String? jamTutup;
  final bool sedangBuka;

  const JastipToko({
    required this.id,
    required this.namaToko,
    this.foto,
    this.fotoCover,
    this.alamat,
    this.alamatToko,
    this.lat,
    this.lng,
    this.tarifPerKm,
    this.deskripsi,
    this.jamBuka,
    this.jamTutup,
    this.sedangBuka = true,
  });

  factory JastipToko.fromJson(Map<String, dynamic> json) {
    return JastipToko(
      id: (json['id'] as num?)?.toInt() ?? 0,
      namaToko: (json['nama_toko'] ?? '') as String,
      foto: _nonEmptyString(json['foto']),
      fotoCover: _nonEmptyString(json['foto_cover']),
      alamat: _nonEmptyString(json['alamat']),
      alamatToko: _nonEmptyString(json['alamat_toko']),
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      tarifPerKm: (json['tarif_per_km'] as num?)?.toInt(),
      deskripsi: _nonEmptyString(json['deskripsi']),
      jamBuka: _nonEmptyString(json['jam_buka']),
      jamTutup: _nonEmptyString(json['jam_tutup']),
      sedangBuka: json['sedang_buka'] != false,
    );
  }

  /// True kalau toko punya koord + tarif valid untuk hitung ongkir.
  /// Cek dipakai di cart screen sebelum panggil haversine.
  bool get bisaHitungOngkir =>
      lat != null && lng != null && (tarifPerKm ?? 0) > 0;

  static String? _nonEmptyString(dynamic v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }
}

/// Satu pilihan sub-opsi dropdown milik varian — nama + harga tambahan
/// opsional (mis. "Extra cabe" +5000, 0 = gratis).
class JastipSubopsi {
  final String nama;
  final double harga;

  const JastipSubopsi({required this.nama, this.harga = 0});
}

/// Satu pilihan varian dalam sebuah grup (mis. "Keju" dalam grup "Topping").
class JastipVarian {
  final int id;
  final String nama;
  final double tambahHarga;
  final String? fotoUrl;
  // Sub-opsi dropdown yang muncul SETELAH varian dicentang (mis. "Saos" →
  // [1 sendok, 2 sendok]). Kosong = varian biasa tanpa dropdown. Tiap opsi
  // bisa punya harga tambahan sendiri (subopsi_detail dari backend).
  final List<JastipSubopsi> subopsi;
  // Sub-opsi yang dipilih user — diisi UI saat add-to-cart, ikut terkirim
  // ke backend ({id, subopsi}). Null = varian tanpa sub-opsi.
  final String? subopsiTerpilih;

  const JastipVarian({
    required this.id,
    required this.nama,
    this.tambahHarga = 0,
    this.fotoUrl,
    this.subopsi = const [],
    this.subopsiTerpilih,
  });

  factory JastipVarian.fromJson(Map<String, dynamic> json) {
    // Prioritas 'subopsi_detail' ([{nama, harga}]) — fallback 'subopsi'
    // (list nama saja, backend lama) dengan harga 0.
    final detailRaw = json['subopsi_detail'];
    final subopsiRaw = json['subopsi'];
    final List<JastipSubopsi> opsi;
    if (detailRaw is List && detailRaw.isNotEmpty) {
      opsi = detailRaw
          .whereType<Map>()
          .map((o) => JastipSubopsi(
                nama: (o['nama'] ?? '') as String,
                harga: (o['harga'] as num?)?.toDouble() ?? 0,
              ))
          .where((o) => o.nama.isNotEmpty)
          .toList(growable: false);
    } else if (subopsiRaw is List) {
      opsi = subopsiRaw
          .whereType<String>()
          .map((s) => JastipSubopsi(nama: s))
          .toList(growable: false);
    } else {
      opsi = const [];
    }

    return JastipVarian(
      id: (json['id'] as num?)?.toInt() ?? 0,
      nama: (json['nama'] ?? '') as String,
      tambahHarga: (json['tambah_harga'] as num?)?.toDouble() ?? 0,
      fotoUrl: JastipToko._nonEmptyString(json['foto_url']),
      subopsi: opsi,
    );
  }

  JastipVarian withSubopsi(String? pilihan) => JastipVarian(
        id: id,
        nama: nama,
        tambahHarga: tambahHarga,
        fotoUrl: fotoUrl,
        subopsi: subopsi,
        subopsiTerpilih: pilihan,
      );

  /// Harga tambahan sub-opsi yang sedang terpilih (0 kalau belum/tak ada).
  double get subopsiHargaTerpilih {
    if (subopsiTerpilih == null) return 0;
    for (final o in subopsi) {
      if (o.nama == subopsiTerpilih) return o.harga;
    }
    return 0;
  }

  /// Total harga tambahan varian ini = delta varian + harga sub-opsi terpilih.
  double get tambahHargaTotal => tambahHarga + subopsiHargaTerpilih;

  /// Label tampil: "Saos (2 sendok)" kalau ada sub-opsi terpilih.
  String get labelLengkap =>
      subopsiTerpilih == null ? nama : '$nama ($subopsiTerpilih)';
}

/// Grup pilihan varian produk (mis. "Topping", "Ukuran").
class JastipVarianGroup {
  final String nama;
  final bool wajib;
  final int maksPilih;

  /// 'ganti' = harga varian menggantikan harga dasar (mis. Ukuran) →
  /// pilih SATU (radio). 'tambahan' = topping/addon → boleh centang
  /// BANYAK sekaligus. Di-set mitra per grup di form produk.
  final String tipeHarga;

  final List<JastipVarian> varians;

  const JastipVarianGroup({
    required this.nama,
    this.wajib = false,
    this.maksPilih = 1,
    this.tipeHarga = 'tambahan',
    this.varians = const [],
  });

  /// Grup tipe "ganti harga dasar" → single-select (pilihan menggantikan).
  bool get gantiHarga => tipeHarga == 'ganti';

  factory JastipVarianGroup.fromJson(Map<String, dynamic> json) {
    final variansRaw = json['varians'];
    return JastipVarianGroup(
      nama: (json['nama'] ?? '') as String,
      wajib: json['wajib'] == true,
      maksPilih: (json['maks_pilih'] as num?)?.toInt() ?? 1,
      // Fallback 'tambahan' (multi-select) kalau backend belum kirim
      // field — perilaku paling sesuai ekspektasi ceklist.
      tipeHarga:
          (json['tipe_harga'] as String?) == 'ganti' ? 'ganti' : 'tambahan',
      varians: variansRaw is List
          ? variansRaw
              .whereType<Map<String, dynamic>>()
              .map(JastipVarian.fromJson)
              .toList(growable: false)
          : const [],
    );
  }
}

class JastipProduk {
  final int id;
  final String nama;
  final int harga;
  final String? foto;
  // Galeri foto (Tahap A multi-gambar, di-expose pelanggan mulai 18 Juli
  // 2026) — HANYA diisi backend di endpoint produkDetail (list/promo tetap
  // kirim `foto` tunggal saja, cukup buat thumbnail card). Kosong = pakai
  // `foto` tunggal sebagai fallback (lihat getter `galeriFotos`).
  final List<String> fotos;
  // Kategori sebagai string slug ('makanan'|'minuman'|'snack'|'sembako'|
  // 'lainnya'). UI map ke label di chip filter.
  final String kategori;
  final String? deskripsi;
  final bool isTersedia;
  // Field baru backend (Bagian 2):
  //  - stok: jumlah unit tersedia. 0 = habis.
  //  - terjual: counter penjualan kumulatif. 0 = belum laku, UI boleh hide.
  //  - hargaPromo: harga diskon. Null = tidak ada promo, UI tampil `harga`
  //    biasa. Kalau ada, UI tampil harga asli dicoret + harga promo.
  //  - biayaAdmin: fee platform per item. Null = belum di-set / gratis.
  //    Belum tampil di card list (di-spec checkout/detail mendatang).
  final int stok;
  final int terjual;
  final double? hargaPromo;
  final double? biayaAdmin;
  final JastipToko? toko;
  // Id warung (lokasi fisik) produk ini di-assign — case-6 bug lanjutan.
  // Null kalau produk belum warung-aware (mitra simple 1-warung); UI
  // fallback navigasi ke '/jastip/toko/{toko.id}' kalau null.
  final int? warungId;
  // Grup varian/topping (mis. Topping, Ukuran) — kosong = produk tanpa
  // varian, UI hide section-nya (backward compatible).
  final List<JastipVarianGroup> varianGroups;
  // Label selempang ongkir (mis. "GRATIS ONGKIR" / "ONGKIR -20%"). Null =
  // ongkir normal, UI tidak render selempang. Lihat docs/fitur/ongkir-per-produk.md
  final String? ongkirBadgeLabel;
  // Spesifikasi produk (mis. RAM/Storage/Warna/Kondisi/Garansi untuk Hape),
  // key-value dari Produk Master. Kosong = produk tanpa spek (kategori
  // belum punya field spek, atau produk bukan dari Master). Case-11.
  final Map<String, String> spesifikasi;

  const JastipProduk({
    required this.id,
    required this.nama,
    required this.harga,
    this.foto,
    this.fotos = const [],
    required this.kategori,
    this.deskripsi,
    required this.isTersedia,
    this.stok = 0,
    this.terjual = 0,
    this.hargaPromo,
    this.biayaAdmin,
    this.toko,
    this.warungId,
    this.varianGroups = const [],
    this.ongkirBadgeLabel,
    this.spesifikasi = const {},
  });

  /// Galeri untuk UI (mis. slide di halaman detail): pakai `fotos` kalau
  /// backend mengirimnya (endpoint produkDetail), fallback ke `foto`
  /// tunggal sebagai galeri 1-item (endpoint list/promo, atau produk lama
  /// tanpa foto tambahan).
  List<String> get galeriFotos =>
      fotos.isNotEmpty ? fotos : (foto != null ? [foto!] : const []);

  factory JastipProduk.fromJson(Map<String, dynamic> json) {
    final tokoRaw = json['toko'];
    final varianGroupsRaw = json['varianGroups'];
    final fotosRaw = json['fotos'];
    return JastipProduk(
      id: (json['id'] as num?)?.toInt() ?? 0,
      nama: (json['nama'] ?? '') as String,
      harga: (json['harga'] as num?)?.toInt() ?? 0,
      foto: JastipToko._nonEmptyString(json['foto']),
      fotos: fotosRaw is List
          ? fotosRaw.whereType<String>().toList(growable: false)
          : const [],
      kategori: ((json['kategori'] ?? 'lainnya') as String).toLowerCase(),
      deskripsi: JastipToko._nonEmptyString(json['deskripsi']),
      isTersedia: _toBool(json['is_tersedia']),
      stok: (json['stok'] as num?)?.toInt() ?? 0,
      terjual: (json['terjual'] as num?)?.toInt() ?? 0,
      hargaPromo: (json['harga_promo'] as num?)?.toDouble(),
      biayaAdmin: (json['biaya_admin'] as num?)?.toDouble(),
      toko: tokoRaw is Map<String, dynamic> ? JastipToko.fromJson(tokoRaw) : null,
      warungId: tokoRaw is Map<String, dynamic>
          ? (tokoRaw['warung_id'] as num?)?.toInt()
          : null,
      varianGroups: varianGroupsRaw is List
          ? varianGroupsRaw
              .whereType<Map<String, dynamic>>()
              .map(JastipVarianGroup.fromJson)
              .toList(growable: false)
          : const [],
      ongkirBadgeLabel: JastipToko._nonEmptyString(json['ongkir_badge_label']),
      spesifikasi: (json['spesifikasi'] is Map)
          ? (json['spesifikasi'] as Map).map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            )
          : const {},
    );
  }

  /// True kalau `hargaPromo` ada DAN lebih kecil dari `harga` (defensif: kalau
  /// backend kirim promo == harga atau lebih tinggi, anggap bukan promo).
  bool get hasPromo => hargaPromo != null && hargaPromo! < harga;

  /// Harga final yg dibayar user (promo kalau ada, fallback harga normal).
  /// Dipakai sort, badge, dst.
  int get hargaFinal => hasPromo ? hargaPromo!.round() : harga;

  static bool _toBool(dynamic v) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v == '1' || v.toLowerCase() == 'true';
    return true; // default tersedia kalau backend lupa kirim
  }
}

/// Halaman hasil paginasi GET /v1/jastip/produk (Laravel paginate).
class JastipProdukPage {
  final List<JastipProduk> items;
  final int currentPage;
  final int lastPage;
  final int total;

  const JastipProdukPage({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });

  bool get hasMore => currentPage < lastPage;
}

/// Satu saran autocomplete search beranda (sub-tugas 5.7) — sumbernya nama
/// produk, nama warung, atau nama merek yang benar-benar ada di sistem.
/// `type` dipakai UI buat kasih ikon/label beda per sumber.
class JastipSearchSuggestion {
  final String label;
  final String type;

  const JastipSearchSuggestion({required this.label, required this.type});

  factory JastipSearchSuggestion.fromJson(Map<String, dynamic> json) {
    return JastipSearchSuggestion(
      label: json['label'] as String? ?? '',
      type: json['type'] as String? ?? 'produk',
    );
  }
}

/// Kategori produk jastip — fetch dinamis dari `GET /v1/jastip/kategoris`
/// (master `ProdukKategori`, dikelola admin via Filament). `null` di UI
/// filter = "Semua" (no filter param ke backend). Dulu hardcode `enum`
/// 6 nilai tetap — kategori baru dari admin gak pernah muncul sampai
/// rebuild app; diganti data class supaya kategori baru langsung tampil.
class JastipKategoriItem {
  final int id;
  final String slug;
  final String nama;
  final String? icon;
  // URL gambar icon custom upload admin (Filament, 128x128 webp). Null =
  // kategori belum di-upload gambar, UI fallback ke Material Icon per-slug.
  final String? iconImageUrl;
  // Punya kategori anak (sub-tugas 5.2, drill-down) — true = tap chip
  // men-drill baris chip ke anak-anaknya; false = daun, tap cuma filter
  // produk seperti biasa.
  final bool hasChildren;

  const JastipKategoriItem({
    required this.id,
    required this.slug,
    required this.nama,
    this.icon,
    this.iconImageUrl,
    this.hasChildren = false,
  });

  factory JastipKategoriItem.fromJson(Map<String, dynamic> json) {
    return JastipKategoriItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      slug: (json['slug'] ?? '') as String,
      nama: (json['nama'] ?? '') as String,
      icon: json['icon'] as String?,
      iconImageUrl: JastipToko._nonEmptyString(json['icon_image_url']),
      hasChildren: (json['has_children'] as bool?) ?? false,
    );
  }
}

/// Merek/brand produk jastip — fetch dari `GET /v1/jastip/mereks`, opsional
/// filter `produk_kategori_id` (sub-tugas 5.4). Dipakai baris Brand di
/// beranda, mengikuti kategori yang sedang aktif.
class JastipMerekItem {
  final int id;
  final String nama;
  final String? logoUrl;

  const JastipMerekItem({
    required this.id,
    required this.nama,
    this.logoUrl,
  });

  factory JastipMerekItem.fromJson(Map<String, dynamic> json) {
    return JastipMerekItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      nama: (json['nama'] ?? '') as String,
      logoUrl: JastipToko._nonEmptyString(json['logo_url']),
    );
  }
}

/// Sort harga — toggle 2 arah. Default `hargaAsc` (termurah dulu, gaya
/// GoFood/Tokopedia search default).
enum JastipSortHarga { hargaAsc, hargaDesc }

extension JastipSortHargaX on JastipSortHarga {
  String get queryValue =>
      this == JastipSortHarga.hargaAsc ? 'harga_asc' : 'harga_desc';
  String get label =>
      this == JastipSortHarga.hargaAsc ? 'Termurah' : 'Termahal';
  JastipSortHarga get toggled => this == JastipSortHarga.hargaAsc
      ? JastipSortHarga.hargaDesc
      : JastipSortHarga.hargaAsc;
}
