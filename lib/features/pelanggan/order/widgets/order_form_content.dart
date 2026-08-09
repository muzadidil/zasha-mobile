// Iterasi 4 — konten form order, diekstrak dari FormOrderScreen
// (form_order_screen.dart) supaya bisa dipasang sebagai isi sheet step
// "form" di OrderFlowScreen. form_order_screen.dart TIDAK diubah — tetap
// berjalan apa adanya sebagai layar terpisah.
//
// Peta (_buildFullMap di sumber asli) SENGAJA tidak disalin — perannya
// digantikan OrderFlowMap milik host (OrderFlowScreen), bukan tanggung
// jawab konten sheet. Menyalinnya akan menghasilkan 2 GoogleMap render
// bersamaan, persis penyebab bug yang membuat percobaan sheet radar
// sebelumnya di-revert (2 peta muncul, overflow). State GPS
// (_displayLat/_displayLng dst.) tetap dipertahankan di sini karena
// _maybeRequestEstimasi() membutuhkannya — TODO(iterasi-selanjutnya):
// host yang perlu expose koordinat GPS ini balik ke OrderFlowMap-nya
// sendiri (lewat callback atau provider), belum diselesaikan di iterasi ini.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import '../../../../theme/colors.dart';
import '../../dashboard/categories.dart';
import '../../dashboard/data/kategori_repository.dart';
import '../../dashboard/domain/kategori.dart';
import '../../akun/data/places_repository.dart';
import '../data/bidding_repository.dart';
import '../domain/bidding_order.dart';
import '../google_pickup_map_picker_screen.dart';
import '../../../../core/errors/api_exception.dart';
import '../../../../core/errors/user_friendly_error.dart';
import '../state/order_flow_notifier.dart';
import 'jastip_item_autocomplete_field.dart';

class _TabelRow {
  _TabelRow()
    : keteranganCtrl = TextEditingController(),
      nominalCtrl = TextEditingController();

  final TextEditingController keteranganCtrl;
  final TextEditingController nominalCtrl;
  int nominal = 0;

  void dispose() {
    keteranganCtrl.dispose();
    nominalCtrl.dispose();
  }
}

/// Satu baris titik jemput TAMBAHAN (lihat `_extraPickups`) — alamat + lat/lng
/// diisi lewat GooglePickupMapPickerScreen, sama seperti titik pertama.
/// `items` = rincian item (nama/qty/harga satuan) KHUSUS titik ini — dulu
/// "Catatan untuk Mitra" 1 tabel global untuk seluruh order, sekarang
/// per-lokasi (kategori Jastip tipeLokasi=='jastip' saja).
class _PickupRow {
  String? alamat;
  double? lat;
  double? lng;
  final List<_PickupItemRow> items = <_PickupItemRow>[];
}

/// Satu baris rincian item (nama, qty, harga satuan) di dalam tabel
/// per-lokasi. Total baris = qty × harga satuan, dihitung on-the-fly.
class _PickupItemRow {
  _PickupItemRow()
      : namaCtrl = TextEditingController(),
        qtyCtrl = TextEditingController(text: '1'),
        hargaCtrl = TextEditingController();

  final TextEditingController namaCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController hargaCtrl;
  int qty = 1;
  int hargaSatuan = 0;

  int get subtotal => qty * hargaSatuan;

  void dispose() {
    namaCtrl.dispose();
    qtyCtrl.dispose();
    hargaCtrl.dispose();
  }
}

class _ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    final formatted = int.parse(digits).toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class OrderFormContent extends ConsumerStatefulWidget {
  final String? initialKategoriId;
  // Kategori ikut dikirim (iterasi 7) — OrderBiddingContent butuh objek
  // Kategori dashboard (icon+nama+hargaMinimum) yang cuma ada di state
  // lokal form ini; BiddingOrder.kategori bertipe OrderKategori (beda).
  //
  // estimasiMinimum: hasil _estimasi.estimasiHarga (kalau kategori
  // tipeLokasi != null & estimasi berhasil dihitung) — diteruskan supaya
  // OrderBiddingContent bisa pakai estimasi ongkir sebagai lantai tawaran
  // (ganti default statis kategori.hargaMinimum). Null = kategori tanpa
  // estimasi aktif / belum sempat terhitung, host fallback ke
  // hargaMinimum kategori seperti sebelumnya.
  final void Function(BiddingOrder order, Kategori kategori, int? estimasiMinimum)
      onOrderCreated;
  final ScrollController scrollController;
  // Bug fix host: peta OrderFlowMap butuh koordinat GPS asli (bukan
  // fallback Gresik) selama step form. Dipanggil tiap kali _displayLat/Lng
  // berubah (resolve awal + tiap _refreshDisplayCoord() lain dipanggil).
  final ValueChanged<({double lat, double lng})>? onLocationUpdated;

  // Polyline rute jemput→tujuan/antar (kategori tipe_lokasi: ojek/jastip/
  // kurir) — di-push ke host (OrderFlowScreen) supaya digambar via
  // OrderFlowMap.polylines, sama pola dgn onPolylinesUpdated di
  // order_matched_content.dart. Null/kosong kalau kedua titik belum
  // lengkap ATAU directions API gagal — host WAJIB clear polyline lama.
  final ValueChanged<List<gmaps.Polyline>>? onRoutePolylineUpdated;

  const OrderFormContent({
    super.key,
    this.initialKategoriId,
    required this.onOrderCreated,
    required this.scrollController,
    this.onLocationUpdated,
    this.onRoutePolylineUpdated,
  });

  @override
  ConsumerState<OrderFormContent> createState() => _OrderFormContentState();
}

class _OrderFormContentState extends ConsumerState<OrderFormContent> {
  static const int _budgetFloor = 10000;
  // Step kenaikan/penurunan budget di form order awal + dipakai juga di
  // OrderBiddingContent (staging bidding) via OrderFlowScreen._budgetStep.
  // PERUBAHAN: 5000→1000 (Batch 8) untuk granularitas lebih halus.
  static const int _budgetStep = 1000;
  static const int _budgetMax = 1000000;

  Kategori? _selectedCategory;
  final _descController = TextEditingController();

  bool _useTabel = true;
  final List<_TabelRow> _tabelRows = <_TabelRow>[];

  // ── Template rincian harga per kategori (diisi admin via Filament) ──
  // Kategori dengan template (charter/travel/kuli/design) render ceklis
  // item + stepper jumlah, bukan tabel manual. Lihat backend:
  // GET /v1/kategoris → rincian_varians[] + rincian_items[].
  KategoriRincianVarian? _selectedVarian;
  final Set<int> _templateChecked = <int>{};
  final Map<int, int> _templateQty = <int, int>{};

  // Jadwal pelaksanaan/acara — hanya untuk kategori butuh_jadwal=true
  // (travel/charter). Wajib diisi sebelum submit.
  DateTime? _jadwalMulai;

  int _budget = _budgetFloor;
  final String _metodeBayar = 'cash';
  bool _submitting = false;

  // case-27 — draft in-memory: true kalau exit widget ini sudah "ditangani"
  // (order sukses di-post, host sudah clearDraft() sendiri) sehingga
  // dispose() TIDAK perlu menyimpan snapshot lagi. Default false = dispose
  // dianggap "expired/gagal karena sistem" atau navigasi biasa dalam alur
  // form yang sama, draft disimpan seperti biasa.
  bool _draftHandledOnExit = false;

  String? _pickupAlamat;
  double? _pickupLat;
  double? _pickupLng;

  // Titik jemput TAMBAHAN (opsional) — kategori butuh_alamat_pickup=true
  // (mekanisme LAMA) bisa punya >1 titik jemput lewat "+ Tambah Alamat
  // Jemput" (mis. beli di 2 toko). Titik pertama tetap _pickupAlamat/Lat/Lng
  // di atas (perilaku lama, TIDAK diubah) — daftar ini HANYA titik ke-2 dst.
  // Kosong = perilaku lama persis (1 titik, submit alamat_pickup* tunggal).
  // Backend: BiddingService::createOrder, field `pickups` (lihat
  // docs/rencana/refactor-3-titik-jastip-ojek.md §4).
  final List<_PickupRow> _extraPickups = <_PickupRow>[];

  // Rincian item TITIK PERTAMA (kategori Jastip tipeLokasi=='jastip' saja —
  // "Tempat Beli" di _buildTitikLokasiCard()). Titik pertama tidak punya
  // _PickupRow sendiri (field alamat/lat/lng-nya tetap _jemputAlamat/Lat/Lng
  // di bawah), jadi items-nya disimpan terpisah di sini. Baris tambahan
  // (_extraPickups) sudah punya `items` sendiri masing-masing di _PickupRow.
  final List<_PickupItemRow> _firstPickupItems = <_PickupItemRow>[];

  // ── Mekanisme lokasi dua-titik BARU (kategoris.tipe_lokasi) ─────────
  // MUTUALLY EXCLUSIVE dengan _pickup* di atas (mekanisme lama
  // butuh_alamat_pickup) — kategori cuma pakai salah satu.
  String? _jemputAlamat;
  double? _jemputLat;
  double? _jemputLng;
  String? _tujuanAntarAlamat;
  double? _tujuanAntarLat;
  double? _tujuanAntarLng;

  EstimasiHarga? _estimasi;
  bool _loadingEstimasi = false;
  int _estimasiTicket = 0;
  Timer? _estimasiDebounce;
  bool _budgetFromEstimasi = false;

  // Polyline rute jemput→tujuan/antar — debounce sama pola dgn
  // _estimasiDebounce (400ms) supaya tidak hit backend tiap kali user
  // geser pin di picker. Ticket guard cegah response lambat menimpa
  // hasil fetch yang lebih baru (sama pola _displayTicket/_estimasiTicket).
  Timer? _routeDebounce;
  int _routeTicket = 0;

  // GPS — dipertahankan untuk _maybeRequestEstimasi() (butuh tujuan
  // lat/lng). TIDAK dipakai untuk render peta di sini — lihat catatan
  // di atas import.
  double? _displayLat;
  double? _displayLng;
  // Loading UI-nya (di sumber asli, bagian _buildFullMap) sengaja tidak
  // disalin — peta bukan tanggung jawab widget ini. Flag tetap di-set
  // supaya logic _refreshDisplayCoord() identik dengan asal, walau belum
  // ada consumer baca nilainya di iterasi ini.
  // ignore: unused_field
  bool _resolvingDisplay = false;
  int _displayTicket = 0;
  int _jemputAutoFillTicket = 0;
  int _tujuanAutoFillTicket = 0;

