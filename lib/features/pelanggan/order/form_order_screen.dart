import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../theme/colors.dart';
import '../dashboard/categories.dart';

class FormOrderScreen extends StatefulWidget {
  final String? initialKategoriId;

  const FormOrderScreen({super.key, this.initialKategoriId});

  @override
  State<FormOrderScreen> createState() => _FormOrderScreenState();
}

class _FormOrderScreenState extends State<FormOrderScreen> {
  Category? _selectedCategory;
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _addressController = TextEditingController();
  final _addressFocus = FocusNode();
  bool _showSuggestions = false;
  int _budget = 50000;
  String? _metodeBayar;
  String _timeoutType = 'singkat';
  int _timeoutMinutes = 60;

  static const _budgetMin = 10000;
  static const _budgetMax = 1000000;
  static const _budgetStep = 5000;

  static const _singkatPresets = [
    _DurasiPreset(minutes: 30, label: '30 menit'),
    _DurasiPreset(minutes: 60, label: '1 jam'),
  ];

  static const _panjangPresets = [
    _DurasiPreset(minutes: 180, label: '3 jam'),
    _DurasiPreset(minutes: 360, label: '6 jam'),
    _DurasiPreset(minutes: 1440, label: '1 hari'),
    _DurasiPreset(minutes: 4320, label: '3 hari'),
    _DurasiPreset(minutes: 10080, label: '7 hari'),
    _DurasiPreset(minutes: 43200, label: '30 hari'),
  ];

  static const _dummyAddresses = [
    _Address(
      main: 'Jl. Soekarno Hatta, Krajan',
      secondary: 'Karangsono, Bangsalsari, Jember',
    ),
    _Address(
      main: 'Jl. Gajah Mada No. 12',
      secondary: 'Sumbersari, Jember',
    ),
    _Address(
      main: 'Universitas Jember (UNEJ)',
      secondary: 'Sumbersari, Jember',
    ),
    _Address(main: 'Alun-Alun Jember', secondary: 'Patrang, Jember'),
    _Address(main: 'RS Bina Sehat Jember', secondary: 'Sumbersari, Jember'),
    _Address(main: 'Pasar Tanjung Jember', secondary: 'Kaliwates, Jember'),
    _Address(main: 'Stasiun Jember', secondary: 'Jember Kidul, Kaliwates'),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialKategoriId != null) {
      _selectedCategory = kCategories.firstWhere(
        (c) => c.id == widget.initialKategoriId,
        orElse: () => kCategories.first,
      );
    }
    _addressFocus.addListener(() {
      setState(() => _showSuggestions = _addressFocus.hasFocus);
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _addressController.dispose();
    _addressFocus.dispose();
    super.dispose();
  }

  bool get _isFormValid {
    return _selectedCategory != null &&
        _titleController.text.trim().length > 3 &&
        _descController.text.trim().length >= 10 &&
        _addressController.text.trim().length >= 10 &&
        _budget >= _budgetMin &&
        _metodeBayar != null &&
        _timeoutMinutes > 0;
  }

  DateTime get _timeoutAt =>
      DateTime.now().add(Duration(minutes: _timeoutMinutes));

  Map<String, dynamic> get _payload => {
        'kategori': _selectedCategory?.id,
        'deskripsi':
            '${_titleController.text.trim()}\n\n${_descController.text.trim()}',
        'budget': _budget,
        'alamat': _addressController.text.trim(),
        'metode_bayar': _metodeBayar,
        'timeout_type': _timeoutType,
        'timeout_at': _timeoutAt.toIso8601String(),
      };

  Future<void> _pickCategory() async {
    final picked = await showModalBottomSheet<Category>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategoryPickerSheet(selected: _selectedCategory),
    );
    if (picked != null) {
      setState(() => _selectedCategory = picked);
    }
  }

  void _onAddressPick(_Address addr) {
    _addressController.text = '${addr.main}, ${addr.secondary}';
    _addressFocus.unfocus();
    setState(() => _showSuggestions = false);
  }

