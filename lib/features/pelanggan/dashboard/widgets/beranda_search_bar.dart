import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme/colors.dart';
import '../../jastip/domain/jastip_models.dart';
import '../../jastip/state/jastip_beranda_notifier.dart';

/// Search bar beranda utama (sub-tugas 5.7) — rounded input dgn dropdown
/// autocomplete (nama produk/warung/merek nyata dari sistem) + tombol
/// filter (sort harga + rentang harga MIN-MAX). Dipakai untuk bandingkan
/// produk LINTAS warung sambil masih di beranda — beda dari
/// [JastipSearchBar] (client-side filter, dipakai di dalam 1 warung).
class BerandaSearchBar extends ConsumerStatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final JastipSortHarga sort;
  final VoidCallback onToggleSort;
  final int? hargaMin;
  final int? hargaMax;
  final void Function({int? min, int? max}) onHargaRangeChanged;

  const BerandaSearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onClear,
    required this.sort,
    required this.onToggleSort,
    required this.hargaMin,
    required this.hargaMax,
    required this.onHargaRangeChanged,
  });

  @override
  ConsumerState<BerandaSearchBar> createState() => _BerandaSearchBarState();
}

class _BerandaSearchBarState extends ConsumerState<BerandaSearchBar> {
  final FocusNode _focusNode = FocusNode();
  bool _showDropdown = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      setState(() => _showDropdown = _focusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _selectSuggestion(String label) {
    widget.controller.text = label;
    widget.onChanged(label);
    ref.read(jastipSearchSuggestProvider.notifier).clear();
    _focusNode.unfocus();
    setState(() => _showDropdown = false);
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'warung':
        return Icons.storefront_outlined;
      case 'merek':
        return Icons.sell_outlined;
      default:
        return Icons.fastfood_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.sizeOf(context).width * 0.04;
    final suggestions = ref.watch(jastipSearchSuggestProvider);
    final hasActiveHarga = widget.hargaMin != null || widget.hargaMax != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: widget.controller,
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
                        controller: widget.controller,
                        focusNode: _focusNode,
                        onChanged: (q) {
                          widget.onChanged(q);
                          ref
                              .read(jastipSearchSuggestProvider.notifier)
                              .query(q);
                        },
                        onSubmitted: (_) {
                          ref.read(jastipSearchSuggestProvider.notifier).clear();
                          _focusNode.unfocus();
                        },
                        textInputAction: TextInputAction.search,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.slate800,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Cari produk, warung, merek...',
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
                                    widget.onClear();
                                    ref
                                        .read(
                                            jastipSearchSuggestProvider.notifier)
                                        .clear();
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
              ),
              const SizedBox(width: 10),
              // Tombol filter — buka bottom sheet (sort harga + rentang harga).
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () => _showFilterSheet(context),
                  borderRadius: BorderRadius.circular(14),
                  child: Tooltip(
                    message: hasActiveHarga
                        ? 'Filter aktif: ${widget.sort.label} + rentang harga'
                        : 'Filter: ${widget.sort.label}',
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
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
                        if (hasActiveHarga)
                          Positioned(
                            top: -2,
                            right: -2,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                color: AppColors.danger,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Dropdown saran — sumbernya nama produk/warung/merek yang benar2
          // ada di sistem (bukan random), mirip search box Google Maps.
          if (_showDropdown && suggestions.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.10),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: suggestions.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final s = suggestions[i];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      _iconForType(s.type),
                      color: AppColors.navy,
                      size: 18,
                    ),
                    title: Text(
                      s.label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate800,
                      ),
                    ),
                    onTap: () => _selectSuggestion(s.label),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  void _showFilterSheet(BuildContext context) {
    final minCtrl =
        TextEditingController(text: widget.hargaMin?.toString() ?? '');
    final maxCtrl =
        TextEditingController(text: widget.hargaMax?.toString() ?? '');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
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
                  const SizedBox(height: 4),
                  for (final opt in JastipSortHarga.values)
                    RadioListTile<JastipSortHarga>(
                      value: opt,
                      groupValue: widget.sort,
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
                      onChanged: (val) {
                        Navigator.of(sheetContext).pop();
                        if (val != widget.sort) widget.onToggleSort();
                      },
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    'Rentang Harga',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyDark,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Harga min',
                            prefixText: 'Rp ',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: maxCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Harga max',
                            prefixText: 'Rp ',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      if (widget.hargaMin != null || widget.hargaMax != null)
                        TextButton(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            widget.onHargaRangeChanged(min: null, max: null);
                          },
                          child: const Text('Reset'),
                        ),
                      const Spacer(),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.navy,
                        ),
                        onPressed: () {
                          final min = int.tryParse(minCtrl.text.trim());
                          final max = int.tryParse(maxCtrl.text.trim());
                          Navigator.of(sheetContext).pop();
                          widget.onHargaRangeChanged(min: min, max: max);
                        },
                        child: const Text('Terapkan'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
