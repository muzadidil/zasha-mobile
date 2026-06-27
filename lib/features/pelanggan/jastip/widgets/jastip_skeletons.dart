import 'package:flutter/material.dart';

import '../../../../theme/colors.dart';
import 'jastip_produk_grid.dart';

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
/// placeholder, ikut crossAxisCount & aspect ratio responsive yang sama
/// dengan grid asli supaya bentuknya konsisten.
class JastipProdukGridSkeleton extends StatelessWidget {
  const JastipProdukGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final cols = jastipGridCrossAxisCount(screenW);
    final hPad = screenW * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 24),
      child: GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: cols,
        mainAxisSpacing: 12,
        crossAxisSpacing: 8,
        childAspectRatio: cols == 3 ? 0.66 : 0.56,
        children: List.generate(
          cols * 2,
          (_) => Container(
            decoration: BoxDecoration(
              color: AppColors.slate100,
              borderRadius: BorderRadius.circular(14),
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
