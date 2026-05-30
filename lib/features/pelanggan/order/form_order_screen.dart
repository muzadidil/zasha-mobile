// Form order — konsep bidding ala inDrive.
// User set budget + alamat, lalu tap "Cari Mitra" untuk masuk ke bidding screen
// (radar pulse → offer cards dari mitra).
//
// Logic backend (payload + Riverpod) dipertahankan. Layout di-redesign.

import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/errors/user_friendly_error.dart';
import '../../../core/realtime/pusher_service.dart';
import '../../../theme/colors.dart';
import '../akun/data/alamat_repository.dart';
import '../dashboard/categories.dart';
import '../dashboard/data/kategori_repository.dart';
import 'data/bidding_repository.dart';
import 'data/route_repository.dart';
import 'domain/bidding_order.dart';
import 'domain/order_offer.dart';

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

class _ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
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

class FormOrderScreen extends ConsumerStatefulWidget {
  final String? initialKategoriId;

  const FormOrderScreen({super.key, this.initialKategoriId});

  @override
  ConsumerState<FormOrderScreen> createState() => _FormOrderScreenState();
}

class _FormOrderScreenState extends ConsumerState<FormOrderScreen> {
  static const int _budgetFloor = 10000; // hard floor backend (min Rp 10.000)
  static const int _budgetStep = 5000;
  static const int _budgetMax = 1000000;

  Kategori? _selectedCategory;
  final _descController = TextEditingController();

  // Mode catatan: false = teks bebas, true = tabel keterangan + nominal
  bool _useTabel = false;
  final List<_TabelRow> _tabelRows = <_TabelRow>[];

  int _budget = _budgetFloor;
  String _alamatMode = 'saved'; // 'saved' | 'gps'
  final String _metodeBayar = 'cash';
  bool _submitting = false;

  // ── Map header display state ────────────────────────────────────────
  // Cuma untuk visual context — TIDAK mengubah _resolveLatLng() yang
  // dipanggil di submit path. Map track koord yang sama yang bakal
  // dikirim ke backend (default Gresik kalau saved, GPS kalau gps).
  final MapController _mapController = MapController();
  double? _displayLat;
  double? _displayLng;
  bool _resolvingDisplay = false;
  // Counter buat invalidate response stale kalau user toggle cepet.
  int _displayTicket = 0;

  int get _budgetMin => _selectedCategory?.hargaMinimum ?? _budgetFloor;

  // Fallback koordinat Gresik — DIPAKAI HANYA untuk mode 'gps' saat
  // permission denied / timeout. Untuk mode 'saved', tidak ada fallback —
  // wajib pakai koord dari alamat tersimpan (lihat _savedAlamatCoord).
  static const double _defaultLat = -7.1556;
  static const double _defaultLng = 112.6531;

  int get _totalTabel => _tabelRows.fold(0, (s, r) => s + r.nominal);

  /// Alamat default pelanggan dari API (bukan in-memory legacy). Null kalau
  /// pelanggan belum punya alamat tersimpan atau provider belum loaded.
  /// Pakai `ref.watch` supaya UI rebuild kalau user nambah/hapus alamat
  /// dari layar Profil → balik ke form.
  AlamatPelanggan? get _savedAlamatDefault {
    final list = ref.watch(alamatsProvider).value?.alamats ?? const [];
    if (list.isEmpty) return null;
    return list.firstWhere(
      (a) => a.isDefault,
      orElse: () => list.first,
    );
  }

  /// Koord dari alamat default. Null kalau:
  /// - belum ada alamat tersimpan, ATAU
  /// - ada alamat tapi lokasi_lat/lng-nya null (alamat lama sebelum map
  ///   picker — pelanggan harus edit ulang via Profil).
  ({double lat, double lng})? get _savedAlamatCoord {
    final a = _savedAlamatDefault;
    if (a == null) return null;
    final lat = a.lokasiLat;
    final lng = a.lokasiLng;
    if (lat == null || lng == null) return null;
    return (lat: lat, lng: lng);
  }

  /// True kalau mode 'saved' tapi gak ada coord valid → submit harus
  /// di-block. Untuk mode 'gps' selalu true (GPS path punya fallback
  /// sendiri).
  bool get _savedAlamatMissingCoord =>
      _alamatMode == 'saved' && _savedAlamatCoord == null;

  String get _savedAlamatLabel => _savedAlamatDefault?.label ?? 'Belum ada';
  String get _savedAlamatDetail =>
      _savedAlamatDefault?.alamat ?? 'Tambahkan alamat dulu di menu Profil';