  /// Lantai harga tawaran. Kategori dengan template rincian dan
  /// boleh_tawar_bawah=false: total template jadi lantai (tombol minus
  /// terkunci, pelanggan cuma bisa naik — anti tawar ngawur). Kategori
  /// boleh_tawar_bawah=true (charter/travel): lantai balik ke
  /// harga_minimum kategori — template cuma patokan pasaran.
  ///
  /// Kategori dengan estimasi ongkir aktif (tipe_lokasi terisi, jarak
  /// jemput→tujuan sudah dihitung): lantai dari _estimasi.estimasiHarga
  /// (jarak × tarif/km), MENGGANTIKAN harga_minimum kategori — supaya
  /// pelanggan tidak bisa tawar di bawah estimasi ongkir riil. Sebelum
  /// estimasi selesai dihitung (_estimasi masih null) fallback ke
  /// harga_minimum kategori seperti biasa.
  int get _budgetMin {
    final cat = _selectedCategory;
    if (cat == null) return _budgetFloor;
    if (cat.hasTemplateRincian && !cat.bolehTawarBawah) {
      final total = _templateTotal(cat);
      return total > cat.hargaMinimum ? total : cat.hargaMinimum;
    }
    final est = _estimasi;
    if (cat.estimasiHargaAktif && est != null) {
      return est.estimasiHarga;
    }
    return cat.hargaMinimum;
  }

  static const double _defaultLat = -7.1556;
  static const double _defaultLng = 112.6531;

  int get _totalTabel => _tabelRows.fold(0, (s, r) => s + r.nominal);

  // ── Helper template rincian ─────────────────────────────────────────

  /// Item yang tampil untuk state varian sekarang: varian_id null = selalu
  /// tampil; terisi = hanya saat varian itu dipilih.
  List<KategoriRincianItem> _visibleTemplateItems(Kategori cat) {
    return cat.rincianItems
        .where((i) => i.varianId == null || i.varianId == _selectedVarian?.id)
        .toList(growable: false);
  }

  int _templateTotal(Kategori cat) {
    var total = 0;
    for (final item in _visibleTemplateItems(cat)) {
      if (!_templateChecked.contains(item.id)) continue;
      total += item.hargaMinimum * (_templateQty[item.id] ?? 1);
    }
    return total;
  }

  int get _templateCheckedCount {
    final cat = _selectedCategory;
    if (cat == null) return 0;
    return _visibleTemplateItems(
      cat,
    ).where((i) => _templateChecked.contains(i.id)).length;
  }

  /// Reset state template saat kategori berganti: pilih varian pertama,
  /// centang semua item tampil (qty 1), sync harga tawaran ke total.
  /// Dipanggil DI DALAM setState pemanggil (mutasi field polos).
  void _resetTemplate(Kategori cat) {
    _selectedVarian = cat.rincianVarians.isNotEmpty
        ? cat.rincianVarians.first
        : null;
    _templateChecked.clear();
    _templateQty.clear();
    if (cat.hasTemplateRincian) {
      for (final item in _visibleTemplateItems(cat)) {
        _templateChecked.add(item.id);
        _templateQty[item.id] = 1;
      }
      _applyTemplateBudget(cat);
    }
    if (!cat.butuhJadwal) _jadwalMulai = null;
  }

  /// Harga tawaran mengikuti total rincian tiap kali template berubah
  /// (ceklis/qty/varian). Pelanggan tetap bisa +/- sesudahnya —
  /// batas bawahnya diatur getter [_budgetMin].
  void _applyTemplateBudget(Kategori cat) {
    final total = _templateTotal(cat);
    var next = total > cat.hargaMinimum ? total : cat.hargaMinimum;
    if (next < _budgetFloor) next = _budgetFloor;
    _budget = next > _budgetMax ? _budgetMax : next;
    _budgetFromEstimasi = false;
  }

