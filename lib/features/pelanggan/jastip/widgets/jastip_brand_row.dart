import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';
import '../state/jastip_beranda_notifier.dart';

/// Baris "Brand" — logo merek, mengikuti kategori PRODUK yang sedang aktif
/// (sub-tugas 5.4). `kategoriId` null = "Semua" kategori aktif → baris ini
/// sengaja disembunyikan (rekomendasi case: hindari daftar merek
/// kepanjangan tak terkurasi saat belum ada kategori spesifik dipilih).
///
/// Kosong/gagal load → tersembunyi otomatis, sama pola `JastipTokoRow`.
class JastipBrandRow extends ConsumerWidget {
  final int? kategoriId;
  const JastipBrandRow({super.key, required this.kategoriId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (kategoriId == null) return const SizedBox.shrink();
    final async = ref.watch(jastipMerekListProvider(kategoriId));
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (mereks) {
        if (mereks.isEmpty) return const SizedBox.shrink();
        final hPad = MediaQuery.sizeOf(context).width * 0.04;
        return Padding(
          padding: EdgeInsets.fromLTRB(hPad, 4, 0, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(right: hPad),
                child: const Text(
                  'Brand',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navyDark,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 84,
                child: ListView.separated(
                  padding: EdgeInsets.only(right: hPad),
                  scrollDirection: Axis.horizontal,
                  itemCount: mereks.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (_, i) => _BrandItem(merek: mereks[i]),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BrandItem extends StatelessWidget {
  final JastipMerekItem merek;
  const _BrandItem({required this.merek});

  @override
  Widget build(BuildContext context) {
    final inisial = merek.nama.isNotEmpty ? merek.nama[0].toUpperCase() : '?';
    final Widget placeholder = CircleAvatar(
      radius: 26,
      backgroundColor: AppColors.navy.withValues(alpha: 0.1),
      child: Text(
        inisial,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: AppColors.navy,
        ),
      ),
    );

    return SizedBox(
      width: 58,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          merek.logoUrl == null
              ? placeholder
              : ClipOval(
                  child: CachedNetworkImage(
                    imageUrl: merek.logoUrl!,
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => placeholder,
                    errorWidget: (_, _, _) => placeholder,
                  ),
                ),
          const SizedBox(height: 5),
          Text(
            merek.nama,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.navyDark,
            ),
          ),
        ],
      ),
    );
  }
}