  @override
  void initState() {
    super.initState();
    _tabelRows.add(_TabelRow());
    // _selectedCategory akan di-set saat data dari kategoriListProvider tiba.
    // Lihat _ensureSelectedCategory() yang dipanggil dari build().
    // Trigger resolve koord awal untuk map header — pakai postFrame supaya
    // setState gak diluar build pass.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshDisplayCoord();
    });
  }

  /// Resolve koord untuk visual map header. Pakai _resolveLatLng() yang
  /// SAMA dengan submit path — single source of truth. Ticket counter
  /// invalidate response yang udah stale (mis. user toggle cepet dari
  /// GPS → saved sebelum GPS selesai).
  Future<void> _refreshDisplayCoord() async {
    final ticket = ++_displayTicket;
    setState(() => _resolvingDisplay = true);
    try {
      final c = await _resolveLatLng();
      if (!mounted || ticket != _displayTicket) return;
      if (c == null) {
        // mode 'saved' tapi gak ada alamat tersimpan valid → map empty
        // state. Submit di-block lewat _isFormValid.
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
      _mapController.move(LatLng(c.lat, c.lng), 16);
    } catch (_) {
      if (!mounted || ticket != _displayTicket) return;
      setState(() => _resolvingDisplay = false);
    }
  }

  /// Wrapper buat toggle alamat — pertahankan setState mode + trigger
  /// refresh map. Toggle behavior asli (switch mode) gak berubah.
  void _onAlamatModeChanged(String mode) {
    setState(() => _alamatMode = mode);
    _refreshDisplayCoord();
  }

  // Resolve kategori awal dari list API. Cocokkan dengan initialKategoriId
  // (slug) bila ada, kalau tidak pakai kategori pertama dari API.
  void _ensureSelectedCategory(List<Kategori> list) {
    if (list.isEmpty) return;
    final stillValid = _selectedCategory != null &&
        list.any((k) => k.id == _selectedCategory!.id);
    if (stillValid) return;
    Kategori? picked;
    final slug = widget.initialKategoriId;
    if (slug != null) {
      for (final k in list) {
        if (k.slug == slug) {
          picked = k;
          break;
        }
      }
    }
    picked ??= list.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedCategory = picked;
        if (_budget < picked!.hargaMinimum) {
          _budget = picked.hargaMinimum;
        }
      });
    });
  }

  @override
  void dispose() {
    _descController.dispose();
    for (final r in _tabelRows) {
      r.dispose();
    }
    _mapController.dispose();
    super.dispose();
  }

  bool get _isFormValid {
    if (_selectedCategory == null) return false;
    if (_budget < _budgetMin) return false;
    // Saat mode 'saved', alamat tersimpan WAJIB punya lat/lng. Tidak ada
    // fallback Gresik — backend harus dapat koord beneran.
    if (_savedAlamatMissingCoord) return false;
    return true;
  }

  String get _alamatLabel => _alamatMode == 'gps'
      ? 'Lokasi saat ini (GPS)'
      : '$_savedAlamatLabel — $_savedAlamatDetail';

  void _onPlus() {
    if (_budget < _budgetMax) {
      setState(() => _budget += _budgetStep);
    }
  }

  void _onMinus() {
    if (_budget > _budgetMin) {
      setState(() => _budget -= _budgetStep);
    }
  }

  void _onChip(int v) {
    final next = _budget + v;
    setState(() => _budget = next > _budgetMax ? _budgetMax : next);
  }

  Future<void> _pickCategory(List<Kategori> all) async {
    final picked = await showModalBottomSheet<Kategori>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategorySheet(
        selected: _selectedCategory,
        items: all,
      ),
    );
    if (picked != null) {
      setState(() {
        _selectedCategory = picked;
        if (_budget < picked.hargaMinimum) {
          _budget = picked.hargaMinimum;
        }
      });
    }
  }

  /// Single source of truth untuk koord submit + display.
  ///
  /// - mode 'saved' → koord dari alamat default pelanggan. Null kalau
  ///   belum ada alamat tersimpan / lat/lng-nya null (TIDAK fallback ke
  ///   Gresik — submit harus di-block lewat `_isFormValid`).
  /// - mode 'gps'   → posisi GPS sekarang. Fallback ke Gresik default
  ///   kalau permission denied / timeout (perilaku lama dipertahankan).
  Future<({double lat, double lng})?> _resolveLatLng() async {
    if (_alamatMode != 'gps') {
      return _savedAlamatCoord;
    }
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return (lat: _defaultLat, lng: _defaultLng);
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      return (lat: pos.latitude, lng: pos.longitude);
    } catch (_) {
      return (lat: _defaultLat, lng: _defaultLng);
    }
  }

  List<Map<String, dynamic>>? _buildRincian() {
    if (!_useTabel) return null;
    final filled = _tabelRows
        .where((r) =>
            r.keteranganCtrl.text.trim().isNotEmpty || r.nominal > 0)
        .toList(growable: false);
    if (filled.isEmpty) return null;
    return filled
        .map((r) => {
              'keterangan': r.keteranganCtrl.text.trim(),
              'nominal': r.nominal,
            })
        .toList(growable: false);
  }

  Future<void> _cariMitra() async {
    if (!_isFormValid || _submitting) return;
    setState(() => _submitting = true);

    try {
      final coord = await _resolveLatLng();
      if (coord == null) {
        // Defensive — _isFormValid harusnya udah block submit, tapi kalau
        // race (mis. alamat dihapus dari layar lain) tetap di-handle.
        if (!mounted) return;
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Tambahkan alamat di Profil dulu'),
            backgroundColor: AppColors.danger,
            action: SnackBarAction(
              label: 'Ke Profil',
              textColor: Colors.white,
              onPressed: () => context.push('/akun/alamat'),
            ),
          ),
        );
        return;
      }
      final order = await ref.read(biddingRepositoryProvider).createOrder(
            kategoriId: _selectedCategory!.id,
            deskripsi: _descController.text.trim().isEmpty
                ? null
                : _descController.text.trim(),
            hargaAjuan: _budget,
            alamat: _alamatLabel,
            lokasiLat: coord.lat,
            lokasiLng: coord.lng,
            metodeBayar: _metodeBayar,
            timeoutSeconds: 60, // 1 menit — auto-cancel kalau no mitra
            rincian: _buildRincian(),
          );

      if (!mounted) return;
      setState(() => _submitting = false);

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _BiddingScreen(
            initialOrder: order,
            kategori: _selectedCategory!,
            step: _budgetStep,
            minimum: _budgetMin,
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      // 422 = business rule blocker (active order, unrated, harga di bawah
      // minimum, blacklist). Pakai modal AlertDialog supaya message
      // backend ke-display utuh (sering panjang) + CTA ke /riwayat buat
      // case "selesaikan order dulu" / "beri rating dulu". Non-422
      // (network/server) tetap pakai SnackBar — error transient.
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
          SnackBar(
            content: Text(e.message),
            backgroundColor: AppColors.danger,
          ),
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
      loading: () => const _FormLoadingScaffold(),
      error: (e, _) => _FormErrorScaffold(
        message: e is ApiException
            ? e.message
            : 'Gagal memuat kategori. Cek koneksi lalu coba lagi.',
        onRetry: () => ref.invalidate(kategoriListProvider),
      ),
      data: (list) {
        if (list.isEmpty) {
          return _FormErrorScaffold(
            message: 'Belum ada kategori tersedia.',
            onRetry: () => ref.invalidate(kategoriListProvider),
          );
        }
        _ensureSelectedCategory(list);
        final cat = _selectedCategory ?? list.first;
        return Scaffold(
          backgroundColor: AppColors.bgWash,
          body: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 140),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(),
                    _buildMapHeader(),
                    Padding(
                      padding:
                          const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Column(
                        children: [
                          _buildKategoriCard(cat, list),
                          const SizedBox(height: 14),
                          _buildAlamatCard(),
                          const SizedBox(height: 14),
                          _buildBudgetCard(),
                          const SizedBox(height: 14),
                          _buildDeskripsiCard(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: _buildCtaBar(),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Header navy ─────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.only(top: 52, left: 16, right: 16, bottom: 60),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark, AppColors.navyDeepest],
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => context.go('/home'),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Buat Pesanan',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Atur tawaranmu ala inDrive',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Map header ──────────────────────────────────────────────────────────
  // Visual context aja — read-only (gak bisa pan/zoom). Pin statis di tengah
  // mark koord yang bakal di-submit. Track _alamatMode lewat _displayLat/Lng
  // yang di-refresh saat toggle berubah. OSM tile (no Google Maps SDK key).
  Widget _buildMapHeader() {
    final h = MediaQuery.of(context).size.height * 0.37;
    final hasCoord = _displayLat != null && _displayLng != null;
    return SizedBox(
      height: h,
      width: double.infinity,
      child: Stack(
        children: [
          if (hasCoord)
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: LatLng(_displayLat!, _displayLng!),
                initialZoom: 16,
                minZoom: 4,
                maxZoom: 19,
                interactionOptions:
                    const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'online.zasha.zasha_mobile',
                  maxNativeZoom: 19,
                  tileProvider: NetworkTileProvider(),
                ),
              ],
            )
          else
            Container(color: AppColors.slate200),

          // Static pin di tengah — offset 48px supaya ujung pin yang mark
          // posisi (sama pola dgn map_picker_screen).
          if (hasCoord)
            IgnorePointer(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 48),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_pin,
                        size: 44,
                        color: AppColors.danger,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.4),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Loading overlay saat _resolveLatLng() lagi jalan (mis. GPS
          // first-time fetch). Cuma muncul kalau belum punya coord sama
          // sekali — biar gak nge-flicker tiap toggle.
          if (_resolvingDisplay && !hasCoord)
            Container(
              color: AppColors.slate200,
              alignment: Alignment.center,
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: AppColors.navy),
                  SizedBox(height: 10),
                  Text(
                    'Mendeteksi lokasi…',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.slate600,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

          // Empty state — lokasi belum siap & gak lagi loading.
          if (!hasCoord && !_resolvingDisplay)
            Container(
              color: AppColors.slate200,
              alignment: Alignment.center,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.map_outlined,
                        size: 36, color: AppColors.slate600),
                    SizedBox(height: 8),
                    Text(
                      'Pilih alamat di Profil dulu ↓',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate800,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Attribution OSM (TOS wajib).
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                '© OpenStreetMap contributors',
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.slate800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Card: Kategori ──────────────────────────────────────────────────────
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
              child: Icon(cat.icon, size: 26, color: AppColors.navyDark),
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

  // ── Card: Alamat ────────────────────────────────────────────────────────
  Widget _buildAlamatCard() {
    final showWarning = _savedAlamatMissingCoord;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'ALAMAT TUJUAN',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF8892B0),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _alamatOption(
                  selected: _alamatMode == 'saved',
                  icon: Icons.location_on_outlined,
                  title: 'Alamat tersimpan',
                  subtitle: _savedAlamatLabel,
                  onTap: () => _onAlamatModeChanged('saved'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _alamatOption(
                  selected: _alamatMode == 'gps',
                  icon: Icons.gps_fixed,
                  title: 'Lokasi saat ini',
                  subtitle: 'GPS aktif',
                  onTap: () => _onAlamatModeChanged('gps'),
                ),
              ),
            ],
          ),
          if (showWarning) ...[
            const SizedBox(height: 10),
            _buildAlamatWarning(),
          ],
        ],
      ),
    );
  }

  /// Inline warning saat saved-mode tapi gak ada alamat tersimpan dgn
  /// koord valid. Submit auto-disabled lewat _isFormValid; warning ini
  /// kasih CTA ke layar Profil supaya user tau cara fix-nya.
  Widget _buildAlamatWarning() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline,
              color: AppColors.danger, size: 18),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Tambahkan alamat dulu di Profil — pilih lokasi di peta.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => context.push('/akun/alamat'),
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Ke Profil',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _alamatOption({
    required bool selected,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppColors.navy : Colors.white,
          border: Border.all(
            color: selected ? AppColors.navy : AppColors.slate200,
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? AppColors.gold : AppColors.navy,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF1A2240),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: selected
                    ? Colors.white.withValues(alpha: 0.75)
                    : const Color(0xFF8892B0),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Card: Budget (besar, ala inDrive) ───────────────────────────────────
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
            children: [
              _quickChip(5000),
              _quickChip(10000),
              _quickChip(25000),
            ],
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

  // ── Card: Deskripsi (opsional) ──────────────────────────────────────────
  Widget _buildDeskripsiCard() {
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
              _modeToggle(),
            ],
          ),
          const SizedBox(height: 10),
          if (_useTabel) _buildTabel() else _buildCatatan(),
        ],
      ),
    );
  }

  Widget _modeToggle() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgWash,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _modeTab(label: 'Catatan', active: !_useTabel, onTap: () {
            setState(() => _useTabel = false);
          }),
          _modeTab(label: 'Tabel', active: _useTabel, onTap: () {
            setState(() => _useTabel = true);
          }),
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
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
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: active
                ? const Color(0xFF1A2240)
                : const Color(0xFF8892B0),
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
        hintStyle: const TextStyle(
          fontSize: 13,
          color: Color(0xFF8892B0),
        ),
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
        // Header kolom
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
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  'NOMINAL',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              SizedBox(width: 30),
            ],
          ),
        ),
        // Rows
        ...List.generate(_tabelRows.length, _buildTabelRow),
        const SizedBox(height: 8),
        // Tombol tambah baris
        OutlinedButton.icon(
          onPressed: () => setState(() => _tabelRows.add(_TabelRow())),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Tambah baris'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.navy,
            side: BorderSide(color: AppColors.navy.withValues(alpha: 0.3)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10),
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        // Total perkiraan
        if (_totalTabel > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.bgWash,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Text(
                    'TOTAL PERKIRAAN',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF4B5680),
                      letterSpacing: 0.4,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _formatRp(_totalTabel),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTabelRow(int i) {
    final row = _tabelRows[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: TextField(
              controller: row.keteranganCtrl,
              style: const TextStyle(fontSize: 12, color: Color(0xFF1A2240)),
              decoration: _denseInput(
                hint: i == 0 ? 'Mis. Nasi padang' : 'Item lain',
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: row.nominalCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                _ThousandsFormatter(),
              ],
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1A2240),
              ),
              decoration: _denseInput(hint: '0', prefix: 'Rp '),
              onChanged: (v) {
                final n = int.tryParse(v.replaceAll('.', '')) ?? 0;
                setState(() => row.nominal = n);
              },
            ),
          ),
          SizedBox(
            width: 30,
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: Icon(
                Icons.close,
                size: 18,
                color: _tabelRows.length > 1
                    ? AppColors.danger
                    : AppColors.slate200,
              ),
              onPressed: _tabelRows.length > 1
                  ? () => setState(() {
                        _tabelRows.removeAt(i).dispose();
                      })
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _denseInput({String? hint, String? prefix}) {
    return InputDecoration(
      hintText: hint,
      prefixText: prefix,
      isDense: true,
      filled: true,
      fillColor: AppColors.bgWash,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF8892B0)),
      prefixStyle: const TextStyle(
        fontSize: 11,
        color: Color(0xFF8892B0),
        fontWeight: FontWeight.w700,
      ),
    );
  }

  // ── Bottom CTA bar ──────────────────────────────────────────────────────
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
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _isFormValid ? _cariMitra : null,
            icon: const Icon(Icons.search, size: 22),
            label: const Text(
              'Cari Mitra',
              style: TextStyle(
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
        ),
      ),
    );
  }

  // ── White card helper ───────────────────────────────────────────────────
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

