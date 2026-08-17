import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';
import '../state/jastip_beranda_notifier.dart';

/// Section kategori jastip — header + baris tile horizontal scroll.
/// Kategori di-fetch dinamis dari backend ([jastipKategoriListProvider])
/// supaya kategori baru yang admin tambah di Filament langsung muncul
/// tanpa rebuild app. Tile pertama selalu "Semua" (kategori = null, no
/// filter, reset baris chip ke ROOT). Tiap kategori punya warna aksen
/// sendiri (ala grocery app modern); state aktif = tile terisi warna aksen
/// + shadow + animasi halus.
///
/// Drill-down (sub-tugas 5.2): tap kategori berAnak → baris chip GANTI
/// tampilkan anak-anaknya (widget ini re-render dari [parentId] baru yang
/// dikirim parent via `active`/state notifier) + produk langsung ter-filter
/// ke kategori itu. Tap kategori daun (tanpa anak) → filter produk saja,
/// baris chip tidak berubah. Logic drill dikelola notifier
/// (`setKategori`), widget ini murni render dari state.
class JastipCategoryRow extends ConsumerWidget {
  final JastipKategoriItem? active;
  final ValueChanged<JastipKategoriItem?> onKategori;
  /// Parent id kategori yang sedang di-drill (sub-tugas 5.2) — `null` =
  /// baris chip level ROOT. Dari `jastipBerandaProvider.state.drillParentId`.
  /// Diabaikan kalau [warungId] diisi (kategori warung tidak ada drill-down).
  final int? parentId;
  /// Diisi → sumber kategori GANTI ke [jastipWarungKategoriListProvider]
  /// (kategori TERFILTER milik warung ini saja, fitur lanjutan case-6, 17
  /// Agustus 2026), bukan [jastipKategoriListProvider] global. Dipakai
  /// [DetailWarungScreen].
  final int? warungId;
  const JastipCategoryRow({
    super.key,
    required this.active,
    required this.onKategori,
    this.parentId,
    this.warungId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    final kategoris = warungId != null
        ? ref.watch(jastipWarungKategoriListProvider(warungId!)).value ??
            const <JastipKategoriItem>[]
        : ref.watch(jastipKategoriListProvider(parentId)).value ??
            const <JastipKategoriItem>[];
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
            // 108 (dulu 96) — label kategori sekarang bisa 2 baris (lihat
            // _CategoryTile) supaya nama panjang seperti "Beras Merah"
            // tidak terpotong "...".
            height: 108,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.only(right: hPad),
              itemCount: kategoris.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                if (i == 0) {
                  return _CategoryTile(
                    kategori: null,
                    active: active == null,
                    onTap: () => onKategori(null),
                  );
                }
                final k = kategoris[i - 1];
                return _CategoryTile(
                  kategori: k,
                  active: active?.id == k.id,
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
  /// `null` = tile "Semua".
  final JastipKategoriItem? kategori;
  final bool active;
  final VoidCallback onTap;
  const _CategoryTile({
    required this.kategori,
    required this.active,
    required this.onTap,
  });

  String get _label => kategori?.nama ?? 'Semua';

  // Icon + warna aksen representatif per kategori. Slug lama (dari 5
  // kategori bawaan) dapat mapping dedicated; kategori baru yang admin
  // tambah di Filament (slug belum dikenal) fallback ke tampilan generik
  // supaya tetap tampil dengan benar, bukan crash.
  (IconData, Color) get _look {
    switch (kategori?.slug) {
      case null:
        return (Icons.grid_view_rounded, AppColors.navy);
      case 'makanan':
        return (Icons.ramen_dining_rounded, AppColors.warning);
      case 'minuman':
        return (Icons.emoji_food_beverage_rounded, AppColors.info);
      case 'snack':
        return (Icons.cookie_rounded, AppColors.goldDark);
      case 'sembako':
        return (Icons.shopping_basket_rounded, AppColors.success);
      default:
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
            child: kategori?.iconImageUrl != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(21),
                    child: CachedNetworkImage(
                      imageUrl: kategori!.iconImageUrl!,
                      width: 62,
                      height: 62,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => Icon(
                        icon,
                        size: 27,
                        color: active ? Colors.white : accent,
                      ),
                      errorWidget: (_, _, _) => Icon(
                        icon,
                        size: 27,
                        color: active ? Colors.white : accent,
                      ),
                    ),
                  )
                : Icon(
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
                height: 1.15,
              ),
              child: Text(
                _label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
