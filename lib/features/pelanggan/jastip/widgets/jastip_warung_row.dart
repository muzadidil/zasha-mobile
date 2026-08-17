import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';
import '../state/jastip_beranda_notifier.dart';

/// Baris ikon WARUNG jastip — horizontal scroll, tap → `/jastip/warung/{id}`.
///
/// GANTI [JastipTokoRow] di beranda (case-6,
/// solution_and_problem/case-6-warung-vs-toko-tampilan-pelanggan.md di
/// repo backend zasha-app): pelanggan browsing WARUNG (lokasi fisik),
/// bukan TOKO (identitas reseller mitra) — 1 warung fisik bisa
/// "digabung-jualan" banyak mitra sekaligus, produknya digabung tampil
/// 1 halaman detail. [JastipTokoRow] TETAP ADA (dipakai
/// `beranda_jastip_screen.dart` legacy yang sengaja tidak di-routing
/// lagi), TIDAK dihapus dari kodebase.
///
/// Gagal load atau kosong → tersembunyi otomatis (no error banner): baris
/// warung itu pelengkap, bukan konten utama beranda.
class JastipWarungRow extends ConsumerWidget {
  const JastipWarungRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(jastipWarungListProvider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (warungs) {
        if (warungs.isEmpty) return const SizedBox.shrink();
        return SizedBox(
          height: 96,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            scrollDirection: Axis.horizontal,
            itemCount: warungs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (_, i) => _WarungIconItem(warung: warungs[i]),
          ),
        );
      },
    );
  }
}

class _WarungIconItem extends StatelessWidget {
  final JastipWarungRingkas warung;
  const _WarungIconItem({required this.warung});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/jastip/warung/${warung.id}'),
      child: SizedBox(
        width: 60,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _WarungAvatar(foto: warung.foto, nama: warung.nama),
            const SizedBox(height: 5),
            Text(
              warung.nama,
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

class _WarungAvatar extends StatelessWidget {
  final String? foto;
  final String nama;
  const _WarungAvatar({required this.foto, required this.nama});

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
