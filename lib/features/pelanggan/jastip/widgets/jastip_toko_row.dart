import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';
import '../state/jastip_beranda_notifier.dart';

/// Baris ikon toko jastip — horizontal scroll, tap → `/jastip/toko/{id}`.
///
/// Diekstrak dari private `_JastipTokoRow` di `beranda_jastip_screen.dart`
/// saat beranda dirombak jadi katalog (case-5) — sekarang dipakai beranda
/// baru DAN layar jastip lama, jadi tidak boleh private lagi. Isinya sama
/// persis, tidak ada perubahan perilaku.
///
/// Gagal load atau kosong → tersembunyi otomatis (no error banner): baris
/// toko itu pelengkap, bukan konten utama beranda.
class JastipTokoRow extends ConsumerWidget {
  const JastipTokoRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(jastipTokoListProvider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (tokos) {
        if (tokos.isEmpty) return const SizedBox.shrink();
        return SizedBox(
          height: 96,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            scrollDirection: Axis.horizontal,
            itemCount: tokos.length,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (_, i) => _TokoIconItem(toko: tokos[i]),
          ),
        );
      },
    );
  }
}

class _TokoIconItem extends StatelessWidget {
  final JastipTokoRingkas toko;
  const _TokoIconItem({required this.toko});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/jastip/toko/${toko.id}'),
      child: SizedBox(
        width: 60,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TokoAvatar(foto: toko.foto, nama: toko.namaToko),
            const SizedBox(height: 5),
            Text(
              toko.namaToko,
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
      ),
    );
  }
}

class _TokoAvatar extends StatelessWidget {
  final String? foto;
  final String nama;
  const _TokoAvatar({required this.foto, required this.nama});

  @override
  Widget build(BuildContext context) {
    final inisial = nama.isNotEmpty ? nama[0].toUpperCase() : '?';
    final Widget placeholder = CircleAvatar(
      radius: 28,
      backgroundColor: AppColors.navy.withValues(alpha: 0.1),
      child: Text(
        inisial,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColors.navy,
        ),
      ),
    );

    if (foto == null || foto!.isEmpty) return placeholder;

    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: foto!,
        width: 56,
        height: 56,
        fit: BoxFit.cover,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}
