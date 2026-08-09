// Field nama item rincian per-lokasi Jastip Custom (case 03) dengan
// autocomplete kamus (case 13) — pelanggan ketik, muncul saran nama item +
// harga referensi dari kamus global, tap 1 saran auto-fill controller
// harga (tetap bisa diedit manual setelahnya).
//
// Overlay manual (bukan widget `Autocomplete<T>` bawaan Flutter) karena
// field ini hidup di dalam Row sempit (tabel rincian item) — Autocomplete
// bawaan mengasumsikan lebar penuh & sulit dikustomisasi utk kasus ini.
// Debounce pakai Timer manual, sama pola dengan
// google_pickup_map_picker_screen.dart (tidak ada package debounce dipakai
// proyek ini).

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../theme/colors.dart';
import '../data/jastip_kamus_repository.dart';

class JastipItemAutocompleteField extends ConsumerStatefulWidget {
  const JastipItemAutocompleteField({
    super.key,
    required this.namaCtrl,
    required this.onNamaChanged,
    required this.onSuggestionPicked,
  });

  final TextEditingController namaCtrl;

  /// Dipanggil tiap ketikan berubah (setState di parent untuk rebuild total).
  final VoidCallback onNamaChanged;

  /// Dipanggil saat pelanggan tap 1 saran — parent isi hargaCtrl-nya.
  final void Function(JastipKamusSuggestion suggestion) onSuggestionPicked;

  @override
  ConsumerState<JastipItemAutocompleteField> createState() =>
      _JastipItemAutocompleteFieldState();
}

class _JastipItemAutocompleteFieldState
    extends ConsumerState<JastipItemAutocompleteField> {
  final LayerLink _layerLink = LayerLink();
  final FocusNode _focusNode = FocusNode();
  OverlayEntry? _overlayEntry;
  Timer? _debounce;
  List<JastipKamusSuggestion> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _removeOverlay();
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) {
      _removeOverlay();
    }
  }

  void _onChanged(String value) {
    widget.onNamaChanged();

    _debounce?.cancel();
    final query = value.trim();

    if (query.length < 2) {
      setState(() => _suggestions = const []);
      _removeOverlay();
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final repo = ref.read(jastipKamusRepositoryProvider);
      final results = await repo.autocomplete(query);
      if (!mounted) return;
      setState(() => _suggestions = results);
      if (results.isEmpty) {
        _removeOverlay();
      } else {
        _showOverlay();
      }
    });
  }

  void _pick(JastipKamusSuggestion s) {
    widget.namaCtrl.text = s.namaItem;
    widget.onSuggestionPicked(s);
    setState(() => _suggestions = const []);
    _removeOverlay();
    _focusNode.unfocus();
  }

  void _showOverlay() {
    _removeOverlay();
    final overlay = Overlay.of(context);
    _overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        width: 220,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 40),
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: _suggestions.length,
                itemBuilder: (context, i) {
                  final s = _suggestions[i];
                  return InkWell(
                    onTap: () => _pick(s),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.namaItem,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF1A2240),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            Formatters.rupiah(s.hargaSatuan),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.navy,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_overlayEntry!);
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: TextField(
        controller: widget.namaCtrl,
        focusNode: _focusNode,
        onChanged: _onChanged,
        style: const TextStyle(fontSize: 12, color: Color(0xFF1A2240)),
        decoration: InputDecoration(
          hintText: 'Mis. Gorengan',
          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF8892B0)),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 10,
          ),
        ),
      ),
    );
  }
}
