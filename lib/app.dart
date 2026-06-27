import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'theme/theme_data.dart';
import 'router/app_router.dart';

class ZashaApp extends ConsumerWidget {
  const ZashaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Zasha',
      theme: AppTheme.light(),
      routerConfig: ref.watch(routerProvider),
      debugShowCheckedModeBanner: false,
      // Clamp text scale OS (Setelan > Tampilan > Ukuran font) ke 0.85-1.15.
      // Tanpa ini, user dgn font scale besar (1.3-2.0×) bikin layout compact
      // (card grid, search bar) pecah/overflow karena semua fontSize fixed
      // ikut melebar tanpa batas.
      builder: (context, child) {
        final clamped = MediaQuery.textScalerOf(context).clamp(
          minScaleFactor: 0.85,
          maxScaleFactor: 1.15,
        );
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: clamped),
          child: child!,
        );
      },
    );
  }
}
