import 'package:flutter/material.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';

/// Search bar beranda jastip — rounded input (filter client-side) + tombol
/// sort harga di kanan. Background putih dgn shadow halus supaya kontras
/// dgn AppBar navy di atasnya dan bgWash di belakangnya.
class JastipSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final JastipSortHarga sort;
  final VoidCallback onToggleSort;

  const JastipSearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onClear,
    required this.sort,
    required this.onToggleSort,
  });

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 10),
      child: Row(
        children: [
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (_, value, _) {
                final hasText = value.text.isNotEmpty;
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: controller,
                    onChanged: onChanged,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.slate800,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Cari restoran, makanan, cuisine...',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: AppColors.slate400,
                        fontWeight: FontWeight.w500,
                      ),
                      prefixIcon: const Icon(
                        Icons.search,
                        color: AppColors.navy,
                        size: 20,
                      ),
                      suffixIcon: hasText
                          ? IconButton(
                              icon: const Icon(
                                Icons.close,
                                color: AppColors.slate400,
                                size: 18,
                              ),
                              onPressed: onClear,
                              tooltip: 'Hapus pencarian',
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 10),
          // Tombol filter — buka bottom sheet pilihan urutan harga
          // (Termurah/Termahal). Dulu ikon menu (☰) yang cuma toggle diam2
          // tanpa feedback visual jelas kalau tersentuh; sekarang eksplisit
          // ikon filter + sheet supaya jelas fungsinya & ada label pilihan.
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: () => _showFilterSheet(context),
              borderRadius: BorderRadius.circular(14),
              child: Tooltip(
                message: 'Filter: ${sort.label}',
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: AppColors.gold,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showFilterSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Urutkan Harga',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navyDark,
                  ),
                ),
                const SizedBox(height: 8),
                for (final opt in JastipSortHarga.values)
                  RadioListTile<JastipSortHarga>(
                    value: opt,
                    groupValue: sort,
                    contentPadding: EdgeInsets.zero,
                    activeColor: AppColors.navy,
                    title: Text(
                      opt.label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate800,
                      ),
                    ),
                    onChanged: (_) {
                      Navigator.of(sheetContext).pop();
                      if (opt != sort) onToggleSort();
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