// ════════════════════════════════════════════════════════════════════════
// CATEGORY PICKER SHEET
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
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.slate200,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Pilih Kategori',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1A2240),
                  ),
                ),
              ),
            ),
            Expanded(
              child: GridView.builder(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 0.9,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final c = items[i];
                  final isSel = selected?.id == c.id;
                  return GestureDetector(
                    onTap: () => Navigator.pop(context, c),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSel ? AppColors.navy : Colors.white,
                        border: Border.all(
                          color: isSel ? AppColors.navy : AppColors.slate200,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            c.icon,
                            size: 28,
                            color: isSel ? Colors.white : AppColors.navy,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            c.nama,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isSel
                                  ? Colors.white
                                  : const Color(0xFF1A2240),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════
// BIDDING SCREEN (radar pulse + offer cards from mitra)
// ════════════════════════════════════════════════════════════════════════
class _BiddingScreen extends ConsumerStatefulWidget {
  final BiddingOrder initialOrder;
  final Kategori kategori;
  final int step;
  final int minimum;

  const _BiddingScreen({
    required this.initialOrder,
    required this.kategori,
    required this.step,
    required this.minimum,
  });

  @override
  ConsumerState<_BiddingScreen> createState() => _BiddingScreenState();
}

class _BiddingScreenState extends ConsumerState<_BiddingScreen>
    with SingleTickerProviderStateMixin {
  static const _palette = <Color>[
    Color(0xFF1F8A5B),
    Color(0xFFD45D9C),
    Color(0xFF2A6FDB),
    Color(0xFFE07A2F),
    Color(0xFF8B5CF6),
  ];

  late BiddingOrder _order = widget.initialOrder;
  List<OrderOffer> _apiOffers = const [];
  final Set<int> _rejectedOfferIds = <int>{};
  late int _currentBid = widget.initialOrder.hargaAjuan;
  bool _matched = false;
  OrderOffer? _matchedApiOffer;
  Timer? _pollTimer;
  Timer? _countdownTimer;

  // Pusher realtime — subscribe channel `private-order.{uuid}`.
  // Listener handle TawaranMasuk (refresh offers) + OrderSepakat (auto matched
  // kalau accept dari device lain). Polling tetap jalan sebagai fallback
  // interval extended (15s default, 5s kalau Pusher gak available).
  StreamSubscription<OrderRealtimeEvent>? _rtSub;

  // In-flight guard untuk _poll — Pusher event burst bisa trigger 5+ _poll
  // bersamaan, plus polling timer juga firing. Tanpa guard, response yang
  // mendarat last "menang" setState, bisa overwrite state newer dgn older.
  bool _polling = false;
  bool _accepting = false;
  bool _timedOut = false;
  bool _cancellingForTimeout = false;
  // In-flight guard untuk PATCH raise harga. Disable tombol + sembunyiin
  // double-tap.
  bool _raisingHarga = false;

  // ── Radar map background ────────────────────────────────────────────
  // Map OSM di belakang radar pulse — visual context "area pencarian"
  // di sekitar lokasi pelanggan. Zoom out tiap 5 detik dengan animasi
  // smooth (pinch-zoom feel, 1.8 detik per langkah, 0.5 level/step).
  // Min cap di zoom 12 (~5km radius) supaya gak jadi peta dunia kalau
  // order lama matched.
  final MapController _radarMapController = MapController();
  Timer? _zoomOutTimer;
  AnimationController? _zoomAnimController;
  Animation<double>? _zoomAnim;
  double _zoomAnimFrom = _radarStartZoom;
  double _zoomAnimTo = _radarStartZoom;
  static const double _radarStartZoom = 17;
  static const double _radarMinZoom = 12;
  static const double _radarZoomStep = 0.5;
  static const Duration _radarZoomInterval = Duration(seconds: 5);
  static const Duration _radarZoomAnimDuration = Duration(milliseconds: 1800);
  double _radarZoom = _radarStartZoom;

  @override
  void initState() {
    super.initState();
    _poll();
    // Polling interval adaptif (lihat AppConfig.pollingFallbackInterval):
    //   - Pusher configured → 15s (reconciliation only)
    //   - Pusher NOT configured → 5s (perilaku lama, biar 60s bidding window
    //     tetep nge-cover semua offer)
    _pollTimer = Timer.periodic(
      AppConfig.pollingFallbackInterval,
      (_) => _poll(),
    );
    _initRealtime();
    // Ticker terpisah 1 detik buat refresh label countdown + cek expiry.
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {}); // rebuild buat update label MM:SS
      _checkTimeout();
    });
    // Zoom out tiap 5 detik dengan animasi smooth (pinch feel) untuk kesan
    // "area pencarian membesar". Stop di zoom 12 — lebih dari itu skala
    // terlalu kasar buat user ngerti konteks lokasi.
    _zoomAnimController = AnimationController(
      vsync: this,
      duration: _radarZoomAnimDuration,
    )..addListener(_onZoomAnimTick);
    _zoomOutTimer = Timer.periodic(_radarZoomInterval, (_) => _triggerZoomStep());
  }

  void _triggerZoomStep() {
    if (!mounted) return;
    final ctrl = _zoomAnimController;
    if (ctrl == null) return;
    // Sudah hit cap → stop trigger
    if (_radarZoom <= _radarMinZoom) return;
    // Animation lagi jalan → biarin selesai dulu
    if (ctrl.isAnimating) return;
    final target = (_radarZoom - _radarZoomStep).clamp(_radarMinZoom, _radarStartZoom);
    _zoomAnimFrom = _radarZoom;
    _zoomAnimTo = target;
    _zoomAnim = Tween<double>(begin: _zoomAnimFrom, end: _zoomAnimTo)
        .animate(CurvedAnimation(parent: ctrl, curve: Curves.easeInOut));
    ctrl
      ..reset()
      ..forward().whenComplete(() {
        if (!mounted) return;
        _radarZoom = _zoomAnimTo;
      });
  }

  void _onZoomAnimTick() {
    if (!mounted) return;
    final anim = _zoomAnim;
    if (anim == null) return;
    _radarMapController.move(
      LatLng(_order.lokasiLat, _order.lokasiLng),
      anim.value,
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _zoomOutTimer?.cancel();
    _zoomAnimController?.removeListener(_onZoomAnimTick);
    _zoomAnimController?.dispose();
    _radarMapController.dispose();
    _rtSub?.cancel();
    // Decrement Pusher channel ref-count. _MatchedScreen mungkin masih
    // subscribe channel sama — service handle ref-counting, channel asli baru
    // di-unsubscribe saat ref-count = 0.
    PusherService.instance.unsubscribeOrder(_order.uuid);
    super.dispose();
  }

  Future<void> _initRealtime() async {
    final stream = await PusherService.instance.subscribeOrder(_order.uuid);
    if (!mounted) {
      // Race: dispose ran during await. Compensate ref-count.
      await PusherService.instance.unsubscribeOrder(_order.uuid);
      return;
    }
    _rtSub = stream.listen(_onRealtimeEvent);
    // Reconciliation poll: event apapun yang fire BETWEEN order creation +
    // channel-ready window di-loss oleh Pusher (no event replay). _poll
    // setelah subscribe ready bikin offer awal kelihatan dalam <1s instead
    // of nunggu 15s pollTimer.
    _poll();
  }

  void _onRealtimeEvent(OrderRealtimeEvent event) {
    if (!mounted) return;
    // Setelah matched, _BiddingScreen state masih hidup (widget masih
    // di-mount, build cuma return _MatchedScreen sbg child). Event tetep
    // di-deliver ke handler ini, tapi kita ignore — _MatchedScreen punya
    // handler-nya sendiri (ref-counted via PusherService).
    if (_matched) return;
    switch (event) {
      case TawaranMasukEvent():
        // Offer baru masuk — fastest path: refetch /status biar offer list +
        // status sinkron. Polling fallback tetap jalan tapi event ini bikin
        // UX instan.
        _poll();
      case OrderSepakatEvent():
        // Status flip ke sepakat (mis. accept dari device lain) — refetch
        // supaya _order.zasha + harga_sepakat ke-update sebelum render
        // matched view.
        _poll();
      case OrderStatusChangedEvent(status: final s):
        // Status change apa pun → refetch. Gak risk salah render.
        if (s.isNotEmpty) _poll();
      case OrderBerjalanEvent() || MitraLocationUpdatedEvent():
        // Tidak relevan di bidding screen (status pre-sepakat) — diabaikan.
        break;
    }
  }

  // ── Countdown helpers ───────────────────────────────────────────────────
  Duration get _remaining {
    final to = _order.timeoutAt;
    if (to == null) return Duration.zero;
    final d = to.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  String get _remainingLabel {
    final r = _remaining;
    final mm = r.inMinutes.toString().padLeft(2, '0');
    final ss = (r.inSeconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  // Dipanggil setiap detik. Kalau order:
  // - sudah matched / sudah timed-out / lagi accept / lagi cancel → skip.
  // - timeoutAt belum kelewat → skip.
  // - status sudah pindah dari biddable (mis. backend flip ke sepakat) →
  //   stop ticker, biar _poll yang handle render matched.
  // Selain itu trigger auto-cancel.
  void _checkTimeout() {
    if (_timedOut || _matched || _accepting || _cancellingForTimeout) return;
    final to = _order.timeoutAt;
    if (to == null) return;
    if (DateTime.now().isBefore(to)) return;
    if (!_order.isBiddable) {
      _countdownTimer?.cancel();
      return;
    }
    _triggerTimeout();
  }

  Future<void> _triggerTimeout() async {
    if (_cancellingForTimeout) return;
    _cancellingForTimeout = true;
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    var cancelOk = true;
    try {
      await ref
          .read(biddingRepositoryProvider)
          .cancelOrder(_order.uuid, 'Waktu habis - tidak ada mitra');
    } catch (_) {
      // 422 lazim → order sudah sepakat duluan (race antara countdown 60s
      // dan OrderSepakat Pusher event yang lagi in-flight). Tandai supaya
      // kita re-check status sebelum render expired screen.
      cancelOk = false;
    }
    if (!mounted) return;
    if (!cancelOk) {
      // Refetch — kalau ternyata sepakat di backend, render matched view
      // bukan expired. _poll() udah handle setState(_matched=true) di line
      // 1768-ish kalau order.isSepakat.
      await _poll();
      if (!mounted) return;
      // Setelah refetch, kalau _matched udah true biarkan, jangan flip
      // _timedOut. Kalau status balik = batal/expired/selesai, anggap timed
      // out beneran.
      if (_matched) {
        setState(() => _cancellingForTimeout = false);
        return;
      }
    }
    setState(() {
      _timedOut = true;
      _cancellingForTimeout = false;
    });
  }

  Future<void> _poll() async {
    if (!mounted) return;
    // In-flight dedup: Pusher burst + 15s timer bisa trigger banyak _poll
    // bersamaan; tanpa guard, response yang landing terakhir overwrite
    // state newer dgn older.
    if (_polling) return;
    _polling = true;
    try {
      final res = await ref
          .read(biddingRepositoryProvider)
          .getStatus(_order.uuid);
      if (!mounted) return;
      setState(() {
        _order = res.order;
        _apiOffers = res.offers;
      });
      // Polling LANJUT selama order masih biddable (mencari/nego).
      // Stop saat status sudah pindah ke sepakat/berjalan/selesai/batal/expired.
      // Bidding orders TIDAK pakai status 'pending' — itu legacy FCFS.
      if (!res.order.isBiddable) {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        // Backend bisa pindahin status ke sepakat tanpa accept dari sisi kita
        // (mis. flow lain). Tetap render matched screen kalau zasha sudah ada.
        if (res.order.isSepakat && res.order.zasha != null) {
          setState(() => _matched = true);
        }
      }
    } catch (_) {
      // Telan error transient supaya polling lanjut di iterasi berikutnya.
    } finally {
      _polling = false;
    }
  }

  /// Tombol naik harga → PATCH ke server. JANGAN update _currentBid sebelum
  /// response sukses — biar harga di layar selalu = harga di DB (no drift).
  /// Server raise-only: 422 kalau target <= current.
  Future<void> _onPlus() async {
    if (_raisingHarga ||
        _accepting ||
        _timedOut ||
        _cancellingForTimeout) {
      return;
    }
    final target = _currentBid + widget.step;
    setState(() => _raisingHarga = true);
    try {
      final updated = await ref
          .read(biddingRepositoryProvider)
          .raiseHarga(_order.uuid, target);
      if (!mounted) return;
      setState(() {
        _order = updated;
        _currentBid = updated.hargaAjuan;
        _raisingHarga = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          'Harga dinaikkan jadi ${_formatRp(updated.hargaAjuan)}',
        ),
        duration: const Duration(seconds: 2),
      ));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _raisingHarga = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.message),
        backgroundColor: AppColors.danger,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _raisingHarga = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(userFriendlyError(e)),
        backgroundColor: AppColors.danger,
      ));
    }
  }

  Future<void> _onAccept(OrderOffer o) async {
    if (_accepting || _timedOut || _cancellingForTimeout) return;
    setState(() => _accepting = true);
    try {
      final updated = await ref
          .read(biddingRepositoryProvider)
          .acceptOffer(_order.uuid, o.id);
      if (!mounted) return;
      _pollTimer?.cancel();
      _countdownTimer?.cancel();
      setState(() {
        _order = updated;
        _matched = true;
        _matchedApiOffer = o;
        _accepting = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _accepting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.message),
        backgroundColor: AppColors.danger,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _accepting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(userFriendlyError(e)),
        backgroundColor: AppColors.danger,
      ));
    }
  }

  // API belum punya endpoint reject per-offer; cuma sembunyikan lokal.
  void _onReject(OrderOffer o) {
    setState(() => _rejectedOfferIds.add(o.id));
  }

  Future<void> _onCancel() async {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    try {
      await ref
          .read(biddingRepositoryProvider)
          .cancelOrder(_order.uuid, 'Dibatalkan oleh pelanggan');
    } catch (_) {
      // best-effort; tetap pop walau gagal
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  _Offer _toUiOffer(OrderOffer api) {
    final idx = api.zasha.id.abs() % _palette.length;
    return _Offer(
      id: api.id.toString(),
      nama: api.zasha.nama,
      rating: api.zasha.ratingAvg,
      trips: api.zasha.totalOrder,
      // Slot legacy — tidak di-render lagi di _OfferCard. Tetap diisi
      // sentinel supaya _MatchedScreen + _buildMitraRow tidak break.
      kendaraan: 'Mitra Zasha',
      plat: '—',
      warna: _palette[idx],
      eta: 0,
      jarak: 0,
      deltaHarga: api.hargaTawar - widget.initialOrder.hargaAjuan,
      // Real data dari backend (nullable):
      avatarUrl: api.zasha.avatarUrl,
      jarakKm: api.zasha.jarakKm,
      kotaSnippet: api.zasha.kotaSnippet,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_timedOut) {
      return _ExpiredScreen(
        onCariLagi: () => Navigator.of(context).pop(),
        onTutup: () =>
            Navigator.of(context).popUntil((route) => route.isFirst),
      );
    }
    if (_matched) {
      final apiOffer = _matchedApiOffer;
      final uiMitra = apiOffer != null
          ? _toUiOffer(apiOffer)
          : _Offer(
              id: '${_order.zasha?.id ?? 0}',
              nama: _order.zasha?.nama ?? 'Mitra',
              rating: _order.zasha?.ratingAvg ?? 0,
              trips: _order.zasha?.totalOrder ?? 0,
              kendaraan: 'Mitra Zasha',
              plat: '—',
              warna: _palette[(_order.zasha?.id ?? 0).abs() % _palette.length],
              eta: 0,
              jarak: 0,
              deltaHarga: 0,
              // Forward kalau backend extend order.zasha payload — fallback null kalau belum.
              avatarUrl: _order.zasha?.avatarUrl,
              jarakKm: _order.zasha?.jarakKm,
              kotaSnippet: _order.zasha?.kotaSnippet,
            );
      return _MatchedScreen(
        order: _order,
        mitra: uiMitra,
        hargaDeal: _order.hargaSepakat ??
            apiOffer?.hargaTawar ??
            _order.hargaAjuan,
        onClose: () =>
            Navigator.of(context).popUntil((route) => route.isFirst),
      );
    }

    final visibleOffers = _apiOffers
        .where((o) => !_rejectedOfferIds.contains(o.id))
        .toList(growable: false)
      ..sort((a, b) => a.hargaTawar.compareTo(b.hargaTawar));

    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          _buildHeader(visibleOffers.length),
          Expanded(
            child: visibleOffers.isEmpty
                ? _buildSearchingWithMap()
                : SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: _buildOffers(visibleOffers),
                  ),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }

  Widget _buildHeader(int offerCount) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 52, 16, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back,
                  color: Colors.white, size: 20),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  offerCount == 0
                      ? 'Mencari mitra…'
                      : '$offerCount mitra menawarkan',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                      widget.kategori.icon,
                      color: Colors.white70,
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.kategori.nama,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Searching state dgn map OSM sebagai background. Stack:
  //   - bottom: FlutterMap (read-only) + attribution OSM
  //   - middle: pin static lokasi pelanggan
  //   - top: chip countdown + radar pulse (semi-transparan) + status text
  Widget _buildSearchingWithMap() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Map background — full radar area.
        FlutterMap(
          mapController: _radarMapController,
          options: MapOptions(
            initialCenter: LatLng(_order.lokasiLat, _order.lokasiLng),
            initialZoom: _radarStartZoom,
            minZoom: _radarMinZoom,
            maxZoom: 19,
            interactionOptions:
                const InteractionOptions(flags: InteractiveFlag.none),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'online.zasha.zasha_mobile',
              maxNativeZoom: 19,
              tileProvider: NetworkTileProvider(),
            ),
          ],
        ),

        // Pin static = lokasi pelanggan (selalu di tengah map).
        IgnorePointer(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 48),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.location_pin,
                    size: 36,
                    color: AppColors.danger,
                    shadows: [
                      Shadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Soft white tint biar text & radar pulse di atas map lebih
        // kebaca tanpa ngubah map color. Subtle, gak terlalu putih.
        IgnorePointer(
          child: Container(color: Colors.white.withValues(alpha: 0.15)),
        ),

        // Radar pulse + status text overlay.
        IgnorePointer(child: _buildSearchingOverlay()),

        // Attribution OSM (TOS wajib).
        Positioned(
          left: 8,
          bottom: 8,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              '© OpenStreetMap contributors',
              style: TextStyle(
                fontSize: 10,
                color: AppColors.slate800,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // Konten radar (pulse + status text). Layout-nya SAMA persis dgn versi
  // lama _buildSearching() — cuma pulse di-bungkus Opacity supaya map di
  // belakang kelihatan, dan text dikasih kontainer putih semi-transparan
  // biar readable di atas map.
  Widget _buildSearchingOverlay() {
    final hasTimeout = _order.timeoutAt != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (hasTimeout) _buildCountdownChip(),
          if (hasTimeout) const SizedBox(height: 18),
          // Opacity wrapper — radar pulse jadi semi-transparan biar map
          // kelihatan. Inner widget _RadarPulse SAMA SEKALI gak diubah.
          const Opacity(opacity: 0.7, child: _RadarPulse()),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'Menyebar ke mitra terdekat…',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1A2240),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Mitra sedang melihat tawaranmu sebesar ${_formatRp(_currentBid)}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF4B5680),
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountdownChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.navy.withValues(alpha: 0.15),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.timer_outlined,
            size: 14,
            color: AppColors.navy,
          ),
          const SizedBox(width: 6),
          Text(
            'Sisa waktu $_remainingLabel',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOffers(List<OrderOffer> sorted) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: sorted
            .map((o) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _OfferCard(
                    offer: _toUiOffer(o),
                    customerBid: widget.initialOrder.hargaAjuan,
                    onAccept: _accepting ? () {} : () => _onAccept(o),
                    onReject: () => _onReject(o),
                  ),
                ))
            .toList(growable: false),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      color: AppColors.bgWash,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.navy, AppColors.navyDark],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.25),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'TAWARANMU SEKARANG',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: Colors.white70,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatRp(_currentBid),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _raisingHarga ? null : _onPlus,
                      icon: Icon(
                        _raisingHarga
                            ? Icons.hourglass_top
                            : Icons.arrow_upward,
                        size: 18,
                      ),
                      label: Text(
                        _raisingHarga
                            ? 'Mengirim…'
                            : 'Naikkan ${_formatRp(widget.step)}',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.navyDark,
                        disabledBackgroundColor:
                            AppColors.gold.withValues(alpha: 0.5),
                        disabledForegroundColor:
                            AppColors.navyDark.withValues(alpha: 0.5),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _onCancel,
              child: const Text(
                'Batalkan pencarian',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF4B5680),
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

}