  Future<void> _submit() async {
    if (!_isFormValid) return;
    final payload = _payload;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 28),
            SizedBox(width: 10),
            Expanded(child: Text('Order siap dikirim')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Data berikut akan dikirim ke API order:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              for (final e in payload.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.slate800,
                        height: 1.4,
                      ),
                      children: [
                        TextSpan(
                          text: '${e.key}: ',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: '${e.value}'),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                '(demo — belum konek API)',
                style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: AppColors.slate400,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HeroHeader(onBack: () => context.go('/home')),
                Transform.translate(
                  offset: const Offset(0, -28),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        _FormCard(
                          step: 1,
                          label: 'KATEGORI JASA',
                          child: _CategoryPickerButton(
                            selected: _selectedCategory,
                            onTap: _pickCategory,
                          ),
                        ),
                        const SizedBox(height: 14),
                        _FormCard(
                          step: 2,
                          label: 'DETAIL ORDER',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                controller: _titleController,
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.slate800,
                                ),
                                decoration: const InputDecoration(
                                  hintText:
                                      'Judul singkat — contoh: Beli nasi padang',
                                  hintStyle: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.slate400,
                                  ),
                                  isDense: true,
                                  border: InputBorder.none,
                                ),
                              ),
                              const Divider(height: 16),
                              TextField(
                                controller: _descController,
                                onChanged: (_) => setState(() {}),
                                minLines: 4,
                                maxLines: 8,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.slate800,
                                ),
                                decoration: const InputDecoration(
                                  hintText:
                                      'Detail lengkap: item, jumlah, tempat ambil, dll.',
                                  hintStyle: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.slate400,
                                  ),
                                  isDense: true,
                                  border: InputBorder.none,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        _FormCard(
                          step: 3,
                          label: 'LOKASI TUJUAN',
                          child: _AddressField(
                            controller: _addressController,
                            focusNode: _addressFocus,
                            onChanged: () => setState(() {}),
                            onClear: () {
                              _addressController.clear();
                              setState(() {});
                            },
                          ),
                        ),
                        if (_showSuggestions)
                          _AddressSuggestions(
                            query: _addressController.text,
                            items: _dummyAddresses,
                            onPick: _onAddressPick,
                          ),
                        const SizedBox(height: 14),
                        _BudgetCard(
                          budget: _budget,
                          min: _budgetMin,
                          max: _budgetMax,
                          step: _budgetStep,
                          onChanged: (v) => setState(() => _budget = v),
                        ),
                        const SizedBox(height: 14),
                        _FormCard(
                          step: 5,
                          label: 'METODE BAYAR',
                          child: _PaymentMethodPicker(
                            selected: _metodeBayar,
                            onPick: (v) => setState(() => _metodeBayar = v),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _FormCard(
                          step: 6,
                          label: 'BATAS WAKTU (TIMEOUT)',
                          child: _TimeoutPicker(
                            timeoutType: _timeoutType,
                            minutes: _timeoutMinutes,
                            singkatPresets: _singkatPresets,
                            panjangPresets: _panjangPresets,
                            onTypeChanged: (t) {
                              setState(() {
                                _timeoutType = t;
                                _timeoutMinutes =
                                    t == 'singkat' ? 60 : 180;
                              });
                            },
                            onMinutesChanged: (m) =>
                                setState(() => _timeoutMinutes = m),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const _TrustNotice(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _CtaBar(
              enabled: _isFormValid,
              onSubmit: _submit,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// HERO HEADER
// ============================================================

class _HeroHeader extends StatelessWidget {
  final VoidCallback onBack;

  const _HeroHeader({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 52, left: 20, right: 20, bottom: 56),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.gold.withValues(alpha: 0.18),
                    AppColors.gold.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _RoundIconButton(
                    icon: Icons.arrow_back,
                    onTap: onBack,
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Text(
                      '✨ POSTING ORDER',
                      style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(width: 38),
                ],
              ),
              const SizedBox(height: 18),
              RichText(
                text: const TextSpan(
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                  children: [
                    TextSpan(text: 'Mau dibantu '),
                    TextSpan(
                      text: 'apa',
                      style: TextStyle(color: AppColors.gold),
                    ),
                    TextSpan(text: '?'),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Isi 1 form aja. Zasha terdekat langsung lihat & ambil.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _RoundIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

// ============================================================
// FORM CARD WRAPPER
// ============================================================

class _FormCard extends StatelessWidget {
  final int step;
  final String label;
  final Widget child;

  const _FormCard({
    required this.step,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$step',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.slate600,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

// ============================================================
// CATEGORY PICKER
// ============================================================

class _CategoryPickerButton extends StatelessWidget {
  final Category? selected;
  final VoidCallback onTap;

  const _CategoryPickerButton({required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(
              color: selected != null
                  ? AppColors.navy.withValues(alpha: 0.3)
                  : AppColors.slate200,
            ),
            borderRadius: BorderRadius.circular(12),
            color: selected != null ? AppColors.bgWash : Colors.white,
          ),
          child: selected == null
              ? Row(
                  children: const [
                    Icon(
                      Icons.add_circle_outline,
                      color: AppColors.slate400,
                      size: 22,
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Pilih kategori jasa',
                      style: TextStyle(
                        color: AppColors.slate400,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.navy.withValues(alpha: 0.15),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        selected!.emoji,
                        style: const TextStyle(fontSize: 24),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selected!.name,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            selected!.desc,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.slate600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: AppColors.slate400,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _CategoryPickerSheet extends StatelessWidget {
  final Category? selected;

  const _CategoryPickerSheet({required this.selected});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.only(top: 12, bottom: 16),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.slate200,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Pilih Kategori',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: kCategories.length,
              itemBuilder: (_, i) {
                final cat = kCategories[i];
                final isSelected = selected?.id == cat.id;
                return InkWell(
                  onTap: () => Navigator.of(context).pop(cat),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.bgWash,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            cat.emoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cat.name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.slate800,
                                ),
                              ),
                              Text(
                                cat.desc,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.slate600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isSelected)
                          const Icon(
                            Icons.check_circle,
                            color: AppColors.navy,
                            size: 22,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ADDRESS FIELD + SUGGESTIONS
// ============================================================

class _Address {
  final String main;
  final String secondary;

  const _Address({required this.main, required this.secondary});
}

class _AddressField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onChanged;
  final VoidCallback onClear;

  const _AddressField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.slate200),
        borderRadius: BorderRadius.circular(12),
        color: Colors.white,
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.navy, AppColors.navyDark],
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.place, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: (_) => onChanged(),
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.slate800,
              ),
              decoration: const InputDecoration(
                hintText: 'Ketik nama tempat atau alamat...',
                hintStyle: TextStyle(
                  fontSize: 14,
                  color: AppColors.slate400,
                ),
                isDense: true,
                border: InputBorder.none,
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: onClear,
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, color: AppColors.slate400, size: 18),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddressSuggestions extends StatelessWidget {
  final String query;
  final List<_Address> items;
  final ValueChanged<_Address> onPick;

  const _AddressSuggestions({
    required this.query,
    required this.items,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? items
        : items
            .where((a) =>
                a.main.toLowerCase().contains(q) ||
                a.secondary.toLowerCase().contains(q))
            .toList();

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Text(
              'POWERED BY GOOGLE',
              style: TextStyle(
                color: AppColors.slate400,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Tidak ada hasil',
                style: TextStyle(color: AppColors.slate400, fontSize: 13),
              ),
            )
          else
            ...filtered.map(
              (a) => InkWell(
                onTap: () => onPick(a),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        color: AppColors.navy,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.main,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.slate800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              a.secondary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.slate600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

// ============================================================
// BUDGET CARD
// ============================================================

class _BudgetCard extends StatelessWidget {
  final int budget;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  const _BudgetCard({
    required this.budget,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
  });

  static const _presets = [25000, 50000, 100000, 200000];

  String _formatRp(int v) {
    final s = v.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final fromEnd = s.length - i;
      buf.write(s[i]);
      if (fromEnd > 1 && (fromEnd - 1) % 3 == 0) buf.write('.');
    }
    return 'Rp $buf';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: const Text(
                  '4',
                  style: TextStyle(
                    color: AppColors.navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'BUDGET KAMU',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            _formatRp(budget),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.gold,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.2),
              thumbColor: AppColors.gold,
              overlayColor: AppColors.gold.withValues(alpha: 0.2),
              trackHeight: 4,
            ),
            child: Slider(
              value: budget.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: (max - min) ~/ step,
              onChanged: (v) => onChanged(v.toInt()),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in _presets)
                _BudgetChip(
                  value: v,
                  label: '${(v / 1000).toInt()}rb',
                  active: budget == v,
                  onTap: () => onChanged(v),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetChip extends StatelessWidget {
  final int value;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _BudgetChip({
    required this.value,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? AppColors.gold
                : Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: active
                  ? AppColors.gold
                  : Colors.white.withValues(alpha: 0.2),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? AppColors.navy : Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// TRUST NOTICE
// ============================================================

class _TrustNotice extends StatelessWidget {
  const _TrustNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: const Border(
          left: BorderSide(color: AppColors.gold, width: 3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.verified_user_outlined,
              color: AppColors.navy, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: const TextSpan(
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.slate800,
                  height: 1.4,
                ),
                children: [
                  TextSpan(
                    text: 'Pembayaran langsung ke Zasha',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(
                    text: ' setelah selesai. Komunikasi via WhatsApp.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// PAYMENT METHOD CARD
// ============================================================

class _PaymentMethod {
  final String value;
  final String label;
  final IconData icon;

  const _PaymentMethod({
    required this.value,
    required this.label,
    required this.icon,
  });
}

class _PaymentGroup {
  final String title;
  final List<_PaymentMethod> items;

  const _PaymentGroup({required this.title, required this.items});
}

const _paymentGroups = [
  _PaymentGroup(
    title: 'Cash',
    items: [
      _PaymentMethod(
        value: 'cash',
        label: 'Cash / Tunai',
        icon: Icons.payments_outlined,
      ),
    ],
  ),
  _PaymentGroup(
    title: 'Transfer Bank',
    items: [
      _PaymentMethod(
        value: 'transfer_bca',
        label: 'Transfer BCA',
        icon: Icons.account_balance_outlined,
      ),
      _PaymentMethod(
        value: 'transfer_bri',
        label: 'Transfer BRI',
        icon: Icons.account_balance_outlined,
      ),
      _PaymentMethod(
        value: 'transfer_mandiri',
        label: 'Transfer Mandiri',
        icon: Icons.account_balance_outlined,
      ),
      _PaymentMethod(
        value: 'transfer_bni',
        label: 'Transfer BNI',
        icon: Icons.account_balance_outlined,
      ),
    ],
  ),
  _PaymentGroup(
    title: 'E-Money',
    items: [
      _PaymentMethod(
        value: 'dana',
        label: 'DANA',
        icon: Icons.account_balance_wallet_outlined,
      ),
      _PaymentMethod(
        value: 'ovo',
        label: 'OVO',
        icon: Icons.account_balance_wallet_outlined,
      ),
      _PaymentMethod(
        value: 'gopay',
        label: 'GoPay',
        icon: Icons.account_balance_wallet_outlined,
      ),
      _PaymentMethod(
        value: 'shopeepay',
        label: 'ShopeePay',
        icon: Icons.account_balance_wallet_outlined,
      ),
      _PaymentMethod(
        value: 'linkaja',
        label: 'LinkAja',
        icon: Icons.account_balance_wallet_outlined,
      ),
    ],
  ),
];

class _PaymentMethodPicker extends StatelessWidget {
  final String? selected;
  final ValueChanged<String> onPick;

  const _PaymentMethodPicker({required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int g = 0; g < _paymentGroups.length; g++) ...[
          if (g > 0) const SizedBox(height: 12),
          Text(
            _paymentGroups[g].title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.slate600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in _paymentGroups[g].items)
                _PaymentChip(
                  method: m,
                  active: selected == m.value,
                  onTap: () => onPick(m.value),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        const Text(
          'Info untuk Zasha — bayar langsung ke Zasha setelah selesai',
          style: TextStyle(
            fontSize: 11,
            color: AppColors.slate400,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

class _PaymentChip extends StatelessWidget {
  final _PaymentMethod method;
  final bool active;
  final VoidCallback onTap;

  const _PaymentChip({
    required this.method,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active ? AppColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? AppColors.navy : AppColors.slate200,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                method.icon,
                size: 18,
                color: active ? AppColors.gold : AppColors.slate600,
              ),
              const SizedBox(width: 8),
              Text(
                method.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : AppColors.slate800,
                ),
              ),
              if (active) ...[
                const SizedBox(width: 6),
                const Icon(Icons.check_circle, size: 16, color: AppColors.gold),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// TIMEOUT CARD
// ============================================================

class _DurasiPreset {
  final int minutes;
  final String label;

  const _DurasiPreset({required this.minutes, required this.label});
}

class _TimeoutPicker extends StatelessWidget {
  final String timeoutType;
  final int minutes;
  final List<_DurasiPreset> singkatPresets;
  final List<_DurasiPreset> panjangPresets;
  final ValueChanged<String> onTypeChanged;
  final ValueChanged<int> onMinutesChanged;

  const _TimeoutPicker({
    required this.timeoutType,
    required this.minutes,
    required this.singkatPresets,
    required this.panjangPresets,
    required this.onTypeChanged,
    required this.onMinutesChanged,
  });

  @override
  Widget build(BuildContext context) {
    final presets =
        timeoutType == 'singkat' ? singkatPresets : panjangPresets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _TimeoutTypeCard(
                emoji: '🟢',
                title: 'Singkat (urgent)',
                desc: 'Order cepat, 30 menit - 1 jam',
                active: timeoutType == 'singkat',
                onTap: () => onTypeChanged('singkat'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TimeoutTypeCard(
                emoji: '🔵',
                title: 'Panjang (santai)',
                desc: 'Bisa nunggu, 1 jam - 30 hari',
                active: timeoutType == 'panjang',
                onTap: () => onTypeChanged('panjang'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in presets)
              _DurasiChip(
                label: p.label,
                active: minutes == p.minutes,
                onTap: () => onMinutesChanged(p.minutes),
              ),
          ],
        ),
      ],
    );
  }
}

class _TimeoutTypeCard extends StatelessWidget {
  final String emoji;
  final String title;
  final String desc;
  final bool active;
  final VoidCallback onTap;

  const _TimeoutTypeCard({
    required this.emoji,
    required this.title,
    required this.desc,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: active ? AppColors.bgWash : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? AppColors.navy : AppColors.slate200,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                  ),
                  if (active)
                    const Icon(
                      Icons.check_circle,
                      size: 18,
                      color: AppColors.navy,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                desc,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.slate600,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DurasiChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _DurasiChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? AppColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: active ? AppColors.navy : AppColors.slate200,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active ? Colors.white : AppColors.slate800,
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// CTA BAR
// ============================================================

class _CtaBar extends StatelessWidget {
  final bool enabled;
  final VoidCallback onSubmit;

  const _CtaBar({required this.enabled, required this.onSubmit});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: AppColors.slate200),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 52,
          child: ElevatedButton(
            onPressed: enabled ? onSubmit : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.navy,
              disabledBackgroundColor: AppColors.slate200,
              foregroundColor: Colors.white,
              disabledForegroundColor: AppColors.slate400,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Posting Sekarang',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                SizedBox(width: 8),
                Icon(Icons.arrow_forward, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