  @override
  void initState() {
    super.initState();
    final draft = ref.read(orderFlowProvider).draft;
    if (draft != null) {
      _restoreFromDraft(draft);
    } else {
      _tabelRows.add(_TabelRow());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshDisplayCoord();
    });
  }

  /// case-27 — isi ulang field dari draft in-memory (order sebelumnya
  /// gagal/expired karena sistem). `_selectedCategory` SENGAJA tidak
  /// di-restore di sini — daftar Kategori baru dimuat async oleh
  /// KategoriRepository (lihat _ensureSelectedCategory, dipanggil dari
  /// build() begitu data kategori tersedia), jadi kategori dipilih ulang
  /// dari `draft.kategoriId` di sana (lihat _ensureSelectedCategory).
  void _restoreFromDraft(OrderFormDraft draft) {
    _pendingDraftKategoriId = draft.kategoriId;
    _descController.text = draft.deskripsi;
    _budget = draft.budget > 0 ? draft.budget : _budgetFloor;
    _jadwalMulai = draft.jadwalMulai;
    _pickupAlamat = draft.pickupAlamat;
    _pickupLat = draft.pickupLat;
    _pickupLng = draft.pickupLng;
    _jemputAlamat = draft.jemputAlamat;
    _jemputLat = draft.jemputLat;
    _jemputLng = draft.jemputLng;
    _tujuanAntarAlamat = draft.tujuanAntarAlamat;
    _tujuanAntarLat = draft.tujuanAntarLat;
    _tujuanAntarLng = draft.tujuanAntarLng;
    _selectedVarianIdFromDraft = draft.selectedVarianId;
    _templateChecked.addAll(draft.templateChecked);
    _templateQty.addAll(draft.templateQty);

    if (draft.tabelRows.isEmpty) {
      _tabelRows.add(_TabelRow());
    } else {
      for (final item in draft.tabelRows) {
        final row = _TabelRow()
          ..keteranganCtrl.text = item.nama
          ..nominal = item.hargaSatuan;
        row.nominalCtrl.text = item.hargaSatuan > 0
            ? item.hargaSatuan.toString()
            : '';
        _tabelRows.add(row);
      }
    }

    for (final item in draft.firstPickupItems) {
      final row = _PickupItemRow()
        ..namaCtrl.text = item.nama
        ..qtyCtrl.text = item.qty.toString()
        ..qty = item.qty
        ..hargaCtrl.text = item.hargaSatuan > 0 ? item.hargaSatuan.toString() : ''
        ..hargaSatuan = item.hargaSatuan;
      _firstPickupItems.add(row);
    }

    for (final pickup in draft.extraPickups) {
      final row = _PickupRow()
        ..alamat = pickup.alamat
        ..lat = pickup.lat
        ..lng = pickup.lng;
      for (final item in pickup.items) {
        final itemRow = _PickupItemRow()
          ..namaCtrl.text = item.nama
          ..qtyCtrl.text = item.qty.toString()
          ..qty = item.qty
          ..hargaCtrl.text = item.hargaSatuan > 0 ? item.hargaSatuan.toString() : ''
          ..hargaSatuan = item.hargaSatuan;
        row.items.add(itemRow);
      }
      _extraPickups.add(row);
    }
  }

  /// case-27 — kategori id dari draft, dikonsumsi sekali oleh
  /// _ensureSelectedCategory() begitu daftar Kategori sudah dimuat.
  int? _pendingDraftKategoriId;
  // case-27 — varian id dari draft, dikonsumsi oleh _ensureSelectedCategory
  // lewat _resetTemplate() setelah kategori draft ter-pilih (varian cuma
  // valid dalam konteks kategori yang sama).
  int? _selectedVarianIdFromDraft;

  Future<void> _refreshDisplayCoord() async {
    final ticket = ++_displayTicket;
    setState(() => _resolvingDisplay = true);
    try {
      final c = await _resolveLatLng();
      if (!mounted || ticket != _displayTicket) return;
      if (c == null) {
        setState(() {
          _displayLat = null;
          _displayLng = null;
          _resolvingDisplay = false;
        });
        return;
      }
      setState(() {
        _displayLat = c.lat;
        _displayLng = c.lng;
        _resolvingDisplay = false;
      });
      widget.onLocationUpdated?.call((lat: c.lat, lng: c.lng));
      _maybeRequestEstimasi();
      _maybeAutoFillJemputOjek();
      _maybeAutoFillTujuanAntarPelanggan();
    } catch (_) {
      if (!mounted || ticket != _displayTicket) return;
      setState(() => _resolvingDisplay = false);
    }
  }

  /// Auto-isi titik jemput dari GPS device — KHUSUS kategori ojek.
  /// Titik jemput ojek = posisi penumpang saat order (beda dari
  /// jastip/kurir, di mana titik jemput = lokasi toko/barang, wajib
  /// dipilih manual lewat _pickJemputLocation). Tidak menimpa nilai
  /// yang sudah ada (baik dari auto-fill sebelumnya maupun pilihan
  /// manual user) — hanya jalan sekali selama _jemputLat/Lng masih null.
  Future<void> _maybeAutoFillJemputOjek() async {
    if (_selectedCategory?.tipeLokasi != 'ojek') return;
    if (_jemputLat != null || _jemputLng != null) return;
    if (_displayLat == null || _displayLng == null) return;
    final lat = _displayLat!;
    final lng = _displayLng!;
    final ticket = ++_jemputAutoFillTicket;
    String? alamat;
    try {
      alamat = await ref.read(placesRepositoryProvider).reverse(lat, lng);
    } catch (_) {
      alamat = null;
    }
    if (!mounted || ticket != _jemputAutoFillTicket) return;
    // Guard ulang setelah await — user mungkin sempat pilih manual atau
    // ganti kategori selagi reverse-geocode berjalan.
    if (_selectedCategory?.tipeLokasi != 'ojek') return;
    if (_jemputLat != null || _jemputLng != null) return;
    _setJemputTitik(lat: lat, lng: lng, alamat: alamat ?? _alamatLabel);
  }

  /// Auto-isi titik "Antar Ke (Pelanggan)" dari GPS device — KHUSUS
  /// kategori jastip/kurir, label sama ("Antar Ke (Pelanggan)" — lihat
  /// _buildTitikLokasiCard) di kedua kategori itu berarti alamat pelanggan
  /// SENDIRI (tempat barang diantar), BEDA dari ojek yang tujuannya alamat
  /// orang lain/tempat lain — sengaja tidak diauto-isi, tetap manual lewat
  /// _pickTujuanAntarLocation. Pola identik _maybeAutoFillJemputOjek: tidak
  /// menimpa nilai yang sudah ada (auto sebelumnya / pilihan manual user),
  /// cuma jalan sekali selama _tujuanAntarLat/Lng masih null.
  Future<void> _maybeAutoFillTujuanAntarPelanggan() async {
    final tipeLokasi = _selectedCategory?.tipeLokasi;
    if (tipeLokasi != 'jastip' && tipeLokasi != 'kurir') return;
    if (_tujuanAntarLat != null || _tujuanAntarLng != null) return;
    if (_displayLat == null || _displayLng == null) return;
    final lat = _displayLat!;
    final lng = _displayLng!;
    final ticket = ++_tujuanAutoFillTicket;
    String? alamat;
    try {
      alamat = await ref.read(placesRepositoryProvider).reverse(lat, lng);
    } catch (_) {
      alamat = null;
    }
    if (!mounted || ticket != _tujuanAutoFillTicket) return;
    // Guard ulang setelah await — user mungkin sempat pilih manual atau
    // ganti kategori selagi reverse-geocode berjalan.
    final tipeSekarang = _selectedCategory?.tipeLokasi;
    if (tipeSekarang != 'jastip' && tipeSekarang != 'kurir') return;
    if (_tujuanAntarLat != null || _tujuanAntarLng != null) return;
    _setTujuanAntarTitik(lat: lat, lng: lng, alamat: alamat ?? _alamatLabel);
  }

  /// Satu-satunya jalur untuk mengubah titik jemput — supaya
  /// _maybeUpdateRoutePolyline() DAN _maybeRequestEstimasi() TIDAK MUNGKIN
  /// lupa dipanggil di source koordinat baru manapun di masa depan
  /// (auto-fill GPS, picker manual, atau sumber lain nanti). Pasang
  /// setState + trigger polyline + trigger estimasi sekaligus dalam satu
  /// tempat, bukan diduplikasi manual di tiap call site.
  void _setJemputTitik({
    required double? lat,
    required double? lng,
    required String? alamat,
  }) {
    setState(() {
      _jemputLat = lat;
      _jemputLng = lng;
      _jemputAlamat = alamat;
    });
    _maybeUpdateRoutePolyline();
    _maybeRequestEstimasi();
  }

  /// Sama seperti _setJemputTitik, untuk titik tujuan/antar.
  void _setTujuanAntarTitik({
    required double? lat,
    required double? lng,
    required String? alamat,
  }) {
    setState(() {
      _tujuanAntarLat = lat;
      _tujuanAntarLng = lng;
      _tujuanAntarAlamat = alamat;
    });
    _maybeUpdateRoutePolyline();
    _maybeRequestEstimasi();
  }

  void _ensureSelectedCategory(List<Kategori> list) {
    if (list.isEmpty) return;
    final stillValid =
        _selectedCategory != null &&
        list.any((k) => k.id == _selectedCategory!.id);
    if (stillValid) return;
    Kategori? picked;
    // case-27 — kategori dari draft (order sebelumnya expired/gagal karena
    // sistem) diprioritaskan di atas initialKategoriId, supaya "Coba Lagi"
    // balik ke kategori yang sama persis dengan percobaan sebelumnya.
    final draftKategoriId = _pendingDraftKategoriId;
    if (draftKategoriId != null) {
      for (final k in list) {
        if (k.id == draftKategoriId) {
          picked = k;
          break;
        }
      }
    }
    final slug = widget.initialKategoriId;
    if (picked == null && slug != null) {
      for (final k in list) {
        if (k.slug == slug) {
          picked = k;
          break;
        }
      }
    }
    final Kategori resolvedPicked = picked ?? list.first;
    final isFromDraft =
        draftKategoriId != null && resolvedPicked.id == draftKategoriId;
    _pendingDraftKategoriId = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedCategory = resolvedPicked;
        if (isFromDraft) {
          // Template rincian sudah di-restore manual di _restoreFromDraft()
          // (_templateChecked/_templateQty) — _resetTemplate() akan
          // menimpanya dengan default (semua item tercentang qty 1), jadi
          // SENGAJA di-skip di sini. Cukup pilih varian dari draft (kalau
          // ada, kalau tidak fallback varian pertama seperti biasa).
          final varianId = _selectedVarianIdFromDraft;
          _selectedVarianIdFromDraft = null;
          KategoriRincianVarian? matchedVarian;
          if (varianId != null) {
            for (final v in resolvedPicked.rincianVarians) {
              if (v.id == varianId) {
                matchedVarian = v;
                break;
              }
            }
          }
          _selectedVarian = matchedVarian ??
              (resolvedPicked.rincianVarians.isNotEmpty
                  ? resolvedPicked.rincianVarians.first
                  : null);
        } else {
          _resetTemplate(resolvedPicked);
        }
        if (_budget < resolvedPicked.hargaMinimum && !isFromDraft) {
          _budget = resolvedPicked.hargaMinimum;
        }
      });
      _maybeAutoFillJemputOjek();
      _maybeAutoFillTujuanAntarPelanggan();
    });
  }

  @override
  void dispose() {
    // case-27 — simpan snapshot draft in-memory SEBELUM controller dibuang
    // (butuh .text-nya), kecuali exit ini sudah "ditangani" (order sukses
    // di-post, lihat _draftHandledOnExit di _cariMitra()). Ini menangkap
    // baik "Coba Lagi" pasca expired MAUPUN unmount lain dalam alur form
    // yang sama (mis. reorder step internal) — cancel/keluar-ke-home
    // sengaja tetap tersimpan di sini lalu DIBUANG belakangan oleh
    // clearDraft() di parent (OrderFlowScreen._cancelAndResetFlow(),
    // dipanggil setelah widget ini sudah ter-dispose duluan karena step
    // sudah pindah dari 'form' sebelum cancel/exit terjadi).
    if (!_draftHandledOnExit) {
      ref.read(orderFlowProvider.notifier).saveDraft(_buildDraftSnapshot());
    }
    _descController.dispose();
    for (final r in _tabelRows) {
      r.dispose();
    }
    for (final r in _firstPickupItems) {
      r.dispose();
    }
    for (final p in _extraPickups) {
      for (final r in p.items) {
        r.dispose();
      }
    }
    _estimasiDebounce?.cancel();
    _routeDebounce?.cancel();
    super.dispose();
  }

  /// case-27 — bangun snapshot data mentah (bukan controller) dari state
  /// form sekarang, untuk disimpan sebagai draft in-memory.
  OrderFormDraft _buildDraftSnapshot() {
    return OrderFormDraft(
      kategoriId: _selectedCategory?.id,
      deskripsi: _descController.text,
      budget: _budget,
      jadwalMulai: _jadwalMulai,
      tabelRows: _tabelRows
          .map((r) => OrderFormDraftItem(
                nama: r.keteranganCtrl.text,
                qty: 1,
                hargaSatuan: r.nominal,
              ))
          .toList(growable: false),
      selectedVarianId: _selectedVarian?.id,
      templateChecked: Set<int>.from(_templateChecked),
      templateQty: Map<int, int>.from(_templateQty),
      pickupAlamat: _pickupAlamat,
      pickupLat: _pickupLat,
      pickupLng: _pickupLng,
      jemputAlamat: _jemputAlamat,
      jemputLat: _jemputLat,
      jemputLng: _jemputLng,
      tujuanAntarAlamat: _tujuanAntarAlamat,
      tujuanAntarLat: _tujuanAntarLat,
      tujuanAntarLng: _tujuanAntarLng,
      firstPickupItems: _firstPickupItems
          .map((r) => OrderFormDraftItem(
                nama: r.namaCtrl.text,
                qty: r.qty,
                hargaSatuan: r.hargaSatuan,
              ))
          .toList(growable: false),
      extraPickups: _extraPickups
          .map((p) => OrderFormDraftPickup(
                alamat: p.alamat,
                lat: p.lat,
                lng: p.lng,
                items: p.items
                    .map((r) => OrderFormDraftItem(
                          nama: r.namaCtrl.text,
                          qty: r.qty,
                          hargaSatuan: r.hargaSatuan,
                        ))
                    .toList(growable: false),
              ))
          .toList(growable: false),
    );
  }

  // ── Polyline rute jemput→tujuan/antar (tipe_lokasi ojek/jastip/kurir) ──

  /// Debounce 400ms (sama pola _maybeRequestEstimasi) lalu fetch directions
  /// kalau KEDUA titik lengkap. Kalau salah satu titik belum ada/kosong,
  /// langsung clear polyline (tanpa debounce — tidak ada apa-apa untuk
  /// di-fetch).
  void _maybeUpdateRoutePolyline() {
    try {
      _routeDebounce?.cancel();
      final jLat = _jemputLat;
      final jLng = _jemputLng;
      final tLat = _tujuanAntarLat;
      final tLng = _tujuanAntarLng;
      if (jLat == null || jLng == null || tLat == null || tLng == null) {
        widget.onRoutePolylineUpdated?.call(const []);
        return;
      }
      // Jastip multi-lokasi — titik jemput TAMBAHAN (_extraPickups, yang
      // sudah punya lat/lng) jadi waypoints di-antara origin (titik pertama)
      // dan dest (alamat antar pelanggan), urutan APA ADANYA input
      // pelanggan (bukan TSP, master spec §3). Kategori lain/1-titik →
      // list kosong = perilaku lama (origin-dest langsung).
      final waypoints = <gmaps.LatLng>[
        if (_selectedCategory?.tipeLokasi == 'jastip')
          for (final row in _extraPickups)
            if (row.lat != null && row.lng != null)
              gmaps.LatLng(row.lat!, row.lng!),
      ];
      _routeDebounce = Timer(const Duration(milliseconds: 500), () async {
        if (!mounted) return;
        final ticket = ++_routeTicket;
        List<gmaps.LatLng> points;
        String? errorMsg;
        try {
          points = await ref
              .read(placesRepositoryProvider)
              .directions(
                originLat: jLat,
                originLng: jLng,
                destLat: tLat,
                destLng: tLng,
                waypoints: waypoints.isEmpty ? null : waypoints,
              );
        } catch (e) {
          points = const [];
          errorMsg = e.toString();
        }
        if (!mounted || ticket != _routeTicket) return;
        if (errorMsg != null) {
          widget.onRoutePolylineUpdated?.call(const []);
          return;
        }
        if (points.length < 2) {
          widget.onRoutePolylineUpdated?.call(const []);
          return;
        }
        widget.onRoutePolylineUpdated?.call([
          gmaps.Polyline(
            polylineId: const gmaps.PolylineId('form-jemput-tujuan'),
            points: points,
            width: 5,
            color: Colors.black,
            startCap: gmaps.Cap.roundCap,
            endCap: gmaps.Cap.roundCap,
          ),
        ]);
      });
    } catch (_) {
      // Pengaman: exception apa pun sebelum Timer sempat dibuat tidak
      // boleh lempar ulang ke caller.
    }
  }

  bool get _isFormValid {
    final cat = _selectedCategory;
    if (cat == null) return false;
    if (_budget < _budgetMin) return false;
    // Skema pickup LEGACY (butuhAlamatPickup) cuma relevan untuk kategori
    // tanpa tipeLokasi — data lama bisa saja masih punya butuhAlamatPickup
    // true walau tipeLokasi sudah terisi (lihat catatan di kartu render,
    // baris ~1051), jadi guard tipeLokasi==null wajib supaya pickupLat/Lng
    // (yang memang tidak pernah diisi untuk kategori tipeLokasi) tidak
    // salah menggagalkan validasi kategori jastip/ojek/kurir.
    if (cat.tipeLokasi == null && cat.butuhAlamatPickup) {
      if (_pickupLat == null || _pickupLng == null) return false;
      // Baris tambahan yang sudah ditambahkan lewat "+ Tambah Alamat
      // Jemput" wajib lengkap juga sebelum submit — baris kosong (belum
      // sempat isi map picker) memblok tombol CTA sama seperti titik utama.
      for (final row in _extraPickups) {
        if (row.lat == null || row.lng == null) return false;
      }
    }
    // Mekanisme lokasi dua-titik BARU (tipe_lokasi) — kedua titik wajib
    // (alamat + lat + lng) sebelum submit, mirroring validasi backend.
    if (cat.tipeLokasi != null) {
      final jemputOk =
          (_jemputAlamat?.isNotEmpty ?? false) &&
          _jemputLat != null &&
          _jemputLng != null;
      final tujuanAntarOk =
          (_tujuanAntarAlamat?.isNotEmpty ?? false) &&
          _tujuanAntarLat != null &&
          _tujuanAntarLng != null;
      if (!jemputOk || !tujuanAntarOk) return false;
      // Kategori Jastip (tipeLokasi=='jastip') — baris "Tempat Beli"
      // tambahan yang sudah ditambahkan wajib lengkap juga, sama aturan
      // dengan _extraPickups di jalur butuhAlamatPickup (legacy) di atas.
      if (cat.tipeLokasi == 'jastip') {
        for (final row in _extraPickups) {
          if (row.lat == null || row.lng == null) return false;
        }
        // Minimal 1 rincian item terisi (gabungan semua titik) — tanpa
        // ini order jastip terkirim kosong, mitra ambil tawaran tanpa
        // tahu barang apa yang harus dibeli (keputusan user 9 Agustus
        // 2026, case-35 lanjutan: cegah mitra "di-PHP" order kosong).
        // Kriteria "terisi" sama persis dengan _buildPickupItemsPayload()
        // — nama item tidak kosong, baris lain diabaikan.
        final adaItemTerisi = _firstPickupItems
                .any((r) => r.namaCtrl.text.trim().isNotEmpty) ||
            _extraPickups.any((row) =>
                row.items.any((r) => r.namaCtrl.text.trim().isNotEmpty));
        if (!adaItemTerisi) return false;
      }
    }
    // Template rincian: minimal 1 item dicentang — tanpa item, mitra
    // tidak tahu apa yang dipesan.
    if (cat.hasTemplateRincian && _templateCheckedCount == 0) return false;
    // Kategori travel/charter: jadwal acara wajib sebelum cari mitra.
    if (cat.butuhJadwal && _jadwalMulai == null) return false;
    return true;
  }

  String get _alamatLabel => 'Lokasi saat ini (GPS)';

  void _onPlus() {
    if (_budget < _budgetMax) {
      setState(() {
        _budget += _budgetStep;
        _budgetFromEstimasi = false;
      });
    }
  }

  void _onMinus() {
    if (_budget > _budgetMin) {
      setState(() {
        // Clamp ke lantai — total template bisa bukan kelipatan step.
        final next = _budget - _budgetStep;
        _budget = next < _budgetMin ? _budgetMin : next;
        _budgetFromEstimasi = false;
      });
    }
  }

  void _onChip(int v) {
    final next = _budget + v;
    setState(() {
      _budget = next > _budgetMax ? _budgetMax : next;
      _budgetFromEstimasi = false;
    });
  }

  Future<void> _pickCategory(List<Kategori> all) async {
    final picked = await showModalBottomSheet<Kategori>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategorySheet(selected: _selectedCategory, items: all),
    );
    if (picked != null) {
      final wasPickupKategori = _selectedCategory?.butuhAlamatPickup ?? false;
      final wasOjek = _selectedCategory?.tipeLokasi == 'ojek';
      final wasJastipTipeLokasi = _selectedCategory?.tipeLokasi == 'jastip';
      setState(() {
        _selectedCategory = picked;
        _resetTemplate(picked);
        if (_budget < picked.hargaMinimum) {
          _budget = picked.hargaMinimum;
          _budgetFromEstimasi = false;
        }
        if (!picked.butuhAlamatPickup) {
          _pickupAlamat = null;
          _pickupLat = null;
          _pickupLng = null;
          _extraPickups.clear();
        }
        // Titik jemput/tujuan di-clear kalau kategori baru bukan tipe_lokasi
        // (2 titik) SAMA SEKALI, ATAU pindah dari ojek ke jastip/kurir —
        // titik jemput ojek (auto-GPS penumpang) tidak valid dipakai ulang
        // sebagai titik jemput jastip/kurir (lokasi toko/barang, wajib
        // dipilih manual).
        if (picked.tipeLokasi == null ||
            (wasOjek && picked.tipeLokasi != 'ojek')) {
          _jemputAlamat = null;
          _jemputLat = null;
          _jemputLng = null;
          _tujuanAntarAlamat = null;
          _tujuanAntarLat = null;
          _tujuanAntarLng = null;
        }
        // Baris "Tempat Beli" tambahan (Jastip tipeLokasi) tidak valid
        // dipakai ulang di kategori lain — clear terpisah dari _pickupAlamat
        // di atas karena field sumbernya beda (_jemputAlamat, bukan
        // _pickupAlamat) untuk jalur tipeLokasi=='jastip'.
        if (wasJastipTipeLokasi && picked.tipeLokasi != 'jastip') {
          for (final r in _firstPickupItems) {
            r.dispose();
          }
          _firstPickupItems.clear();
          for (final p in _extraPickups) {
            for (final r in p.items) {
              r.dispose();
            }
          }
          _extraPickups.clear();
        }
        _estimasi = null;
      });
      if (wasPickupKategori || picked.butuhAlamatPickup) {
        _maybeRequestEstimasi();
      }
      // Kategori ganti ke yang bukan tipe_lokasi (2 titik) → kedua titik
      // di-clear di atas, jadi polyline lama (kalau ada, dari kategori
      // sebelumnya) juga wajib di-clear di host.
      _maybeUpdateRoutePolyline();
      _maybeAutoFillJemputOjek();
      _maybeAutoFillTujuanAntarPelanggan();
    }
  }

  Future<({double lat, double lng})?> _resolveLatLng() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return (lat: _defaultLat, lng: _defaultLng);
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        return (lat: last.latitude, lng: last.longitude);
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 5),
      );
      return (lat: pos.latitude, lng: pos.longitude);
    } catch (_) {
      return (lat: _defaultLat, lng: _defaultLng);
    }
  }

  List<Map<String, dynamic>>? _buildRincian() {
    final cat = _selectedCategory;
    // Kategori bertemplate: rincian dibangun dari item yang dicentang.
    // Bentuk {keterangan, nominal} SAMA dengan tabel manual — otomatis
    // ter-render di detail order, nota, dan board mitra (renderer existing).
    if (cat != null && cat.hasTemplateRincian) {
      final rows = <Map<String, dynamic>>[];
      for (final item in _visibleTemplateItems(cat)) {
        if (!_templateChecked.contains(item.id)) continue;
        final qty = _templateQty[item.id] ?? 1;
        final varianLabel = (item.varianId != null && _selectedVarian != null)
            ? ' (${_selectedVarian!.nama})'
            : '';
        final satuan = item.satuan.trim().isEmpty ? 'x' : item.satuan;
        rows.add({
          'keterangan':
              '${item.nama}$varianLabel · $qty $satuan × ${_formatRp(item.hargaMinimum)}',
          'nominal': item.hargaMinimum * qty,
        });
      }
      return rows.isEmpty ? null : rows;
    }
    if (!_useTabel) return null;
    final filled = _tabelRows
        .where((r) => r.keteranganCtrl.text.trim().isNotEmpty || r.nominal > 0)
        .toList(growable: false);
    if (filled.isEmpty) return null;
    return filled
        .map(
          (r) => {
            'keterangan': r.keteranganCtrl.text.trim(),
            'nominal': r.nominal,
          },
        )
        .toList(growable: false);
  }

  /// Payload `pickups` untuk backend (lihat bidding_repository.dart) — titik
  /// pertama + semua baris `_extraPickups` yang sudah lengkap. Repository
  /// sendiri yang skip kirim kalau panjangnya <= 1 (perilaku lama, backend
  /// tidak perlu tahu bedanya).
  ///
  /// Titik pertama beda sumber tergantung jalur lokasi kategori (mutually
  /// exclusive, sama seperti _maybeRequestEstimasi()): kategori LEGACY
  /// (`butuhAlamatPickup`, tipeLokasi null) pakai `_pickupAlamat/Lat/Lng`;
  /// kategori Jastip BARU (`tipeLokasi=='jastip'`) pakai
  /// `_jemputAlamat/Lat/Lng` ("Tempat Beli" di _buildTitikLokasiCard()) —
  /// _extraPickups TETAP list yang sama untuk kedua jalur, cuma titik
  /// pertamanya beda field sumber.
  List<Map<String, dynamic>> _buildPickupsPayload() {
    final cat = _selectedCategory;
    final isJastip = cat?.tipeLokasi == 'jastip';
    final String? firstAlamat;
    final double? firstLat;
    final double? firstLng;
    if (isJastip) {
      firstAlamat = _jemputAlamat;
      firstLat = _jemputLat;
      firstLng = _jemputLng;
    } else {
      firstAlamat = _pickupAlamat;
      firstLat = _pickupLat;
      firstLng = _pickupLng;
    }
    final list = <Map<String, dynamic>>[];
    if (firstAlamat != null && firstLat != null && firstLng != null) {
      list.add({
        'alamat': firstAlamat,
        'lat': firstLat,
        'lng': firstLng,
        // Rincian item cuma dikenal kategori Jastip — kategori legacy
        // butuhAlamatPickup tidak punya tabel per-lokasi, jangan kirim
        // field ini sama sekali (backend treat absent = tidak ada rincian).
        if (isJastip) 'items': _buildPickupItemsPayload(_firstPickupItems),
      });
    }
    for (final row in _extraPickups) {
      if (row.alamat == null || row.lat == null || row.lng == null) continue;
      list.add({
        'alamat': row.alamat,
        'lat': row.lat,
        'lng': row.lng,
        if (isJastip) 'items': _buildPickupItemsPayload(row.items),
      });
    }
    return list;
  }

  /// Payload `items` untuk satu titik pickup — cuma baris yang nama itemnya
  /// terisi (baris kosong yang belum sempat diisi diabaikan, sama pola
  /// dengan `_buildRincian()` untuk tabel lama).
  List<Map<String, dynamic>> _buildPickupItemsPayload(
    List<_PickupItemRow> items,
  ) {
    return items
        .where((r) => r.namaCtrl.text.trim().isNotEmpty)
        .map(
          (r) => {
            'nama_item': r.namaCtrl.text.trim(),
            'qty': r.qty,
            'harga_satuan': r.hargaSatuan,
          },
        )
        .toList(growable: false);
  }

  // Beda dari _cariMitra() asli: TIDAK Navigator.push _BiddingScreen lagi.
  // Setelah createOrder sukses, panggil widget.onOrderCreated(order) —
  // OrderFlowScreen (parent) yang urus transisi step searching.
  Future<void> _cariMitra() async {
    if (!_isFormValid || _submitting) return;
    setState(() => _submitting = true);

    try {
      final coord = await _resolveLatLng();
      if (coord == null) {
        if (!mounted) return;
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal mendapatkan lokasi. Coba lagi.'),
            backgroundColor: AppColors.danger,
          ),
        );
        return;
      }
      final needsPickup = _selectedCategory?.butuhAlamatPickup ?? false;
      final tipeLokasi = _selectedCategory?.tipeLokasi;
      final isOjek = tipeLokasi == 'ojek';
      final isJastipOrKurir = tipeLokasi == 'jastip' || tipeLokasi == 'kurir';
      // Kategori Jastip: deskripsi/rincian GLOBAL sengaja tidak dikirim —
      // sudah digantikan rincian per-lokasi di `pickups[].items` (lihat
      // _buildPickupsPayload()). Kategori lain tidak berubah.
      final isJastipTipeLokasi = tipeLokasi == 'jastip';
      final order = await ref
          .read(biddingRepositoryProvider)
          .createOrder(
            kategoriId: _selectedCategory!.id,
            deskripsi: (isJastipTipeLokasi ||
                    _descController.text.trim().isEmpty)
                ? null
                : _descController.text.trim(),
            hargaAjuan: _budget,
            alamat: _alamatLabel,
            lokasiLat: coord.lat,
            lokasiLng: coord.lng,
            metodeBayar: _metodeBayar,
            timeoutSeconds: 60,
            rincian: isJastipTipeLokasi ? null : _buildRincian(),
            jadwalMulai: (_selectedCategory?.butuhJadwal ?? false)
                ? _jadwalMulai?.toIso8601String()
                : null,
            alamatPickup: needsPickup ? _pickupAlamat : null,
            alamatPickupLat: needsPickup ? _pickupLat : null,
            alamatPickupLng: needsPickup ? _pickupLng : null,
            pickups: (needsPickup || tipeLokasi == 'jastip')
                ? _buildPickupsPayload()
                : null,
            jemputAlamat: tipeLokasi != null ? _jemputAlamat : null,
            jemputLat: tipeLokasi != null ? _jemputLat : null,
            jemputLng: tipeLokasi != null ? _jemputLng : null,
            tujuanAlamatBaru: isOjek ? _tujuanAntarAlamat : null,
            tujuanLatBaru: isOjek ? _tujuanAntarLat : null,
            tujuanLngBaru: isOjek ? _tujuanAntarLng : null,
            antarAlamat: isJastipOrKurir ? _tujuanAntarAlamat : null,
            antarLat: isJastipOrKurir ? _tujuanAntarLat : null,
            antarLng: isJastipOrKurir ? _tujuanAntarLng : null,
          );

      if (!mounted) return;
      setState(() => _submitting = false);
      final cat = _selectedCategory!;
      final estimasiMinimum = cat.estimasiHargaAktif ? _estimasi?.estimasiHarga : null;
      // Order berhasil di-post — dispose() TIDAK boleh menyimpan draft lagi
      // (case-27 aturan #3, host sudah panggil clearDraft() di
      // onOrderCreated). Guard di sini karena unmount widget ini terjadi
      // setelah callback, jadi dispose() perlu tahu untuk skip save.
      _draftHandledOnExit = true;
      widget.onOrderCreated(order, cat, estimasiMinimum);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      if (e.statusCode == 422) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Tidak bisa post order'),
            content: Text(e.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.go('/riwayat');
                },
                child: const Text('Lihat Riwayat'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFriendlyError(e)),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncList = ref.watch(kategoriListProvider);
    return asyncList.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(color: AppColors.navy),
        ),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          e is ApiException
              ? e.message
              : 'Gagal memuat kategori. Cek koneksi lalu coba lagi.',
          style: const TextStyle(color: AppColors.danger),
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Belum ada kategori tersedia.'),
          );
        }
        _ensureSelectedCategory(list);
        final cat = _selectedCategory ?? list.first;
        // Bug fix "sheet stuck": WAJIB ListView tunggal langsung pakai
        // scrollController dari parameter (bukan Column>Expanded>ListView).
        // Header/grabber DAN tombol CTA sekarang jadi item di dalam
        // children, bukan sibling Column di luar area scroll — pola sama
        // persis dengan _buildMatchedSheet() di matched_screen.dart.
        return ListView(
          controller: widget.scrollController,
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: AppColors.slate200,
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Buat Pesanan',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Color(0xFF1A2240),
              ),
            ),
            const SizedBox(height: 14),
            _buildKategoriCard(cat, list),
            if (cat.hasTemplateRincian) ...[
              const SizedBox(height: 14),
              _buildTemplateCard(cat),
            ],
            if (cat.butuhJadwal) ...[
              const SizedBox(height: 14),
              _buildJadwalCard(),
            ],
            // Mutually exclusive — tipeLokasi (sistem BARU, 2 kolom
            // Titik Jemput/Antar Ke) MENGGANTIKAN butuhAlamatPickup
            // (sistem LAMA, 1 kolom) untuk kategori yang sudah migrasi.
            // Render dua-duanya sebelumnya adalah bug (lihat changelog
            // 6 Agustus 2026 (6)) — kategori dengan tipeLokasi != null
            // TIDAK BOLEH lagi render _buildPickupCard() sama sekali,
            // walau butuhAlamatPickup kebetulan masih true di data lama.
            if (cat.tipeLokasi != null) ...[
              const SizedBox(height: 14),
              _buildTitikLokasiCard(),
            ] else if (cat.butuhAlamatPickup) ...[
              const SizedBox(height: 14),
              _buildPickupCard(),
            ],
            const SizedBox(height: 14),
            if (_estimasi != null || _loadingEstimasi) ...[
              _buildEstimasiBanner(),
              const SizedBox(height: 14),
            ],
            _buildBudgetCard(),
            // Kategori Jastip (tipeLokasi=='jastip') — "Catatan untuk Mitra"
            // GLOBAL (deskripsi teks bebas + tabel 2-kolom lama) DIHAPUS,
            // fungsinya digantikan tabel rincian PER-LOKASI di
            // _buildTitikLokasiCard() (lihat _buildLokasiItemTable()).
            // Kategori lain tidak berubah, tetap render kartu ini.
            if (cat.tipeLokasi != 'jastip') ...[
              const SizedBox(height: 14),
              _buildDeskripsiCard(),
            ],
            const SizedBox(height: 18),
            _buildCtaBar(),
          ],
        );
      },
    );
  }

  Widget _buildKategoriCard(Kategori cat, List<Kategori> all) {
    return _card(
      onTap: () => _pickCategory(all),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6DA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: KategoriIconWidget(
                kategori: cat,
                size: 26,
                color: AppColors.navyDark,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'KATEGORI',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  cat.nama,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1A2240),
                  ),
                ),
                Text(
                  'Mulai ${_formatRp(cat.hargaMinimum)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF4B5680),
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Color(0xFF8892B0)),
        ],
      ),
    );
  }

  // ── Card template rincian (ceklis item + stepper jumlah) ────────────

  void _onPickVarian(Kategori cat, KategoriRincianVarian v) {
    if (v.id == _selectedVarian?.id) return;
    setState(() {
      _selectedVarian = v;
      // Item milik varian baru default tercentang qty 1 (fresh); state
      // item umum (varian_id null) dipertahankan apa adanya.
      for (final item in cat.rincianItems) {
        if (item.varianId == null) continue;
        if (item.varianId == v.id) {
          _templateChecked.add(item.id);
          _templateQty[item.id] = 1;
        } else {
          _templateChecked.remove(item.id);
          _templateQty.remove(item.id);
        }
      }
      _applyTemplateBudget(cat);
    });
  }

  void _onToggleTemplateItem(Kategori cat, KategoriRincianItem item) {
    setState(() {
      if (_templateChecked.contains(item.id)) {
        _templateChecked.remove(item.id);
      } else {
        _templateChecked.add(item.id);
        _templateQty.putIfAbsent(item.id, () => 1);
      }
      _applyTemplateBudget(cat);
    });
  }

  void _onTemplateQty(Kategori cat, KategoriRincianItem item, int delta) {
    final next = (_templateQty[item.id] ?? 1) + delta;
    if (next < 1 || next > 99) return;
    setState(() {
      _templateQty[item.id] = next;
      _applyTemplateBudget(cat);
    });
  }

  Widget _buildTemplateCard(Kategori cat) {
    final items = _visibleTemplateItems(cat);
    final total = _templateTotal(cat);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'RINCIAN PESANAN',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF8892B0),
              letterSpacing: 0.5,
            ),
          ),
          if (cat.rincianVarians.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              (cat.labelVarian ?? 'Pilih Jenis').toUpperCase(),
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: Color(0xFF8892B0),
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 6),
            // SESUAI KESEPAKATAN (docs backend): varian rincian = "opsi
            // DROPDOWN jenis di form order" — nama varian bisa panjang
            // (mis. rute travel "Mobil Pribadi - Jember - Surabaya").
            // Beda dari aturan varian produk jastip (ceklist) — dua
            // konteks berbeda, jangan disamakan.
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.slate200),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButtonFormField<int>(
                  // Key per kategori — reset state field saat ganti kategori.
                  key: ValueKey('rincian-varian-${cat.id}'),
                  initialValue: _selectedVarian?.id,
                  isExpanded: true,
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Color(0xFF4B5680),
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                  items: [
                    for (final v in cat.rincianVarians)
                      DropdownMenuItem(
                        value: v.id,
                        child: Text(
                          v.nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1A2240),
                          ),
                        ),
                      ),
                  ],
                  onChanged: (id) {
                    if (id == null) return;
                    _onPickVarian(
                      cat,
                      cat.rincianVarians.firstWhere((v) => v.id == id),
                    );
                  },
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          for (final item in items) _buildTemplateItemRow(cat, item),
          const Divider(height: 18, color: AppColors.slate200),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total rincian',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF4B5680),
                ),
              ),
              Text(
                _formatRp(total),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            cat.bolehTawarBawah
                ? 'Harga di atas patokan pasaran — tawaranmu boleh di bawah total ini.'
                : 'Harga minimum — tawaranmu tidak bisa turun di bawah total ini.',
            style: const TextStyle(
              fontSize: 10.5,
              color: Color(0xFF8892B0),
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateItemRow(Kategori cat, KategoriRincianItem item) {
    final checked = _templateChecked.contains(item.id);
    final qty = _templateQty[item.id] ?? 1;
    final satuan = item.satuan.trim().isEmpty ? 'x' : item.satuan;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: () => _onToggleTemplateItem(cat, item),
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: checked ? AppColors.navy : Colors.white,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: checked ? AppColors.navy : AppColors.slate200,
                      width: 1.5,
                    ),
                  ),
                  child: checked
                      ? const Icon(Icons.check, size: 15, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 10),
              ],
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => _onToggleTemplateItem(cat, item),
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.nama,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: checked
                          ? const Color(0xFF1A2240)
                          : const Color(0xFF8892B0),
                    ),
                  ),
                  Text(
                    '${_formatRp(item.hargaMinimum)} / $satuan',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF8892B0),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (checked) ...[
            _qtyBtn(
              icon: Icons.remove,
              enabled: qty > 1,
              onTap: () => _onTemplateQty(cat, item, -1),
            ),
            SizedBox(
              width: 44,
              child: Text(
                '$qty $satuan',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A2240),
                ),
              ),
            ),
            _qtyBtn(
              icon: Icons.add,
              enabled: qty < 99,
              onTap: () => _onTemplateQty(cat, item, 1),
            ),
          ],
        ],
      ),
    );
  }

  Widget _qtyBtn({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: enabled
              ? AppColors.navy.withValues(alpha: 0.08)
              : AppColors.bgWash,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enabled
                ? AppColors.navy.withValues(alpha: 0.35)
                : AppColors.slate200,
          ),
        ),
        child: Icon(
          icon,
          size: 16,
          color: enabled ? AppColors.navy : AppColors.slate400,
        ),
      ),
    );
  }

  // ── Card jadwal acara (kategori butuh_jadwal — travel/charter) ──────

  Future<void> _pickJadwal() async {
    final now = DateTime.now();
    final initial = _jadwalMulai ?? now.add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Pilih tanggal acara',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: 'Pilih jam mulai',
    );
    if (time == null || !mounted) return;
    setState(() {
      _jadwalMulai = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Widget _buildJadwalCard() {
    final has = _jadwalMulai != null;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'JADWAL ACARA',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF8892B0),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tanggal & jam pelaksanaan — mitra perlu tahu sebelum menawar',
            style: TextStyle(fontSize: 11, color: Color(0xFF8892B0)),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _pickJadwal,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: has
                    ? AppColors.navy.withValues(alpha: 0.04)
                    : Colors.white,
                border: Border.all(
                  color: has ? AppColors.navy : AppColors.slate200,
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.event_outlined,
                    size: 20,
                    color: has ? AppColors.navy : AppColors.slate400,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      has
                          ? _formatJadwal(_jadwalMulai!)
                          : 'Pilih tanggal & jam acara',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: has ? AppColors.navy : AppColors.slate400,
                      ),
                    ),
                  ),
                  Icon(
                    has ? Icons.edit_outlined : Icons.calendar_month,
                    size: 16,
                    color: AppColors.slate400,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBudgetCard() {
    final atMin = _budget <= _budgetMin;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.gold,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'HARGA TAWARANMU',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _circleBtn(
                icon: Icons.remove,
                gold: false,
                enabled: !atMin,
                onTap: _onMinus,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _formatRp(_budget),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Min. ${_formatRp(_budgetMin)} · step ${_formatRp(_budgetStep)}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              _circleBtn(
                icon: Icons.add,
                gold: true,
                enabled: true,
                onTap: _onPlus,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [_quickChip(5000), _quickChip(10000), _quickChip(25000)],
          ),
        ],
      ),
    );
  }

  Widget _quickChip(int v) {
    return GestureDetector(
      onTap: () => _onChip(v),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '+ Rp ${v ~/ 1000}k',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _circleBtn({
    required IconData icon,
    required bool gold,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: gold
          ? AppColors.gold
          : Colors.white.withValues(alpha: enabled ? 0.18 : 0.08),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? onTap : null,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: gold
                ? null
                : Border.all(
                    color: Colors.white.withValues(alpha: enabled ? 0.25 : 0),
                  ),
          ),
          child: Icon(
            icon,
            color: gold
                ? AppColors.navyDark
                : Colors.white.withValues(alpha: enabled ? 1 : 0.3),
            size: 22,
          ),
        ),
      ),
    );
  }

  Widget _buildDeskripsiCard() {
    // Kategori bertemplate: rincian sudah dari ceklis template — tabel
    // manual disembunyikan, sisakan catatan bebas saja.
    final templateActive = _selectedCategory?.hasTemplateRincian ?? false;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'CATATAN UNTUK MITRA (opsional)',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              if (!templateActive) _modeToggle(),
            ],
          ),
          const SizedBox(height: 10),
          if (!templateActive && _useTabel) _buildTabel() else _buildCatatan(),
        ],
      ),
    );
  }

  Widget _modeToggle() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgWash,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _modeTab(
            label: 'Catatan',
            active: !_useTabel,
            onTap: () {
              setState(() => _useTabel = false);
            },
          ),
          _modeTab(
            label: 'Tabel',
            active: _useTabel,
            onTap: () {
              setState(() => _useTabel = true);
            },
          ),
        ],
      ),
    );
  }

  Widget _modeTab({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: active ? const Color(0xFF1A2240) : const Color(0xFF8892B0),
          ),
        ),
      ),
    );
  }

  Widget _buildCatatan() {
    return TextField(
      controller: _descController,
      maxLines: 3,
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 13, color: Color(0xFF1A2240)),
      decoration: InputDecoration(
        hintText: 'Mis. "Ayam geprek level 3, es teh, bungkus 2"',
        hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF8892B0)),
        filled: true,
        fillColor: AppColors.bgWash,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.all(12),
      ),
    );
  }

  Widget _buildTabel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  'KETERANGAN',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Text(
                  'NOMINAL',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              SizedBox(width: 28),
            ],
          ),
        ),
        for (int i = 0; i < _tabelRows.length; i++) _buildTabelRow(i),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () => setState(() => _tabelRows.add(_TabelRow())),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.bgWash,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.slate200,
                style: BorderStyle.solid,
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, size: 16, color: AppColors.navy),
                SizedBox(width: 6),
                Text(
                  'Tambah baris',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_totalTabel > 0) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total rincian',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF4B5680),
                ),
              ),
              Text(
                _formatRp(_totalTabel),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTabelRow(int i) {
    final row = _tabelRows[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: TextField(
              controller: row.keteranganCtrl,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 12, color: Color(0xFF1A2240)),
              decoration: InputDecoration(
                hintText: 'Item',
                hintStyle: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF8892B0),
                ),
                filled: true,
                fillColor: AppColors.bgWash,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: row.nominalCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [_ThousandsFormatter()],
              onChanged: (v) {
                final digits = v.replaceAll(RegExp(r'\D'), '');
                setState(
                  () => row.nominal = digits.isEmpty ? 0 : int.parse(digits),
                );
              },
              style: const TextStyle(fontSize: 12, color: Color(0xFF1A2240)),
              decoration: InputDecoration(
                hintText: '0',
                hintStyle: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF8892B0),
                ),
                filled: true,
                fillColor: AppColors.bgWash,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 28,
            child: _tabelRows.length > 1
                ? IconButton(
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.close,
                      size: 16,
                      color: AppColors.danger,
                    ),
                    onPressed: () => setState(() {
                      row.dispose();
                      _tabelRows.removeAt(i);
                    }),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  void _maybeRequestEstimasi() {
    _estimasiDebounce?.cancel();
    final cat = _selectedCategory;
    if (cat == null || !cat.estimasiHargaAktif) {
      if (_estimasi != null || _loadingEstimasi) {
        setState(() {
          _estimasi = null;
          _loadingEstimasi = false;
        });
      }
      return;
    }

    // Sumber titik asal/tujuan beda per sistem — mutually exclusive,
    // sama pola dengan render kartu (_buildTitikLokasiCard vs
    // _buildPickupCard, lihat build()). Sistem BARU (tipeLokasi != null,
    // ojek/jastip/kurir): asal = titik jemput (_jemputLat/Lng, auto-GPS
    // atau manual), tujuan = titik antar yang dipilih user
    // (_tujuanAntarLat/Lng) — BUKAN _displayLat/Lng (itu GPS device saat
    // ini, cuma relevan sebagai fallback asal untuk sistem lama). Sistem
    // LAMA (tipeLokasi == null): asal = _pickupLat/Lng, tujuan = GPS
    // device (_displayLat/Lng), seperti sebelumnya — tidak diubah.
    final double? asalLat;
    final double? asalLng;
    final double? tujuanLat;
    final double? tujuanLng;
    if (cat.tipeLokasi != null) {
      asalLat = _jemputLat;
      asalLng = _jemputLng;
      tujuanLat = _tujuanAntarLat;
      tujuanLng = _tujuanAntarLng;
    } else {
      asalLat = _pickupLat;
      asalLng = _pickupLng;
      tujuanLat = _displayLat;
      tujuanLng = _displayLng;
    }
    if (asalLat == null || asalLng == null) return;
    if (tujuanLat == null || tujuanLng == null) return;
    // Salin ke local non-nullable — closure Timer async di bawah tidak
    // bisa mewarisi null-check di atas (Dart tidak promote var yang
    // di-capture closure), jadi perlu variabel baru yang sudah pasti
    // non-null saat closure dibuat.
    final double reqAsalLat = asalLat;
    final double reqAsalLng = asalLng;
    final double reqTujuanLat = tujuanLat;
    final double reqTujuanLng = tujuanLng;
    // Jastip multi-lokasi — kirim pickups[] penuh (bukan cuma anchor 2-titik)
    // supaya EstimasiHargaController pakai JastipMultiWarungOngkirService::
    // hitung() yang benar (master spec §2.3/§3). Repository sendiri yang
    // skip kirim field ini kalau <= 1 baris.
    final reqPickups =
        cat.tipeLokasi == 'jastip' ? _buildPickupsPayload() : null;

    _estimasiDebounce = Timer(const Duration(milliseconds: 400), () async {
      if (!mounted) return;
      final ticket = ++_estimasiTicket;
      setState(() => _loadingEstimasi = true);
      try {
        final result = await ref
            .read(biddingRepositoryProvider)
            .estimasiHarga(
              kategoriId: cat.id,
              pickupLat: reqAsalLat,
              pickupLng: reqAsalLng,
              tujuanLat: reqTujuanLat,
              tujuanLng: reqTujuanLng,
              pickups: reqPickups,
            );
        if (!mounted || ticket != _estimasiTicket) return;
        setState(() {
          _estimasi = result;
          _loadingEstimasi = false;
          if (!_budgetFromEstimasi &&
              _budget != _budgetFloor &&
              _budget != _budgetMin) {
            // user manual adjust → jangan timpa, tapi tetap tegakkan
            // lantai baru (estimasi ongkir bisa naik dari titik lama).
            if (_budget < _budgetMin) _budget = _budgetMin;
          } else {
            final clamped = result.estimasiHarga < _budgetMin
                ? _budgetMin
                : (result.estimasiHarga > _budgetMax
                      ? _budgetMax
                      : result.estimasiHarga);
            _budget = clamped;
            _budgetFromEstimasi = true;
          }
        });
      } catch (_) {
        if (!mounted || ticket != _estimasiTicket) return;
        setState(() {
          _estimasi = null;
          _loadingEstimasi = false;
        });
      }
    });
  }

  Future<void> _pickPickupLocation() async {
    final initial = (_pickupLat != null && _pickupLng != null)
        ? gmaps.LatLng(_pickupLat!, _pickupLng!)
        : null;
    final result = await Navigator.of(context)
        .push<GooglePickupMapPickerResult>(
          MaterialPageRoute(
            builder: (_) => GooglePickupMapPickerScreen(initial: initial),
          ),
        );
    if (result == null || !mounted) return;
    setState(() {
      _pickupAlamat = result.alamat;
      _pickupLat = result.lat;
      _pickupLng = result.lng;
    });
    _maybeRequestEstimasi();
  }

  /// Buka map picker untuk baris titik jemput TAMBAHAN ke-[index] di
  /// `_extraPickups`. Sama picker dengan `_pickPickupLocation` (titik
  /// pertama) — cuma hasilnya ditulis ke baris list, bukan field tunggal.
  Future<void> _pickExtraPickupLocation(int index) async {
    final row = _extraPickups[index];
    final initial = (row.lat != null && row.lng != null)
        ? gmaps.LatLng(row.lat!, row.lng!)
        : null;
    final result = await Navigator.of(context)
        .push<GooglePickupMapPickerResult>(
          MaterialPageRoute(
            builder: (_) => GooglePickupMapPickerScreen(initial: initial),
          ),
        );
    if (result == null || !mounted) return;
    setState(() {
      row.alamat = result.alamat;
      row.lat = result.lat;
      row.lng = result.lng;
    });
    _maybeRequestEstimasi();
    _maybeUpdateRoutePolyline();
  }

  // ── Mekanisme lokasi dua-titik BARU (tipe_lokasi: ojek/jastip/kurir) ──

  Future<void> _pickJemputLocation() async {
    // Label field pertama beda konteks per kategori — Jastip = belanja
    // (bukan jemput orang), ojek/kurir tetap "Titik Jemput" seperti
    // sebelumnya. Langkah kecil pertama dari rencana Jastip Multi-Lokasi
    // (lihat DOKUMENTASI_ZASHA.md § 10) — MURNI ganti teks, struktur form
    // 2-titik belum berubah.
    final title = _selectedCategory?.tipeLokasi == 'jastip'
        ? 'Tempat Beli'
        : 'Titik Jemput';
    final initial = (_jemputLat != null && _jemputLng != null)
        ? gmaps.LatLng(_jemputLat!, _jemputLng!)
        : null;
    final result = await Navigator.of(context)
        .push<GooglePickupMapPickerResult>(
          MaterialPageRoute(
            builder: (_) => GooglePickupMapPickerScreen(
              initial: initial,
              title: title,
            ),
          ),
        );
    if (result == null || !mounted) return;
    _setJemputTitik(lat: result.lat, lng: result.lng, alamat: result.alamat);
  }

  Future<void> _pickTujuanAntarLocation() async {
    final tipeLokasi = _selectedCategory?.tipeLokasi;
    final title = tipeLokasi == 'ojek'
        ? 'Antar Ke (Tujuan)'
        : 'Antar Ke (Pelanggan)';
    final initial = (_tujuanAntarLat != null && _tujuanAntarLng != null)
        ? gmaps.LatLng(_tujuanAntarLat!, _tujuanAntarLng!)
        : null;
    final result = await Navigator.of(context)
        .push<GooglePickupMapPickerResult>(
          MaterialPageRoute(
            builder: (_) =>
                GooglePickupMapPickerScreen(initial: initial, title: title),
          ),
        );
    if (result == null || !mounted) return;
    _setTujuanAntarTitik(
      lat: result.lat,
      lng: result.lng,
      alamat: result.alamat,
    );
  }

  Widget _buildTitikLokasiCard() {
    final tipeLokasi = _selectedCategory?.tipeLokasi;
    if (tipeLokasi == null) return const SizedBox.shrink();
    final labelTujuanAntar = tipeLokasi == 'ojek'
        ? 'Antar Ke (Tujuan)'
        : 'Antar Ke (Pelanggan)';
    // Jastip: field pertama = tempat belanja, bukan jemput orang — label
    // lebih sesuai konteks. ojek/kurir tidak berubah. Lihat catatan di
    // _pickJemputLocation().
    final labelJemput = tipeLokasi == 'jastip' ? 'Tempat Beli' : 'Titik Jemput';
    final placeholderJemput = tipeLokasi == 'jastip'
        ? 'Pilih tempat/toko beli barang'
        : 'Pilih titik jemput';
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'TITIK LOKASI',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF8892B0),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 12),
          _buildTitikLokasiRow(
            label: labelJemput,
            alamat: _jemputAlamat,
            placeholder: placeholderJemput,
            icon: Icons.pin_drop_outlined,
            onTap: _pickJemputLocation,
          ),
          // Multi-titik jemput — HANYA kategori Jastip (tipeLokasi=='jastip'),
          // bukan Ojek/Kurir. "Tempat Beli" bisa >1 (beli di 2 toko), "Antar
          // Ke (Pelanggan)" di bawah TETAP selalu 1 titik, tidak disentuh.
          // Sebelumnya UI ini salah ditaruh di _buildPickupCard() (kartu lama
          // 1-kolom) yang sudah tidak lagi dirender untuk kategori dengan
          // tipeLokasi != null seperti Jasa Titip — dipindah ke sini supaya
          // benar-benar muncul. Backend (BiddingService::createOrder) sudah
          // menerima `pickups` independen dari tipe_lokasi, tidak perlu ubah.
          if (tipeLokasi == 'jastip') ...[
            const SizedBox(height: 8),
            _buildLokasiItemTable(_firstPickupItems),
            for (int i = 0; i < _extraPickups.length; i++) ...[
              const SizedBox(height: 12),
              _buildExtraPickupRow(i),
              const SizedBox(height: 8),
              _buildLokasiItemTable(_extraPickups[i].items),
            ],
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _extraPickups.length >= 9
                  ? null
                  : () => setState(() => _extraPickups.add(_PickupRow())),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.bgWash,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, size: 16, color: AppColors.navy),
                    SizedBox(width: 6),
                    Text(
                      'Tambah Alamat Jemput',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          _buildTitikLokasiRow(
            label: labelTujuanAntar,
            alamat: _tujuanAntarAlamat,
            placeholder: 'Pilih ${labelTujuanAntar.toLowerCase()}',
            icon: Icons.flag_outlined,
            onTap: _pickTujuanAntarLocation,
          ),
        ],
      ),
    );
  }

  Widget _buildTitikLokasiRow({
    required String label,
    required String? alamat,
    required String placeholder,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final hasValue = alamat != null && alamat.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            color: Color(0xFF8892B0),
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: hasValue
                  ? AppColors.navy.withValues(alpha: 0.04)
                  : Colors.white,
              border: Border.all(
                color: hasValue ? AppColors.navy : AppColors.slate200,
                width: 1.5,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: hasValue ? AppColors.navy : AppColors.slate400,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hasValue ? alamat : placeholder,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: hasValue ? AppColors.navy : AppColors.slate400,
                    ),
                  ),
                ),
                Icon(
                  hasValue ? Icons.edit_outlined : Icons.search,
                  size: 16,
                  color: AppColors.slate400,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Rincian item PER TITIK LOKASI (kategori Jastip tipeLokasi=='jastip') ──
  //
  // Menggantikan tabel "Catatan untuk Mitra" LAMA (1 tabel global untuk
  // seluruh order, lihat _buildDeskripsiCard()/_buildTabel() di bawah) —
  // untuk kategori Jastip, tiap titik "Tempat Beli" sekarang punya tabel
  // rincian sendiri (3 kolom: nama item, qty, harga satuan). Field
  // `deskripsi` global & toggle "Catatan" (teks bebas) SENGAJA tidak lagi
  // dirender untuk kategori ini — fungsinya sudah digantikan tabel ini
  // (instruksi eksplisit, lihat _buildDeskripsiCard()). Opsional — pelanggan
  // boleh submit tanpa isi item sama sekali (list kosong = tidak dikirim).

  Widget _buildLokasiItemTable(List<_PickupItemRow> items) {
    final total = items.fold<int>(0, (s, r) => s + r.subtotal);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.bgWash,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'RINCIAN ITEM (OPSIONAL)',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      'NAMA ITEM',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF8892B0),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  SizedBox(width: 6),
                  SizedBox(
                    width: 52,
                    child: Text(
                      'QTY',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF8892B0),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'HARGA SATUAN',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF8892B0),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  SizedBox(width: 26),
                ],
              ),
            ),
            const SizedBox(height: 4),
            for (int i = 0; i < items.length; i++)
              _buildLokasiItemRow(items, i),
          ],
          const SizedBox(height: 6),
          GestureDetector(
            onTap: items.length >= 50
                ? null
                : () => setState(() => items.add(_PickupItemRow())),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.slate200),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, size: 14, color: AppColors.navy),
                  SizedBox(width: 6),
                  Text(
                    'Tambah Item',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (total > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Text(
                  'Total lokasi ini',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4B5680),
                  ),
                ),
                const Spacer(),
                Text(
                  _formatRp(total),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLokasiItemRow(List<_PickupItemRow> items, int i) {
    final row = items[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 4,
            child: JastipItemAutocompleteField(
              namaCtrl: row.namaCtrl,
              onNamaChanged: () => setState(() {}),
              onSuggestionPicked: (s) {
                row.hargaCtrl.text = s.hargaSatuan.toString();
                setState(() => row.hargaSatuan = s.hargaSatuan);
              },
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 52,
            child: TextField(
              controller: row.qtyCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (v) {
                final n = int.tryParse(v) ?? 1;
                setState(() => row.qty = n < 1 ? 1 : n);
              },
              style: const TextStyle(fontSize: 12, color: Color(0xFF1A2240)),
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 3,
            child: TextField(
              controller: row.hargaCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [_ThousandsFormatter()],
              textAlign: TextAlign.right,
              onChanged: (v) {
                final digits = v.replaceAll(RegExp(r'\D'), '');
                setState(
                  () => row.hargaSatuan =
                      digits.isEmpty ? 0 : int.parse(digits),
                );
              },
              style: const TextStyle(fontSize: 12, color: Color(0xFF1A2240)),
              decoration: InputDecoration(
                hintText: '0',
                hintStyle: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF8892B0),
                ),
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 26,
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: const Icon(Icons.close, size: 16, color: AppColors.danger),
              onPressed: () => setState(() {
                row.dispose();
                items.removeAt(i);
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPickupCard() {
    final hasPickup = _pickupAlamat != null && _pickupAlamat!.isNotEmpty;
    final labelPickup =
        _selectedCategory?.labelAlamatPickup?.toUpperCase() ?? 'ALAMAT PICKUP';
    final hasCustomLabel = _selectedCategory?.labelAlamatPickup != null;
    final placeholder = hasCustomLabel
        ? 'Pilih ${_selectedCategory!.labelAlamatPickup!.toLowerCase()}'
        : 'Pilih alamat pickup (toko, warung, dll)';
    final subtitle = hasCustomLabel
        ? 'Titik jemput mitra'
        : 'Tempat mitra ambil/beli barang';
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            labelPickup,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF8892B0),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 11, color: Color(0xFF8892B0)),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _pickPickupLocation,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: hasPickup
                    ? AppColors.navy.withValues(alpha: 0.04)
                    : Colors.white,
                border: Border.all(
                  color: hasPickup ? AppColors.navy : AppColors.slate200,
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    hasCustomLabel
                        ? Icons.pin_drop_outlined
                        : Icons.store_mall_directory_outlined,
                    size: 20,
                    color: hasPickup ? AppColors.navy : AppColors.slate400,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      hasPickup ? _pickupAlamat! : placeholder,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: hasPickup ? AppColors.navy : AppColors.slate400,
                      ),
                    ),
                  ),
                  Icon(
                    hasPickup ? Icons.edit_outlined : Icons.search,
                    size: 16,
                    color: AppColors.slate400,
                  ),
                ],
              ),
            ),
          ),
          for (int i = 0; i < _extraPickups.length; i++) ...[
            const SizedBox(height: 8),
            _buildExtraPickupRow(i),
          ],
          const SizedBox(height: 10),
          GestureDetector(
            onTap: _extraPickups.length >= 9
                ? null
                : () => setState(() => _extraPickups.add(_PickupRow())),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.bgWash,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.slate200),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, size: 16, color: AppColors.navy),
                  SizedBox(width: 6),
                  Text(
                    'Tambah Alamat Jemput',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Satu baris titik jemput TAMBAHAN (index >= 1 secara konsep — titik
  /// pertama tetap dirender terpisah di atas). Tombol hapus (×) selalu ada
  /// karena baris ini sendiri sudah opsional (beda dari `_buildTabelRow`
  /// yang minimal 1 baris wajib).
  Widget _buildExtraPickupRow(int index) {
    final row = _extraPickups[index];
    final hasValue = row.alamat != null && row.alamat!.isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => _pickExtraPickupLocation(index),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: hasValue
                    ? AppColors.navy.withValues(alpha: 0.04)
                    : Colors.white,
                border: Border.all(
                  color: hasValue ? AppColors.navy : AppColors.slate200,
                  width: 1.5,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.store_mall_directory_outlined,
                    size: 20,
                    color: hasValue ? AppColors.navy : AppColors.slate400,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      hasValue ? row.alamat! : 'Pilih alamat jemput lain',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: hasValue ? AppColors.navy : AppColors.slate400,
                      ),
                    ),
                  ),
                  Icon(
                    hasValue ? Icons.edit_outlined : Icons.search,
                    size: 16,
                    color: AppColors.slate400,
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          width: 30,
          child: IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            icon: const Icon(Icons.close, size: 18, color: AppColors.danger),
            onPressed: () {
              setState(() {
                for (final r in _extraPickups[index].items) {
                  r.dispose();
                }
                _extraPickups.removeAt(index);
              });
              // Hapus titik jemput ikut ubah ongkir mampir & rute (master
              // spec §2.3/§3) — recompute live, sama pola dengan
              // tambah/pilih titik di _pickExtraPickupLocation().
              _maybeRequestEstimasi();
              _maybeUpdateRoutePolyline();
            },
          ),
        ),
      ],
    );
  }

  Widget _buildEstimasiBanner() {
    if (_loadingEstimasi && _estimasi == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.navy.withValues(alpha: 0.04),
          border: Border.all(color: AppColors.navy.withValues(alpha: 0.15)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: const [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.navy,
              ),
            ),
            SizedBox(width: 10),
            Text(
              'Menghitung estimasi…',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.navy,
              ),
            ),
          ],
        ),
      );
    }
    final est = _estimasi;
    if (est == null) return const SizedBox.shrink();
    final jarakStr = est.jarakKm.toStringAsFixed(1);
    // Jastip multi-lokasi (>1 titik jemput) — backend `estimasi-harga`
    // (branch `sumber=='multi_warung'`, `JastipMultiWarungOngkirService::
    // hitungRinci()`) sekarang balikin `rincian_ongkir[]`: 1 baris per
    // titik jemput, urutan SAMA PERSIS dgn `pickups[]` yg dikirim di
    // request (lihat _buildPickupsPayload() / _maybeRequestEstimasi()) —
    // titik pertama = _jemputAlamat, sisanya = _extraPickups berurutan.
    // Endpoint cuma balikin lat/lng per baris (bukan nama), jadi label
    // "lokasi pertama"/"lokasi ke-N" dipakai (bukan alamat teks) — cukup
    // sesuai contoh copy master spec §2.4 ("Rp3.000 dari lokasi pertama").
    final jastipMultiAktif =
        _selectedCategory?.tipeLokasi == 'jastip' && _extraPickups.isNotEmpty;
    final totalLokasi = jastipMultiAktif ? _extraPickups.length + 1 : 0;
    final rincian = est.rincianOngkir;
    final hasRincianBreakdown =
        jastipMultiAktif && rincian.length == totalLokasi;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.calculate_outlined, size: 18, color: AppColors.navy),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Estimasi ${_formatRp(est.estimasiHarga)} · $jarakStr km',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                if (hasRincianBreakdown) ...[
                  const SizedBox(height: 4),
                  Text(
                    _rincianOngkirBreakdownText(rincian),
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFF8892B0),
                      height: 1.4,
                    ),
                  ),
                ] else if (jastipMultiAktif) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Ongkir total mampir $totalLokasi lokasi',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFF8892B0),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_loadingEstimasi)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.navy,
              ),
            ),
        ],
      ),
    );
  }

  /// Rincian ongkir final per-lokasi ala master spec §2.4: "Rp3.000 dari
  /// lokasi pertama + Rp4.000 dari lokasi ke-2 = Rp7.000". `rincian`
  /// diasumsikan sudah urutan yang sama dgn titik jemput lokal (caller
  /// wajib cek `hasRincianBreakdown` — length match — sebelum panggil ini).
  String _rincianOngkirBreakdownText(List<RincianOngkirLokasi> rincian) {
    final parts = <String>[];
    var total = 0;
    for (var i = 0; i < rincian.length; i++) {
      final label = i == 0 ? 'lokasi pertama' : 'lokasi ke-${i + 1}';
      final kontribusi = rincian[i].kontribusi;
      total += kontribusi;
      parts.add('${_formatRp(kontribusi)} dari $label');
    }
    return '${parts.join(' + ')} = ${_formatRp(total)}';
  }

  Widget _buildCtaBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      decoration: BoxDecoration(
        color: AppColors.bgWash,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildCtaButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildCtaButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: (_isFormValid && !_submitting) ? _cariMitra : null,
        icon: _submitting
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: AppColors.navyDark,
                ),
              )
            : const Icon(Icons.search, size: 22),
        label: Text(
          _submitting ? 'Mencari mitra…' : 'Cari Mitra',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.gold,
          foregroundColor: AppColors.navyDark,
          disabledBackgroundColor: AppColors.slate200,
          disabledForegroundColor: AppColors.slate400,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 6,
          shadowColor: AppColors.gold.withValues(alpha: 0.5),
        ),
      ),
    );
  }

  Widget _card({required Widget child, VoidCallback? onTap}) {
    final container = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.slate200),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return container;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: container,
      ),
    );
  }
}

