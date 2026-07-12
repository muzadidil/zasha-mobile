import 'package:flutter/material.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';

/// Section kategori jastip — header + baris tile horizontal scroll.
/// Tiap kategori punya warna aksen sendiri (ala grocery app modern);
/// state aktif = tile terisi warna aksen + shadow + animasi halus.
/// Tap = filter kategori (setKategori di notifier) — fungsi tidak berubah.
class JastipCategoryRow extends StatelessWidget {
  final JastipKategori active;
  final ValueChanged<JastipKategori> onKategori;
  const JastipCategoryRow({
    super.key,
    required this.active,
    required this.onKategori,
  });

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 18, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(right: hPad),
            child: const Row(
              children: [
                Text(
                  'Kategori',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navyDark,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 96,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.only(right: hPad),
              itemCount: JastipKategori.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                final k = JastipKategori.values[i];
                return _CategoryTile(
                  kategori: k,
                  active: k == active,
                  onTap: () => onKategori(k),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Tile kategori: squircle 64px dengan warna aksen per-kategori + label.
/// Aktif → terisi penuh warna aksen, icon putih, shadow berwarna, dan
/// label menebal — transisi via AnimatedContainer (250ms).
class _CategoryTile extends StatelessWidget {
  final JastipKategori kategori;
  final bool active;
  final VoidCallback onTap;
  const _CategoryTile({
    required this.kategori,
    required this.active,
    required this.onTap,
  });

  // Icon + warna aksen representatif per kategori (data kategori = enum
  // tanpa gambar). Warna dari palet semantic yang sudah ada.
  (IconData, Color) get _look {
    switch (kategori) {
      case JastipKategori.semua:
        return (Icons.grid_view_rounded, AppColors.navy);
      case JastipKategori.makanan:
        return (Icons.ramen_dining_rounded, AppColors.warning);
      case JastipKategori.minuman:
        return (Icons.emoji_food_beverage_rounded, AppColors.info);
      case JastipKategori.snack:
        return (Icons.cookie_rounded, AppColors.goldDark);
      case JastipKategori.sembako:
        return (Icons.shopping_basket_rounded, AppColors.success);
      case JastipKategori.lainnya:
        return (Icons.auto_awesome_rounded, AppColors.slate600);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (icon, accent) = _look;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: active ? accent : accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(21),
              border: Border.all(
                color: active
                    ? Colors.transparent
                    : accent.withValues(alpha: 0.18),
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.38),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 27,
              color: active ? Colors.white : accent,
            ),
          ),
          const SizedBox(height: 7),
          SizedBox(
            width: 68,
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                fontSize: 11,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: active ? AppColors.navyDark : AppColors.slate600,
              ),
              child: Text(
                kategori.label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
