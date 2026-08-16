import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme/colors.dart';
import '../state/jastip_grid_density_provider.dart';

/// Skeleton banner promo — rounded rectangle solid-color seukuran banner
/// asli (tinggi 130, radius 18) supaya transisi loading→data halus.
class JastipPromoSkeleton extends StatelessWidget {
  const JastipPromoSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 6),
      child: Container(
        height: 130,
        decoration: BoxDecoration(
          color: AppColors.slate100,
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    );
  }
}

/// Skeleton grid produk — rounded rectangle solid-color sejumlah
/// placeholder.
///
/// Kolom & aspect ratio dibaca dari [jastipGridDensityProvider], SAMA
/// dengan grid asli — kalau tidak sinkron, layout "loncat" pas data
/// selesai load (skeleton 2 kolom → grid 4 kolom).
class JastipProdukGridSkeleton extends ConsumerWidget {
  const JastipProdukGridSkeleton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final density = ref.watch(jastipGridDensityProvider);
    final screenW = MediaQuery.sizeOf(context).width;
    final hPad = screenW * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 24),
      child: GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: density.cols,
        mainAxisSpacing: 18,
        crossAxisSpacing: 12,
        childAspectRatio: density.aspectRatio,
        children: List.generate(
          density.cols * 2,
          (_) => Container(
            decoration: BoxDecoration(
              color: AppColors.slate100,
              borderRadius: BorderRadius.circular(density.compact ? 14 : 18),
            ),
          ),
        ),
      ),
    );
  }
}

class JastipLoadMoreSpinner extends StatelessWidget {
  const JastipLoadMoreSpinner({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: SizedBox(
          width: 22, height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.4, color: AppColors.navy,
          ),
        ),
      ),
    );
  }
}