String _formatRp(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return 'Rp ${buf.toString()}';
}

// Nama bulan hand-rolled (bukan DateFormat 'id_ID') — app tidak pernah
// panggil initializeDateFormatting, locale id_ID belum tentu ter-load.
const List<String> _bulanSingkatId = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

String _formatJadwal(DateTime d) {
  final jam =
      '${d.hour.toString().padLeft(2, '0')}'
      ':${d.minute.toString().padLeft(2, '0')}';
  return '${d.day} ${_bulanSingkatId[d.month - 1]} ${d.year} · $jam';
}

// ════════════════════════════════════════════════════════════════════════
// CATEGORY PICKER SHEET — duplikasi dari form_order_screen.dart karena
// class asli private (prefix _), tidak bisa diimpor lintas file.
// form_order_screen.dart TIDAK diubah (tetap punya salinannya sendiri).
// ════════════════════════════════════════════════════════════════════════
class _CategorySheet extends StatelessWidget {
  final Kategori? selected;
  final List<Kategori> items;
  const _CategorySheet({required this.selected, required this.items});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, controller) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: ListView.builder(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          itemCount: items.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Pilih Kategori',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1A2240),
                  ),
                ),
              );
            }
            final k = items[i - 1];
            final isSelected = selected?.id == k.id;
            return ListTile(
              onTap: () => Navigator.of(context).pop(k),
              leading: KategoriIconWidget(
                kategori: k,
                size: 24,
                color: AppColors.navyDark,
              ),
              title: Text(k.nama),
              subtitle: Text('Mulai ${_formatRp(k.hargaMinimum)}'),
              trailing: isSelected
                  ? const Icon(Icons.check_circle, color: AppColors.navy)
                  : null,
            );
          },
        ),
      ),
    );
  }
}
