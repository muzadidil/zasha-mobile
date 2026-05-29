import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/errors/api_exception.dart';
import '../../../../core/errors/user_friendly_error.dart';
import '../../../../theme/colors.dart';
import '../data/places_repository.dart';

/// Hasil pilih lokasi dari map picker. Dipush balik ke caller via
/// Navigator.pop(context, MapPickerResult(...)).
class MapPickerResult {
  final String alamat;
  final double lat;
  final double lng;

  const MapPickerResult({
    required this.alamat,
    required this.lat,
    required this.lng,
  });
}

/// Layar full-screen map picker:
/// - OSM tile (gak butuh Google Maps SDK key).
/// - Pin statis di tengah layar (center-as-pin) — peta yang digeser.
/// - Search bar atas dgn autocomplete debounced 400ms (panggil Places API
///   lewat backend proxy → no API key di Flutter).
/// - Reverse geocode otomatis tiap peta berhenti gerak 600ms — preview
///   alamat di bottom card.
class MapPickerScreen extends ConsumerStatefulWidget {
  /// Kalau ada (mis. mode edit), peta langsung center ke koord ini & skip
  /// auto-detect lokasi user.
  final LatLng? initial;

  const MapPickerScreen({super.key, this.initial});

  @override
  ConsumerState<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends ConsumerState<MapPickerScreen> {
  // Default fallback: Jember (Alun-Alun Jember). Dipakai kalau permission
  // lokasi denied / GPS fail.
  static const LatLng _jember = LatLng(-8.1689, 113.6995);
  static const double _initialZoom = 16;

  final MapController _mapController = MapController();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  late final String _sessionToken;
  LatLng _center = _jember;
  String? _addressPreview;
  bool _reversing = false;

  List<PlaceSuggestion> _suggestions = const [];
  bool _searching = false;
  Timer? _searchDebounce;
  Timer? _moveDebounce;

  @override
  void initState() {
    super.initState();
    _sessionToken = generatePlacesSessionToken();
    final initial = widget.initial;
    if (initial != null) {
      _center = initial;
      // Reverse geocode buat preview awal di mode edit.
      WidgetsBinding.instance.addPostFrameCallback((_) => _reverseCurrent());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _initLocation());
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _moveDebounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _initLocation() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm != LocationPermission.denied &&
          perm != LocationPermission.deniedForever) {
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 8),
        );
        if (!mounted) return;
        final loc = LatLng(pos.latitude, pos.longitude);
        setState(() => _center = loc);
        _mapController.move(loc, _initialZoom);
      }
    } catch (_) {
      // GPS gagal / timeout → biarkan fallback Jember.
    }
    if (!mounted) return;
    _reverseCurrent();
  }

  /// Trigger reverse geocode untuk `_center` saat ini. Set spinner +
  /// update preview alamat di bottom card.
  Future<void> _reverseCurrent() async {
    if (!mounted) return;
    setState(() => _reversing = true);
    final pos = _center;
    try {
      final addr =
          await ref.read(placesRepositoryProvider).reverse(pos.latitude, pos.longitude);
      if (!mounted) return;
      // Cek user belum geser map lagi setelah call mulai — kalau center
      // udah pindah, batalkan update.
      if (_center != pos) return;
      setState(() {
        _addressPreview = addr;
        _reversing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _addressPreview = null;
        _reversing = false;
      });
    }
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    _center = camera.center;
    _moveDebounce?.cancel();
    // Setelah peta berhenti gerak 600ms, baru reverse geocode. Cegah hit
    // backend tiap frame pas user lagi pan.
    _moveDebounce = Timer(const Duration(milliseconds: 600), _reverseCurrent);
  }

  void _onSearchChanged(String value) {
    final trimmed = value.trim();
    _searchDebounce?.cancel();
    if (trimmed.length < 3) {
      setState(() {
        _suggestions = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final list = await ref
            .read(placesRepositoryProvider)
            .autocomplete(trimmed, _sessionToken);
        if (!mounted) return;
        setState(() {
          _suggestions = list;
          _searching = false;
        });
      } on ApiException {
        if (!mounted) return;
        setState(() {
          _suggestions = const [];
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _suggestions = const [];
          _searching = false;
        });
      }
    });
  }

  Future<void> _onPickSuggestion(PlaceSuggestion s) async {
    _searchFocus.unfocus();
    setState(() {
      _suggestions = const [];
      _searching = true;
      _searchCtrl.text = s.mainText;
    });
    try {
      final details =
          await ref.read(placesRepositoryProvider).details(s.placeId, _sessionToken);
      if (!mounted) return;
      setState(() => _searching = false);
      if (details == null) {
        _showSnack('Detail lokasi tidak tersedia. Coba pilih saran lain.');
        return;
      }
      final loc = LatLng(details.lat, details.lng);
      setState(() {
        _center = loc;
        // Pakai formatted_address dari details — biasanya lebih lengkap dari
        // description autocomplete.
        _addressPreview = details.formattedAddress.isEmpty
            ? s.description
            : details.formattedAddress;
      });
      _mapController.move(loc, _initialZoom);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _searching = false);
      _showSnack(e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _searching = false);
      _showSnack(userFriendlyError(e));
    }
  }

  void _confirm() {
    final addr = _addressPreview;
    if (addr == null || addr.isEmpty) return;
    Navigator.of(context).pop(MapPickerResult(
      alamat: addr,
      lat: _center.latitude,
      lng: _center.longitude,
    ));
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        title: const Text(
          'Pilih Lokasi',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        elevation: 0,
      ),
      body: Stack(
        children: [
          // ── MAP ─────────────────────────────────────────────────────
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: _initialZoom,
              minZoom: 4,
              maxZoom: 19,
              onPositionChanged: _onPositionChanged,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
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
          ),

          // ── PIN STATIS DI TENGAH ─────────────────────────────────────
          // Map yang digeser, pin tetap di tengah. Padding bawah supaya
          // ujung pin (tip) yang mark posisi, bukan pusat icon.
          IgnorePointer(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 48),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.location_pin,
                      size: 48,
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

          // ── SEARCH BAR + SUGGESTIONS ─────────────────────────────────
          Positioned(
            top: 8,
            left: 12,
            right: 12,
            child: _SearchSection(
              controller: _searchCtrl,
              focusNode: _searchFocus,
              onChanged: _onSearchChanged,
              suggestions: _suggestions,
              loading: _searching,
              onPick: _onPickSuggestion,
            ),
          ),

          // ── ATTRIBUTION (OSM TOS wajib) ──────────────────────────────
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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

          // ── BOTTOM CARD: ALAMAT PREVIEW + CONFIRM ────────────────────
          Positioned(
            left: 12,
            right: 12,
            bottom: 28,
            child: _BottomConfirmCard(
              address: _addressPreview,
              loading: _reversing,
              onConfirm: _confirm,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Search section widget ────────────────────────────────────────────
class _SearchSection extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final List<PlaceSuggestion> suggestions;
  final bool loading;
  final ValueChanged<PlaceSuggestion> onPick;

  const _SearchSection({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.suggestions,
    required this.loading,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari nama jalan, tempat, atau alamat',
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: AppColors.slate400,
                ),
                prefixIcon: const Icon(
                  Icons.search,
                  color: AppColors.slate600,
                  size: 20,
                ),
                suffixIcon: loading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.navy,
                          ),
                        ),
                      )
                    : (controller.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear,
                                size: 18, color: AppColors.slate400),
                            onPressed: () {
                              controller.clear();
                              onChanged('');
                            },
                          )),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 14),
              ),
            ),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              constraints: const BoxConstraints(maxHeight: 260),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: suggestions.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: AppColors.slate200),
                itemBuilder: (_, i) {
                  final s = suggestions[i];
                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.location_on_outlined,
                        color: AppColors.navy, size: 20),
                    title: Text(
                      s.mainText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate800,
                      ),
                    ),
                    subtitle: s.secondaryText.isEmpty
                        ? null
                        : Text(
                            s.secondaryText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.slate600,
                            ),
                          ),
                    onTap: () => onPick(s),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Bottom confirm card ──────────────────────────────────────────────
class _BottomConfirmCard extends StatelessWidget {
  final String? address;
  final bool loading;
  final VoidCallback onConfirm;

  const _BottomConfirmCard({
    required this.address,
    required this.loading,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final canConfirm = address != null && address!.isNotEmpty && !loading;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.place_outlined,
                    color: AppColors.navy, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: loading
                    ? Row(
                        children: const [
                          SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.navy,
                            ),
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Memuat alamat…',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.slate600,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        address ?? 'Geser peta untuk memilih lokasi',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                          color: address == null
                              ? AppColors.slate400
                              : AppColors.slate800,
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: canConfirm ? onConfirm : null,
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Pilih Lokasi Ini'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.slate200,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
