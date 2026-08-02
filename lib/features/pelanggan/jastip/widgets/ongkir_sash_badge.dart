import 'package:flutter/material.dart';

import '../../../../theme/colors.dart';

/// Selempang diagonal di pojok foto produk — gaya selempang Miss Universe
/// (nama negara), isinya "GRATIS ONGKIR" atau "ONGKIR -n%". Null/kosong =
/// tidak render apa-apa (ongkir normal). Sumber label: backend
/// `JastipProduk::ongkir_badge_label` — lihat docs/fitur/ongkir-per-produk.md
class OngkirSashBadge extends StatelessWidget {
  final String? label;
  final Widget child;

  const OngkirSashBadge({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    final text = label;
    if (text == null || text.isEmpty) return child;

    final isGratis = text.toUpperCase().contains('GRATIS');

    return Banner(
      message: text,
      location: BannerLocation.topEnd,
      color: isGratis ? AppColors.success : AppColors.warning,
      textStyle: const TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w800,
        color: Colors.white,
        letterSpacing: 0.3,
      ),
      child: child,
    );
  }
}
