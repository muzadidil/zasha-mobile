// Iterasi 2 — widget peta tunggal shared (radar/tracking/static), untuk
// nanti dipakai host OrderFlowScreen. BELUM dipakai UI manapun.
//
// Konfigurasi GoogleMap (marker style, warna, ukuran) disalin persis dari
// implementasi yang sudah jalan:
//   - mode radar   ← _buildSearchingWithMap() di form_order_screen.dart
//   - mode tracking ← _buildTrackingMap() di matched_screen.dart
// form_order_screen.dart dan matched_screen.dart TIDAK diubah — masih pakai
// peta masing-masing yang lama.

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;

import '../../../../shared/constants/zasha_marker_icon.dart';

enum OrderFlowMapMode { radar, tracking, static }

class OrderFlowMap extends StatefulWidget {
  final OrderFlowMapMode mode;
  final double centerLat;
  final double centerLng;
  final double radarZoom;
  final gmaps.LatLng? mitraLocation;
  final String? mitraNama;
  final List<gmaps.Polyline> polylines;
  final ValueChanged<gmaps.GoogleMapController>? onMapCreated;
  final bool gesturesEnabled;
  final double mapBottomPad;
  // true: pakai blue dot bawaan Google Maps (myLocationEnabled) + TIDAK ada
  // marker merah pelanggan. false: marker merah pelanggan (+ kuning mitra
  // kalau mode tracking) seperti sebelumnya.
  final bool showMyLocationDot;

  const OrderFlowMap({
    super.key,
    required this.mode,
    required this.centerLat,
    required this.centerLng,
    this.radarZoom = 17,
    this.mitraLocation,
    this.mitraNama,
    this.polylines = const [],
    this.onMapCreated,
    this.gesturesEnabled = false,
    this.mapBottomPad = 0,
    this.showMyLocationDot = false,
  });

  @override
  State<OrderFlowMap> createState() => _OrderFlowMapState();
}

