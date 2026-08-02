import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import '../../theme/colors.dart';

/// Generate marker "lokasi pelanggan/tujuan" bergaya logo Zasha secara
/// programmatic (dart:ui Canvas, tanpa file aset) — lingkaran navy + huruf
/// "Z" emas tebal di tengah + ring putih tebal + glow putih di sekeliling.
/// Menggantikan `BitmapDescriptor.defaultMarkerWithHue(hueRed)` bawaan
/// Google Maps untuk marker tujuan/pelanggan.
Future<gmaps.BitmapDescriptor> buildZashaDestinationMarker({
  double size = 120,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final center = Offset(size / 2, size / 2);

  // 1. Glow luar — putih, tipis, blur besar.
  final outerGlowPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.35)
    ..maskFilter = ui.MaskFilter.blur(BlurStyle.normal, size * 0.12);
  canvas.drawCircle(center, size * 0.46, outerGlowPaint);

  // 2. Glow tengah — putih, lebih pekat, blur lebih kecil.
  final midGlowPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.6)
    ..maskFilter = ui.MaskFilter.blur(BlurStyle.normal, size * 0.06);
  canvas.drawCircle(center, size * 0.38, midGlowPaint);

  // 3. Ring putih tebal.
  final ringPaint = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = size * 0.08;
  canvas.drawCircle(center, size * 0.32, ringPaint);

  // 4. Core navy solid.
  final corePaint = Paint()..color = AppColors.navy;
  canvas.drawCircle(center, size * 0.28, corePaint);

  // 5. Huruf "Z" emas tebal, center.
  final textPainter = TextPainter(textDirection: TextDirection.ltr)
    ..text = TextSpan(
      text: 'Z',
      style: TextStyle(
        fontSize: size * 0.32,
        fontWeight: FontWeight.bold,
        color: AppColors.gold,
      ),
    )
    ..layout();
  textPainter.paint(
    canvas,
    Offset(
      center.dx - textPainter.width / 2,
      center.dy - textPainter.height / 2,
    ),
  );

  final image =
      await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return gmaps.BitmapDescriptor.bytes(
    bytes!.buffer.asUint8List(),
    width: 44,
    height: 44,
  );
}

Future<gmaps.BitmapDescriptor>? _zashaDestinationMarkerFuture;

/// Cache module-level — sekali generate, dipakai ulang selama app hidup.
Future<gmaps.BitmapDescriptor> zashaDestinationMarkerIcon() {
  return _zashaDestinationMarkerFuture ??= buildZashaDestinationMarker();
}
