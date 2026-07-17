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

class _OrderFlowMapState extends State<OrderFlowMap> {
  @override
  Widget build(BuildContext context) {
    final center = gmaps.LatLng(widget.centerLat, widget.centerLng);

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
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueRed,
          ),
          infoWindow: const gmaps.InfoWindow(title: 'Lokasi kamu'),
        ),
      // Marker mitra — cuma mode tracking, cuma kalau posisi ada.
      // Style disalin persis dari _buildTrackingMap() baris 843-852.
      if (widget.mode == OrderFlowMapMode.tracking &&
          widget.mitraLocation != null)
        gmaps.Marker(
          markerId: const gmaps.MarkerId('mitra'),
          position: widget.mitraLocation!,
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueYellow,
          ),
          anchor: const Offset(0.5, 0.5),
          flat: true,
          infoWindow: gmaps.InfoWindow(title: widget.mitraNama ?? 'Mitra'),
        ),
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
      polylines: widget.mode == OrderFlowMapMode.tracking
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
