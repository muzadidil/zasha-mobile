import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme/colors.dart';
import '../domain/jastip_models.dart';
import '../state/jastip_beranda_notifier.dart';

/// Search bar DALAM 1 halaman warung (diskusi lanjutan case-6, 17 Agustus
/// 2026) — autocomplete gaya sama beranda (saran dari nama produk yang
/// benar-benar ada di warung ini, mirip Google Maps/Search), TAPI scope
/// dipersempit ke warung ini saja. TIDAK ADA rentang harga (sengaja
/// dikeluarkan — user: "rentang harga hanya di halaman beranda untuk
/// perbandingan antar warung").
///
/// Tap saran ATAU tekan enter → `onSubmit` (server-side re-fetch produk
/// warung dgn `q=`). Ketik → `onChanged` (debounce dikelola
/// [JastipWarungSearchSuggestNotifier], dropdown saran muncul di bawah).
class JastipWarungSearchBar extends ConsumerWidget {
  final int warungId;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmit;
  final VoidCallback onClear;

  const JastipWarungSearchBar({
    super.key,
    required this.warungId,
    required this.controller,
    required this.onChanged,
    required this.onSubmit,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestions = ref.watch(jastipWarungSearchSuggestProvider(warungId));
    final hPad = MediaQuery.sizeOf(context).width * 0.04;

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, value, _) {
              final hasText = value.text.isNotEmpty;
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: TextField(
                  controller: controller,
                  onChanged: (v) {
                    onChanged(v);
                    ref
                        .read(
                            jastipWarungSearchSuggestProvider(warungId).notifier)
                        .query(v);
                  },
                  onSubmitted: (v) {
                    ref
                        .read(
                            jastipWarungSearchSuggestProvider(warungId).notifier)
                        .clear();
                    onSubmit(v);
                  },
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.slate800,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Cari produk dalam warung ini...',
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
                            onPressed: () {
                              controller.clear();
                              ref
                                  .read(jastipWarungSearchSuggestProvider(
                                          warungId)
                                      .notifier)
                                  .clear();
                              onClear();
                            },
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
          if (suggestions.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final s in suggestions)
                    _SuggestionTile(
                      suggestion: s,
                      onTap: () {
                        controller.text = s.label;
                        ref
                            .read(jastipWarungSearchSuggestProvider(warungId)
                                .notifier)
                            .clear();
                        onSubmit(s.label);
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  final JastipSearchSuggestion suggestion;
  final VoidCallback onTap;
  const _SuggestionTile({required this.suggestion, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            const Icon(Icons.search, size: 16, color: AppColors.slate400),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                suggestion.label,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.slate800,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
