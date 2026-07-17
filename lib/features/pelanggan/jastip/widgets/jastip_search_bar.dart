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
          // Tombol menu (☰) gold — toggle sort harga (Termurah/Termahal).
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: onToggleSort,
              borderRadius: BorderRadius.circular(14),
              child: Tooltip(
                message: 'Urutkan: ${sort.label}',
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
                    Icons.menu_rounded,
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
}
