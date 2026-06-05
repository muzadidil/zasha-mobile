import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/colors.dart';
import '../state/jastip_cart_notifier.dart';

/// Icon cart di AppBar dgn badge merah `totalQty`. Tap → push ke
/// `/jastip/keranjang`. Watch `jastipCartProvider` supaya badge auto-update
/// saat add/remove/clear.
///
/// Dipakai di multiple layar jastip (beranda, detail toko, dst) supaya
/// user gak hilang akses ke keranjang setelah pindah halaman. Ekstrak
/// dari `_CartAppBarAction` privat di beranda_jastip_screen jadi widget
/// public di sini.
///
/// Asumsi: AppBar parent pakai `foregroundColor: Colors.white` (atau
/// navy/gold theme yg compatible). Icon + badge dirancang kontras di
/// background navy.
class CartAppBarAction extends ConsumerWidget {
  const CartAppBarAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final qty = ref.watch(jastipCartProvider).totalQty;
    return IconButton(
      tooltip: 'Keranjang',
      onPressed: () => context.push('/jastip/keranjang'),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.shopping_cart_outlined, color: Colors.white),
          if (qty > 0)
            Positioned(
              right: -6,
              top: -4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.navy, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  qty > 99 ? '99+' : '$qty',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