// ── Offer model ─────────────────────────────────────────────────────────
class _Offer {
  final String id;
  final String nama;
  final double rating;
  final int trips;
  // Legacy slots — tidak di-render lagi di _OfferCard (sisa template inDrive
  // ride-hailing yg gak relevan untuk multi-kategori jasa). Masih di-pakai
  // _MatchedScreen / _buildMitraRow — biarkan default value supaya call site
  // existing tidak break.
  final String kendaraan;
  final String plat;
  final Color warna;     // tetap dipakai sebagai fallback gradient avatar
  final int eta;
  final double jarak;
  final int deltaHarga;
  // Real data dari backend offer (nullable — gak semua mitra punya):
  final String? avatarUrl;
  final double? jarakKm;
  final String? kotaSnippet;

  const _Offer({
    required this.id,
    required this.nama,
    required this.rating,
    required this.trips,
    required this.kendaraan,
    required this.plat,
    required this.warna,
    required this.eta,
    required this.jarak,
    required this.deltaHarga,
    this.avatarUrl,
    this.jarakKm,
    this.kotaSnippet,
  });

  int hargaWithBid(int bid) => bid + deltaHarga;
}

// ── Offer card ──────────────────────────────────────────────────────────
class _OfferCard extends StatelessWidget {
  final _Offer offer;
  final int customerBid;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _OfferCard({
    required this.offer,
    required this.customerBid,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final harga = offer.hargaWithBid(customerBid);
    final sama = offer.deltaHarga == 0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.slate200),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _OfferAvatar(offer: offer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            offer.nama,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1A2240),
                            ),
                          ),
                        ),
                        Text(
                          '${offer.trips} trip',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF8892B0),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.star,
                            size: 12, color: Color(0xFFD9A400)),
                        const SizedBox(width: 2),
                        Text(
                          offer.rating.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFD9A400),
                          ),
                        ),
                      ],
                    ),
                    if (offer.jarakKm != null || offer.kotaSnippet != null) ...[
                      const SizedBox(height: 4),
                      _OfferLocationRow(
                        jarakKm: offer.jarakKm,
                        kotaSnippet: offer.kotaSnippet,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: sama
                  ? const Color(0xFFEAFBF1)
                  : const Color(0xFFFFF8E2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        sama
                            ? 'SAMA DENGAN TAWARANMU'
                            : '+ ${_formatRp(offer.deltaHarga)} DARI TAWARANMU',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: sama
                              ? AppColors.success
                              : const Color(0xFFA07700),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _formatRp(harga),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1A2240),
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF4B5680),
                    side: const BorderSide(color: AppColors.slate200),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Tolak'),
                ),
                const SizedBox(width: 6),
                ElevatedButton(
                  onPressed: onAccept,
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        sama ? AppColors.gold : AppColors.navy,
                    foregroundColor:
                        sama ? AppColors.navyDark : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('Terima'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Offer avatar (foto mitra, fallback inisial gradient) ────────────────
class _OfferAvatar extends StatelessWidget {
  final _Offer offer;
  const _OfferAvatar({required this.offer});

  @override
  Widget build(BuildContext context) {
    final url = offer.avatarUrl;
    final fallback = _Initial(nama: offer.nama, warna: offer.warna);
    if (url == null) return fallback;
    return ClipOval(
      child: SizedBox(
        width: 44,
        height: 44,
        child: CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.cover,
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  final String nama;
  final Color warna;
  const _Initial({required this.nama, required this.warna});

  @override
  Widget build(BuildContext context) {
    final ch = nama.isEmpty ? '?' : nama[0].toUpperCase();
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [warna, warna.withValues(alpha: 0.85)],
        ),
      ),
      child: Center(
        child: Text(
          ch,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
      ),
    );
  }
}

// ── Offer location row (jarak + kota, conditional) ──────────────────────
class _OfferLocationRow extends StatelessWidget {
  final double? jarakKm;
  final String? kotaSnippet;
  const _OfferLocationRow({required this.jarakKm, required this.kotaSnippet});

  @override
  Widget build(BuildContext context) {
    const dim = TextStyle(fontSize: 11, color: Color(0xFF8892B0));
    const iconColor = Color(0xFF8892B0);
    final hasJarak = jarakKm != null;
    final hasKota = kotaSnippet != null && kotaSnippet!.isNotEmpty;
    return Row(
      children: [
        if (hasJarak) ...[
          const Icon(Icons.place_outlined, size: 12, color: iconColor),
          const SizedBox(width: 3),
          Text(
            '${jarakKm!.toStringAsFixed(1).replaceAll('.', ',')} km',
            style: dim,
          ),
        ],
        if (hasJarak && hasKota) const SizedBox(width: 10),
        if (hasKota) ...[
          const Icon(Icons.location_city_outlined, size: 12, color: iconColor),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              'Dari $kotaSnippet',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: dim,
            ),
          ),
        ],
      ],
    );
  }
}

// ── Matched screen ──────────────────────────────────────────────────────
// PIN = FINAL. Tidak ada tombol "Selesai" manual — mitra yang konfirmasi PIN
// di sisi-nya, backend flip status order ke 'selesai', kita poll & auto-pindah
// ke layar rating mitra.
class _MatchedScreen extends ConsumerStatefulWidget {
  final BiddingOrder order;
  final _Offer mitra;
  final int hargaDeal;
  final VoidCallback onClose;

  const _MatchedScreen({
    required this.order,
    required this.mitra,
    required this.hargaDeal,
    required this.onClose,
  });

  @override
  ConsumerState<_MatchedScreen> createState() => _MatchedScreenState();
}

class _MatchedScreenState extends ConsumerState<_MatchedScreen> {
  late BiddingOrder _order = widget.order;
  Timer? _pollTimer;

  // Pusher realtime — sama channel dgn _BiddingScreen (ref-counted di service).
  // Listener handle OrderStatusChanged + OrderBerjalan (status flip) +
  // MitraLocationUpdated (GPS marker tanpa fetch /status).
  StreamSubscription<OrderRealtimeEvent>? _rtSub;

  // In-flight dedup (sama alasannya dgn _BiddingScreen — Pusher burst event
  // + 15s timer bisa trigger overlapping _poll → stale overwrite).
  bool _polling = false;

  // Rating state
  int _bintang = 0;
  final TextEditingController _komentarCtrl = TextEditingController();
  bool _submittingRating = false;
  bool _thanks = false;
  String? _rateError;

  // ── Tracking map (live posisi mitra) ────────────────────────────────
  // Map cuma muncul di _buildMatchedView (status sepakat/berjalan). Pas
  // status berubah ke selesai/batal/expired, build() pindah ke view lain
  // dan map widget di-dispose otomatis oleh framework.
  // Auto-fit bounds dilakukan SATU KALI pas mitra_location pertama datang,
  // supaya view gak loncat-loncat tiap mitra gerak. User-controlled zoom
  // di-disable (InteractiveFlag.none) buat keep it simple.
  final MapController _trackingMapController = MapController();
  bool _trackingFitDone = false;

  // ── Garis rute OSRM ─────────────────────────────────────────────────
  // Polyline biru ngikutin jalan dari mitra → pelanggan. Recalc di-throttle
  // (>=100m pergerakan ATAU >=20s) supaya gak spam OSRM public demo.
  // Kalau OSRM gagal/timeout, _routePoints null → fallback garis lurus
  // tipis (lihat _buildTrackingMap).
  List<LatLng>? _routePoints;
  LatLng? _lastRouteFrom;
  DateTime? _lastRouteAt;
  bool _routeFetching = false;
  bool _routeFitDone = false;
  static const double _routeRecalcMinMeters = 100;
  static const Duration _routeRecalcMinInterval = Duration(seconds: 20);
  static const Distance _distance = Distance();

  @override
  void initState() {
    super.initState();
    // Polling fallback adaptif:
    //   - Pusher configured → 15s (reconciliation)
    //   - Pusher NOT configured → 5s (perilaku lama; tracking marker GPS
    //     gak punya event push sama sekali jadi polling jadi satu-satunya
    //     sumber → harus rapat)
    if (!_order.isFinal) {
      _pollTimer = Timer.periodic(
        AppConfig.pollingFallbackInterval,
        (_) => _poll(),
      );
    }
    _initRealtime();
    // Kalau order pertama datang udah ada mitra_location (mis. user balik
    // ke screen setelah background), fit setelah frame pertama + trigger
    // route fetch.
    if (_order.mitraLocation != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitTrackingBounds());
      _maybeUpdateRoute();
    }
  }

  @override
  void didUpdateWidget(covariant _MatchedScreen old) {
    super.didUpdateWidget(old);
    // _BiddingScreen state masih hidup setelah matched → rebuild bisa pass
    // order baru ke _MatchedScreen. Tanpa ini, kita stuck di snapshot
    // widget.order yang lama. Lihat finding race-correctness #5.
    if (widget.order.uuid != old.order.uuid ||
        widget.order.status != old.order.status ||
        widget.order.hargaSepakat != old.order.hargaSepakat) {
      _order = widget.order;
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _komentarCtrl.dispose();
    _trackingMapController.dispose();
    _rtSub?.cancel();
    PusherService.instance.unsubscribeOrder(_order.uuid);
    super.dispose();
  }

  Future<void> _initRealtime() async {
    final stream = await PusherService.instance.subscribeOrder(_order.uuid);
    if (!mounted) {
      // Race: dispose ran during await. Compensate ref-count.
      await PusherService.instance.unsubscribeOrder(_order.uuid);
      return;
    }
    _rtSub = stream.listen(_onRealtimeEvent);
    // Reconciliation poll setelah subscribe ready, sama alasannya dgn
    // _BiddingScreen — event yang fire selama subscribe await bisa lost.
    if (!_order.isFinal) _poll();
  }

  void _onRealtimeEvent(OrderRealtimeEvent event) {
    if (!mounted) return;
    switch (event) {
      case MitraLocationUpdatedEvent(
          lat: final lat,
          lng: final lng,
          updatedAt: final ts
        ):
        // Update marker tanpa hit /status — hemat request paling banyak (event
        // ini fire tiap mitra GPS ping, bisa per beberapa detik).
        final hadMitraLoc = _order.mitraLocation != null;
        setState(() {
          _order = _order.copyWith(
            mitraLocation: MitraLocation(lat: lat, lng: lng, updatedAt: ts),
          );
        });
        if (!hadMitraLoc && !_trackingFitDone) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _fitTrackingBounds());
        }
        _maybeUpdateRoute();
      case OrderStatusChangedEvent() ||
            OrderBerjalanEvent() ||
            OrderSepakatEvent():
        // Status flip — refetch /status biar zasha, harga_sepakat, pin, dll
        // sinkron sebelum render view berikutnya.
        _poll();
      case TawaranMasukEvent():
        // Tidak relevan di matched screen (sudah pasca-sepakat) — ignore.
        break;
    }
  }

  Future<void> _poll() async {
    if (!mounted) return;
    if (_polling) return;
    _polling = true;
    try {
      final res =
          await ref.read(biddingRepositoryProvider).getStatus(_order.uuid);
      if (!mounted) return;
      final hadMitraLoc = _order.mitraLocation != null;
      setState(() => _order = res.order);
      // First time mitra_location datang → fit bounds setelah frame siap.
      if (!hadMitraLoc &&
          res.order.mitraLocation != null &&
          !_trackingFitDone) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitTrackingBounds());
      }
      // Trigger throttled route recalc kalau mitra_location ada.
      if (res.order.mitraLocation != null) {
        _maybeUpdateRoute();
      }
      if (res.order.isFinal) {
        _pollTimer?.cancel();
      }
    } catch (_) {
      // Telan error transient — polling lanjut iterasi berikutnya.
    } finally {
      _polling = false;
    }
  }

  /// Recalc rute kalau:
  /// - belum pernah dihitung, ATAU
  /// - mitra pindah >= 100m dari posisi route terakhir, ATAU
  /// - sudah >= 20 detik sejak recalc terakhir.
  /// HEMAT OSRM call (public demo punya rate-limit implisit).
  Future<void> _maybeUpdateRoute() async {
    if (_routeFetching) return;
    final loc = _order.mitraLocation;
    if (loc == null) return;
    final mitraNow = LatLng(loc.lat, loc.lng);
    final pelangganPoint = LatLng(_order.lokasiLat, _order.lokasiLng);

    final lastFrom = _lastRouteFrom;
    final lastAt = _lastRouteAt;
    if (lastFrom != null && lastAt != null) {
      final moved = _distance.as(LengthUnit.Meter, lastFrom, mitraNow);
      final elapsed = DateTime.now().difference(lastAt);
      if (moved < _routeRecalcMinMeters &&
          elapsed < _routeRecalcMinInterval) {
        return;
      }
    }

    _routeFetching = true;
    final points = await ref
        .read(routeRepositoryProvider)
        .getRoute(mitraNow, pelangganPoint);
    if (!mounted) {
      _routeFetching = false;
      return;
    }
    setState(() {
      _routePoints = points;
      _lastRouteFrom = mitraNow;
      _lastRouteAt = DateTime.now();
      _routeFetching = false;
    });
    // First time route datang → refit bounds biar seluruh polyline keliatan.
    if (points != null && !_routeFitDone) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitRouteBounds());
    }
  }

  void _fitRouteBounds() {
    if (!mounted) return;
    final points = _routePoints;
    if (points == null || points.isEmpty) return;
    final bounds = LatLngBounds.fromPoints(points);
    _trackingMapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(48),
      ),
    );
    _routeFitDone = true;
  }

  void _fitTrackingBounds() {
    if (!mounted) return;
    final loc = _order.mitraLocation;
    if (loc == null) return;
    final p1 = LatLng(_order.lokasiLat, _order.lokasiLng);
    final p2 = LatLng(loc.lat, loc.lng);
    final bounds = LatLngBounds(p1, p2);
    _trackingMapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(48),
      ),
    );
    _trackingFitDone = true;
  }

  Future<void> _submitRating() async {
    if (_submittingRating) return;
    if (_bintang < 1) {
      setState(() => _rateError = 'Pilih bintang dulu.');
      return;
    }
    setState(() {
      _submittingRating = true;
      _rateError = null;
    });
    final komentar = _komentarCtrl.text.trim();
    try {
      await ref.read(biddingRepositoryProvider).rateOrder(
            _order.uuid,
            bintang: _bintang,
            komentar: komentar.isEmpty ? null : komentar,
          );
      if (!mounted) return;
      setState(() {
        _submittingRating = false;
        _thanks = true;
      });
    } on ApiException catch (e) {
      // 422 = sudah pernah rating / validasi gagal. Tampilkan pesan inline,
      // jangan crash.
      if (!mounted) return;
      setState(() {
        _submittingRating = false;
        _rateError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submittingRating = false;
        _rateError = userFriendlyError(e);
      });
    }
  }

  Future<void> _telepon() async {
    final hp = _order.zasha?.hp;
    if (hp == null || hp.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Nomor mitra belum tersedia.'),
      ));
      return;
    }
    final uri = Uri.parse('tel:$hp');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Tidak bisa membuka aplikasi telepon.'),
      ));
    }
  }

  /// Normalisasi nomor HP Indonesia → format wa.me (628xx, no '+' / no '0').
  /// '08123' → '628123'; '+62812' → '62812'; '62812' → '62812'.
  /// Sisa karakter non-digit (spasi, dash, dot) dibersihkan dulu.
  static String? _normalizeHpForWa(String? hp) {
    if (hp == null) return null;
    final digits = hp.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    if (digits.startsWith('62')) return digits;
    if (digits.startsWith('0')) return '62${digits.substring(1)}';
    // Fallback: nomor tanpa prefix 0/62 (jarang di prod) — anggap sudah local.
    return '62$digits';
  }

  Future<void> _whatsapp() async {
    final normalized = _normalizeHpForWa(_order.zasha?.hp);
    if (normalized == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Nomor mitra belum tersedia.'),
      ));
      return;
    }
    final uri = Uri.parse('https://wa.me/$normalized');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Tidak bisa membuka WhatsApp.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_thanks) return _buildThanksView();
    if (_order.status == BiddingOrder.statusSelesai) return _buildRatingView();
    if (_order.isFinal) return _buildClosedView();
    return _buildMatchedView();
  }

  // ── View: order masih sepakat/berjalan — tunggu mitra konfirmasi PIN ──
  Widget _buildMatchedView() {
    final mitra = widget.mitra;
    final order = _order;
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.navy, AppColors.navyDark],
                      ),
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(28),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(24, 64, 24, 32),
                    child: Center(
                      child: Column(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: AppColors.gold,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.gold.withValues(alpha: 0.4),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.check,
                              size: 36,
                              color: AppColors.navyDark,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Mitra ditemukan!',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Mitra sedang menuju ke kamu',
                            style:
                                TextStyle(fontSize: 12, color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: AppColors.slate200),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          _buildMitraRow(mitra),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.bgWash,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'HARGA DEAL',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF8892B0),
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                      Text(
                                        _formatRp(widget.hargaDeal),
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    const Text(
                                      'SAMPAI',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF8892B0),
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                    Text(
                                      '± ${mitra.eta} menit',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF1A2240),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed:
                                      _normalizeHpForWa(order.zasha?.hp) == null
                                          ? null
                                          : _whatsapp,
                                  icon: const Icon(Icons.chat, size: 16),
                                  label: const Text('WhatsApp'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.navy,
                                    backgroundColor: AppColors.bgWash,
                                    side: const BorderSide(
                                        color: AppColors.slate200),
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: _telepon,
                                  icon: const Icon(Icons.call, size: 16),
                                  label: const Text('Telepon'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.navy,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: _buildTrackingMap(),
                  ),
                  if (order.pin != null && order.pin!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E2),
                          border: Border.all(color: AppColors.gold),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.vpn_key,
                                color: AppColors.navyDark, size: 22),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'PIN KONFIRMASI',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                      color: Color(0xFFA07700),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Sebut ke mitra saat ketemu',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF4B5680),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              order.pin!,
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: AppColors.navyDark,
                                letterSpacing: 4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Tracking map (live posisi mitra) ────────────────────────────────────
  // Tinggi ~40% layar. Dua marker: pelanggan (navy pin di lokasi order),
  // mitra (gold motor icon, posisi update tiap polling 3s). Auto-fit
  // bounds satu kali pas mitra_location pertama datang.
  Widget _buildTrackingMap() {
    final mediaH = MediaQuery.of(context).size.height;
    final mapHeight = (mediaH * 0.40).clamp(240.0, 420.0);
    final mitraLoc = _order.mitraLocation;
    final pelangganPoint = LatLng(_order.lokasiLat, _order.lokasiLng);

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: mapHeight,
        width: double.infinity,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _trackingMapController,
              options: MapOptions(
                initialCenter: pelangganPoint,
                initialZoom: 15,
                minZoom: 5,
                maxZoom: 19,
                interactionOptions:
                    const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'online.zasha.zasha_mobile',
                  maxNativeZoom: 19,
                  tileProvider: NetworkTileProvider(),
                ),
                // Garis rute OSRM. Kalau ada → polyline biru ngikutin jalan.
                // Kalau OSRM gagal/null tapi mitra ada → fallback garis lurus
                // tipis (low opacity) biar ada hint arah.
                if (_routePoints != null && _routePoints!.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _routePoints!,
                        strokeWidth: 5,
                        color: const Color(0xFF2A6FDB),
                        borderStrokeWidth: 1,
                        borderColor: Colors.white,
                      ),
                    ],
                  )
                else if (mitraLoc != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [
                          LatLng(mitraLoc.lat, mitraLoc.lng),
                          pelangganPoint,
                        ],
                        strokeWidth: 2,
                        color: const Color(0xFF2A6FDB).withValues(alpha: 0.45),
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    // Marker pelanggan (lokasi order).
                    Marker(
                      point: pelangganPoint,
                      width: 44,
                      height: 44,
                      alignment: Alignment.topCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.location_pin,
                            size: 36,
                            color: AppColors.navy,
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Marker mitra (cuma kalau mitra_location ada).
                    if (mitraLoc != null)
                      Marker(
                        point: LatLng(mitraLoc.lat, mitraLoc.lng),
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.gold,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(6),
                          child: const Icon(
                            Icons.two_wheeler,
                            size: 20,
                            color: AppColors.navyDark,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),

            // Banner "Menunggu mitra berangkat…" kalau posisi mitra null.
            if (mitraLoc == null)
              Positioned(
                top: 10,
                left: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.navy,
                        ),
                      ),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Menunggu mitra berangkat…',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Attribution OSM (TOS wajib).
            Positioned(
              left: 8,
              bottom: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '© OpenStreetMap contributors',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.slate800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── View: status='selesai' (mitra sudah konfirmasi PIN) — rating mitra ──
  Widget _buildRatingView() {
    final mitra = widget.mitra;
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.navy, AppColors.navyDark],
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(24, 64, 24, 32),
              child: Center(
                child: Column(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.gold.withValues(alpha: 0.4),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.star_rounded,
                        size: 40,
                        color: AppColors.navyDark,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Beri nilai untuk mitra',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Order sudah selesai. Bagaimana pengalamanmu?',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppColors.slate200),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildMitraRow(mitra),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(5, (i) {
                        final idx = i + 1;
                        final filled = idx <= _bintang;
                        return GestureDetector(
                          onTap: _submittingRating
                              ? null
                              : () => setState(() {
                                    _bintang = idx;
                                    _rateError = null;
                                  }),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(
                              filled
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 44,
                              color: filled
                                  ? AppColors.gold
                                  : AppColors.slate200,
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _komentarCtrl,
                      maxLines: 4,
                      maxLength: 500,
                      enabled: !_submittingRating,
                      decoration: InputDecoration(
                        hintText: 'Tulis komentar (opsional)…',
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF8892B0),
                        ),
                        filled: true,
                        fillColor: AppColors.bgWash,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: AppColors.slate200),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: AppColors.slate200),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: AppColors.navy),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                    ),
                    if (_rateError != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _rateError!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _submittingRating ? null : _submitRating,
                        icon: _submittingRating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.navyDark,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 18),
                        label: Text(_submittingRating ? 'Mengirim…' : 'Kirim'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: AppColors.navyDark,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                          elevation: 4,
                          shadowColor: AppColors.gold.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── View: rating sukses ──────────────────────────────────────────────
  Widget _buildThanksView() {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 48,
                  color: AppColors.navyDark,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Terima kasih!',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A2240),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Rating kamu sudah terkirim ke mitra.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF4B5680),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 26),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: widget.onClose,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('Kembali ke Beranda'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── View: status batal / expired — kasih tau, tombol Tutup ──────────
  Widget _buildClosedView() {
    final reason = _order.batalReason;
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cancel_outlined,
                  size: 44,
                  color: AppColors.danger,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Order dibatalkan',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A2240),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                reason?.isNotEmpty == true
                    ? reason!
                    : 'Order tidak dilanjutkan.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF4B5680),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 26),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: widget.onClose,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Avatar circle + nama + rating + kendaraan — dipakai matched & rating view.
  Widget _buildMitraRow(_Offer mitra) {
    return Row(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                mitra.warna,
                mitra.warna.withValues(alpha: 0.85),
              ],
            ),
          ),
          child: Center(
            child: Text(
              mitra.nama.isEmpty ? '?' : mitra.nama[0].toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 22,
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                mitra.nama,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A2240),
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.star,
                      size: 12, color: Color(0xFFD9A400)),
                  const SizedBox(width: 2),
                  Text(
                    '${mitra.rating.toStringAsFixed(1)} · ${mitra.trips} trip',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF4B5680),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${mitra.kendaraan} · ${mitra.plat}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF4B5680),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Radar pulse animation ───────────────────────────────────────────────
class _RadarPulse extends StatefulWidget {
  const _RadarPulse();
  @override
  State<_RadarPulse> createState() => _RadarPulseState();
}

class _RadarPulseState extends State<_RadarPulse>
    with TickerProviderStateMixin {
  late final List<AnimationController> _ctrls;

  @override
  void initState() {
    super.initState();
    _ctrls = List.generate(
      3,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(seconds: 2),
      ),
    );
    for (var i = 0; i < 3; i++) {
      Future.delayed(Duration(milliseconds: i * 600), () {
        if (mounted) _ctrls[i].repeat();
      });
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      height: 120,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ..._ctrls.map(
            (c) => AnimatedBuilder(
              animation: c,
              builder: (ctx, child) => Opacity(
                opacity: (1 - c.value) * 0.45,
                child: Transform.scale(
                  scale: 0.5 + c.value * 1.4,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border:
                          Border.all(color: AppColors.navy, width: 2),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.navy, AppColors.navyDark],
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.35),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(Icons.radar,
                color: AppColors.gold, size: 24),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════
// EXPIRED SCREEN (timeout 60 detik habis, no mitra cocok)
// ════════════════════════════════════════════════════════════════════════
class _ExpiredScreen extends StatelessWidget {
  final VoidCallback onCariLagi;
  final VoidCallback onTutup;
  const _ExpiredScreen({required this.onCariLagi, required this.onTutup});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.timer_off_outlined,
                  size: 44,
                  color: AppColors.danger,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Waktu habis',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A2240),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Belum ada mitra yang sambar tawaranmu. Coba naikkan harga sedikit — mitra di sekitar mungkin lagi mempertimbangkan.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF4B5680),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 26),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onCariLagi,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Coba Lagi dengan Harga Baru'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.navyDark,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                    elevation: 4,
                    shadowColor: AppColors.gold.withValues(alpha: 0.4),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: onTutup,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.navy,
                    side: const BorderSide(color: AppColors.slate200),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════
// LOADING / ERROR SCAFFOLDS (saat list kategori belum siap dari API)
// ════════════════════════════════════════════════════════════════════════
class _FormLoadingScaffold extends StatelessWidget {
  const _FormLoadingScaffold();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            CircularProgressIndicator(color: AppColors.navy),
            SizedBox(height: 16),
            Text(
              'Memuat kategori…',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.slate600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormErrorScaffold extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _FormErrorScaffold({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  color: AppColors.danger, size: 48),
              const SizedBox(height: 14),
              const Text(
                'Gagal memuat kategori',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.slate600,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Coba lagi'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 18, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
