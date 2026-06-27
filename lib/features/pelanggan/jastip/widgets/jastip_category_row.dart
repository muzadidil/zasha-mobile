import 'package:flutter/material.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';

/// Section "Explore Categories" — judul + subjudul + link "More" + baris
/// kategori horizontal scroll. Kategori dari enum `JastipKategori` (data
/// nyata yang ada); karena enum tidak punya gambar, tiap kategori dirender
/// sebagai icon tile (bukan foto) — filter biasa, BUKAN tab dengan konten
/// berbeda. Tap = filter kategori (setKategori di notifier).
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
      padding: EdgeInsets.fromLTRB(hPad, 16, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(right: hPad),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: 'Explore ',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            TextSpan(
                              text: 'Categories',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.gold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Temukan makanan favorit by cuisine',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.slate400,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                // "More ›" — dekoratif. Semua kategori sudah tampil di row
                // bawah & tidak ada layar "all categories" terpisah, jadi
                // sengaja non-tappable (bukan link mati ke navigasi fiktif).
                const Padding(
                  padding: EdgeInsets.only(top: 2, left: 8),
                  child: Text(
                    'More ›',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 100,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.only(right: hPad),
              itemCount: JastipKategori.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 18),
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

/// Tile kategori: icon bulat soft-bg 72px + label. Active = navy filled.
class _CategoryTile extends StatelessWidget {
  final JastipKategori kategori;
  final bool active;
  final VoidCallback onTap;
  const _CategoryTile({
    required this.kategori,
    required this.active,
    required this.onTap,
  });

  // Icon representatif per kategori (data kategori = enum tanpa gambar).
  IconData get _icon {
    switch (kategori) {
      case JastipKategori.semua:
        return Icons.apps_rounded;
      case JastipKategori.makanan:
        return Icons.restaurant_rounded;
      case JastipKategori.minuman:
        return Icons.local_cafe_rounded;
      case JastipKategori.snack:
        return Icons.bakery_dining_rounded;
      case JastipKategori.sembako:
        return Icons.shopping_basket_rounded;
      case JastipKategori.lainnya:
        return Icons.category_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: active
                  ? AppColors.navy
                  : AppColors.navy.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(20),
            ),
            alignment: Alignment.center,
            child: Icon(
              _icon,
              size: 28,
              color: active ? Colors.white : AppColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 72,
            child: Text(
              kategori.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: active ? AppColors.navy : AppColors.slate600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