class _OrderFlowMapState extends State<OrderFlowMap>
    with SingleTickerProviderStateMixin {
  // ── Animasi marker mitra ────────────────────────────────────────────────
  // Update GPS mitra datang tiap ~5 detik (POST update-location →
  // MitraLocationUpdated / polling status). Tanpa animasi, marker teleport
  // tiap update — secara visual terasa beku/loncat kasar padahal pipeline
  // jalan. Solusi: posisi yang DITAMPILKAN (_shownMitraLoc) di-tween dari
  // posisi tampil sekarang → target baru selama ~1,5 detik (easeInOut),
  // ala app ride-hailing.
  gmaps.LatLng? _shownMitraLoc;
  gmaps.LatLng? _animFrom;
  gmaps.LatLng? _animTarget;
  late final AnimationController _mitraAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..addListener(_onMitraAnimTick);

  gmaps.BitmapDescriptor? _pelangganIcon;
  gmaps.BitmapDescriptor? _routeOriginIcon;
  gmaps.BitmapDescriptor? _routeFinishIcon;

  @override
  void initState() {
    super.initState();
    zashaDestinationMarkerIcon().then((icon) {
      if (mounted) setState(() => _pelangganIcon = icon);
    });
    zashaRouteOriginMarkerIcon().then((icon) {
      if (mounted) setState(() => _routeOriginIcon = icon);
    });
    zashaRouteFinishMarkerIcon().then((icon) {
      if (mounted) setState(() => _routeFinishIcon = icon);
    });
  }

  void _onMitraAnimTick() {
    final from = _animFrom;
    final to = _animTarget;
    if (from == null || to == null) return;
    final t = Curves.easeInOut.transform(_mitraAnim.value);
    setState(() {
      _shownMitraLoc = gmaps.LatLng(
        from.latitude + (to.latitude - from.latitude) * t,
        from.longitude + (to.longitude - from.longitude) * t,
      );
    });
  }

  @override
  void didUpdateWidget(covariant OrderFlowMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.mitraLocation;
    if (target == null) {
      // Posisi mitra hilang (mis. reset flow) → bersihkan, tanpa animasi.
      _mitraAnim.stop();
      _shownMitraLoc = null;
      _animFrom = null;
      _animTarget = null;
      return;
    }
    if (_shownMitraLoc == null) {
      // Posisi pertama → langsung tempatkan (tidak ada titik asal animasi).
      _shownMitraLoc = target;
      return;
    }
    if (target == _animTarget || target == _shownMitraLoc) return;
    // Update baru di tengah/akhir animasi → restart tween dari posisi
    // tampil SAAT INI (bukan dari target lama) supaya tidak melompat.
    _animFrom = _shownMitraLoc;
    _animTarget = target;
    _mitraAnim.forward(from: 0);
  }

  @override
  void dispose() {
    _mitraAnim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final center = gmaps.LatLng(widget.centerLat, widget.centerLng);

    // Posisi pertama bisa datang lewat initial build (host rebuild dengan
    // mitraLocation sudah terisi) — inisialisasi di sini tanpa setState.
    _shownMitraLoc ??= widget.mitraLocation;

    final markers = <gmaps.Marker>{
      // Marker merah pelanggan — TIDAK dirender kalau showMyLocationDot
      // (blue dot bawaan Google Maps menggantikannya).
      // Style disalin dari _buildTrackingMap() (matched_screen.dart:833-840);
      // radar lama (_buildSearchingWithMap) pakai Icon custom, bukan Marker
      // GoogleMap — lihat catatan keputusan desain di bawah.
      if (!widget.showMyLocationDot)
        gmaps.Marker(
          markerId: const gmaps.MarkerId('pelanggan'),
          position: center,
          icon: _pelangganIcon ??
              gmaps.BitmapDescriptor.defaultMarkerWithHue(
                gmaps.BitmapDescriptor.hueRed,
              ),
          infoWindow: const gmaps.InfoWindow(title: 'Lokasi kamu'),
        ),
      // Marker mitra — cuma mode tracking, cuma kalau posisi ada.
      // Style disalin persis dari _buildTrackingMap() baris 843-852.
      // Posisi pakai _shownMitraLoc (hasil animasi), bukan langsung
      // widget.mitraLocation — lihat catatan animasi di atas.
      if (widget.mode == OrderFlowMapMode.tracking && _shownMitraLoc != null)
        gmaps.Marker(
          markerId: const gmaps.MarkerId('mitra'),
          position: _shownMitraLoc!,
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueYellow,
          ),
          anchor: const Offset(0.5, 0.5),
          flat: true,
          infoWindow: gmaps.InfoWindow(title: widget.mitraNama ?? 'Mitra'),
        ),
      // Marker awal/akhir rute jemput→tujuan (kategori tipe_lokasi: ojek/
      // jastip/kurir, lihat OrderFormContent) — cuma mode radar (step form,
      // sebelum order dibuat; sama gate dengan polylines di bawah). Titik
      // diambil dari points.first/last polyline itu sendiri (bukan props
      // baru) — polyline SELALU origin→dest untuk kasus ini (lihat
      // _maybeUpdateRoutePolyline di OrderFormContent), jadi tidak perlu
      // data terpisah. ID unik (bukan 'pelanggan') supaya tidak bentrok
      // dengan marker "Lokasi kamu" di atas — dua-duanya boleh tumpang
      // tindih visual kalau device pas di titik jemput (auto-GPS ojek).
      if (widget.mode == OrderFlowMapMode.radar &&
          widget.polylines.isNotEmpty &&
          widget.polylines.first.points.length >= 2) ...[
        gmaps.Marker(
          markerId: const gmaps.MarkerId('route-origin'),
          position: widget.polylines.first.points.first,
          icon: _routeOriginIcon ??
              gmaps.BitmapDescriptor.defaultMarkerWithHue(
                gmaps.BitmapDescriptor.hueAzure,
              ),
          anchor: const Offset(0.5, 0.5),
          zIndexInt: 2,
          infoWindow: const gmaps.InfoWindow(title: 'Titik jemput'),
        ),
        gmaps.Marker(
          markerId: const gmaps.MarkerId('route-destination'),
          position: widget.polylines.first.points.last,
          icon: _routeFinishIcon ??
              gmaps.BitmapDescriptor.defaultMarkerWithHue(
                gmaps.BitmapDescriptor.hueOrange,
              ),
          anchor: const Offset(0.25, 1),
          zIndexInt: 2,
          infoWindow: const gmaps.InfoWindow(title: 'Tujuan'),
        ),
      ],
    };

    // gesturesEnabled sepenuhnya ditentukan host per step (bug fix: dulu
    // hardcoded false untuk mode radar/static, jadi peta step form/searching
    // tidak bisa digeser sama sekali walau host mengirim true).
    final gesturesOn = widget.gesturesEnabled;

    return gmaps.GoogleMap(
      initialCameraPosition: gmaps.CameraPosition(
        target: center,
        zoom: widget.mode == OrderFlowMapMode.radar ? widget.radarZoom : 15,
      ),
      onMapCreated: widget.onMapCreated,
      padding: EdgeInsets.only(bottom: widget.mapBottomPad),
      markers: markers,
      // radar (step form, sebelum order dibuat) juga bisa render polyline —
      // dipakai gambar rute biru jemput→tujuan/antar untuk kategori
      // tipe_lokasi (ojek/jastip/kurir), lihat OrderFormContent.
      polylines: (widget.mode == OrderFlowMapMode.tracking ||
              widget.mode == OrderFlowMapMode.radar)
          ? widget.polylines.toSet()
          : const {},
      // minMaxZoomPreference dipakai radar di sumber asli (form_order_screen.dart
      // baris 2276-2277) untuk cap animateCamera parent — disalin apa adanya,
      // tidak berpengaruh di mode lain.
      minMaxZoomPreference: widget.mode == OrderFlowMapMode.radar
          ? const gmaps.MinMaxZoomPreference(12, 19)
          : gmaps.MinMaxZoomPreference.unbounded,
      zoomControlsEnabled: false,
      zoomGesturesEnabled: gesturesOn,
      scrollGesturesEnabled: gesturesOn,
      tiltGesturesEnabled: gesturesOn,
      rotateGesturesEnabled: gesturesOn,
      myLocationEnabled: widget.showMyLocationDot,
      myLocationButtonEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
    );
  }
}
