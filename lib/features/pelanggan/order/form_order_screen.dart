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
  // Step 1
  Category? _selectedCategory;
  // Step 2
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  // Step 3
  int _budget = 50000;
  // Step 4
  final List<_RincianItem> _rincianItems = [];
  // Step 5
  int _timeoutMinutes = 15;
  // Step 6
  _SavedAlamat? _selectedAlamat;
  bool _useGps = false;
  // Step 7
  String? _metodeBayar;

  static const _budgetMin = 10000;
  static const _budgetMax = 1000000;
  static const _budgetStep = 5000;

  static const _budgetPresets = [25000, 100000, 250000, 500000];
  static const _timeoutMin = 5;
  static const _timeoutMax = 240;
  static const _timeoutPresets = [
    _DurasiPreset(minutes: 15, label: '15 menit'),
    _DurasiPreset(minutes: 30, label: '30 menit'),
    _DurasiPreset(minutes: 60, label: '1 jam'),
    _DurasiPreset(minutes: 120, label: '2 jam'),
    _DurasiPreset(minutes: 240, label: '4 jam'),
  ];

  static const _dummyAlamat = _SavedAlamat(
    label: 'rumah baru',
    isDefault: true,
    full:
        'TOKO MARZA, Krajan, Karangsono, Kabupaten Jember, Jawa Timur',
  );

  @override
  void initState() {
    super.initState();
    if (widget.initialKategoriId != null) {
      _selectedCategory = kCategories.firstWhere(
        (c) => c.id == widget.initialKategoriId,
        orElse: () => kCategories.first,
      );
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  bool get _isFormValid {
    return _selectedCategory != null &&
        _titleController.text.trim().length >= 4 &&
        _descController.text.trim().length >= 5 &&
        _budget >= _budgetMin &&
        _timeoutMinutes >= _timeoutMin &&
        (_selectedAlamat != null || _useGps) &&
        _metodeBayar != null;
  }

  String get _timeoutType => _timeoutMinutes <= 60 ? 'singkat' : 'panjang';

  DateTime get _timeoutAt =>
      DateTime.now().add(Duration(minutes: _timeoutMinutes));

  String get _alamatFinal {
    if (_useGps) return 'GPS:current_location';
    return _selectedAlamat?.full ?? '';
  }

  Map<String, dynamic> get _payload => {
        'kategori': _selectedCategory?.id,
        'deskripsi':
            '${_titleController.text.trim()}\n\n${_descController.text.trim()}',
        'budget': _budget,
        'rincian_item': _rincianItems
            .map((r) => {
                  'nama': r.nama,
                  'qty': r.qty,
                  'harga': r.harga,
                })
            .toList(),
        'timeout_type': _timeoutType,
        'timeout_at': _timeoutAt.toIso8601String(),
        'alamat': _alamatFinal,
        'metode_bayar': _metodeBayar,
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

  Future<void> _editRincian() async {
    final result = await showModalBottomSheet<List<_RincianItem>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RincianItemSheet(initial: _rincianItems),
    );
    if (result != null) {
      setState(() {
        _rincianItems
          ..clear()
          ..addAll(result);
      });
    }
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
            padding: const EdgeInsets.only(bottom: 130),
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
                        // Step 1: Kategori
                        _FormCard(
                          step: 1,
                          label: 'KATEGORI JASA',
                          child: _CategoryPickerButton(
                            selected: _selectedCategory,
                            onTap: _pickCategory,
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Step 2: Detail Order
                        _FormCard(
                          step: 2,
                          label: 'DETAIL ORDER',
                          child: _DetailFields(
                            titleController: _titleController,
                            descController: _descController,
                            onChanged: () => setState(() {}),
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Step 3: Budget
                        _BudgetCard(
                          budget: _budget,
                          min: _budgetMin,
                          max: _budgetMax,
                          step: _budgetStep,
                          presets: _budgetPresets,
                          onChanged: (v) => setState(() => _budget = v),
                        ),
                        const SizedBox(height: 14),
                        // Step 4: Rincian Item (opsional)
                        _RincianItemCard(
                          items: _rincianItems,
                          onTap: _editRincian,
                        ),
                        const SizedBox(height: 14),
                        // Step 5: Batas Waktu
                        _FormCard(
                          step: 5,
                          label: 'BATAS WAKTU',
                          child: _TimeoutPicker(
                            minutes: _timeoutMinutes,
                            min: _timeoutMin,
                            max: _timeoutMax,
                            presets: _timeoutPresets,
                            onChanged: (m) =>
                                setState(() => _timeoutMinutes = m),
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Step 6: Alamat Tujuan
                        _AlamatCard(
                          selected: _selectedAlamat,
                          useGps: _useGps,
                          dummyAlamat: _dummyAlamat,
                          onGpsTap: () => setState(() {
                            _useGps = true;
                            _selectedAlamat = null;
                          }),
                          onAlamatTap: (a) => setState(() {
                            _selectedAlamat = a;
                            _useGps = false;
                          }),
                        ),
                        const SizedBox(height: 14),
                        // Step 7: Metode Bayar
                        _FormCard(
                          step: 7,
                          label: 'METODE BAYAR',
                          child: _PaymentMethodPicker(
                            selected: _metodeBayar,
                            onPick: (v) => setState(() => _metodeBayar = v),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const _TrustNotice(),
                        const SizedBox(height: 14),
                        const _SyaratFooter(),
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
                  _RoundIconButton(icon: Icons.arrow_back, onTap: onBack),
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
  final Widget? trailing;

  const _FormCard({
    required this.step,
    required this.label,
    required this.child,
    this.trailing,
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
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.slate600,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              ?trailing,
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
// STEP 1: CATEGORY PICKER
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
              ? const Row(
                  children: [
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
                    const Icon(Icons.chevron_right, color: AppColors.slate400),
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
// STEP 2: DETAIL FIELDS
// ============================================================

class _DetailFields extends StatelessWidget {
  final TextEditingController titleController;
  final TextEditingController descController;
  final VoidCallback onChanged;

  const _DetailFields({
    required this.titleController,
    required this.descController,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: titleController,
          onChanged: (_) => onChanged(),
          maxLength: 100,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.slate800,
          ),
          decoration: const InputDecoration(
            hintText: 'Judul singkat (cth: Beli rokok + nasi padang)',
            hintStyle: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.slate400,
            ),
            isDense: true,
            border: InputBorder.none,
            counterText: '',
          ),
        ),
        const Divider(height: 16),
        TextField(
          controller: descController,
          onChanged: (_) => onChanged(),
          minLines: 4,
          maxLines: 8,
          maxLength: 1000,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.slate800,
          ),
          decoration: InputDecoration(
            hintText:
                'Detail lengkap: ukuran, warna, merk, patokan, dll',
            hintStyle: const TextStyle(
              fontSize: 13,
              color: AppColors.slate400,
            ),
            isDense: true,
            border: InputBorder.none,
            counter: Align(
              alignment: Alignment.centerRight,
              child: Text(
                '${descController.text.length}/1000',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.slate400,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// STEP 3: BUDGET CARD
// ============================================================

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

class _BudgetCard extends StatelessWidget {
  final int budget;
  final int min;
  final int max;
  final int step;
  final List<int> presets;
  final ValueChanged<int> onChanged;

  const _BudgetCard({
    required this.budget,
    required this.min,
    required this.max,
    required this.step,
    required this.presets,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final komisi = (budget * 0.05).round();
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
                  '3',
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
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                'Komisi platform 5%: ${_formatRp(komisi)}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '(dibayar zasha)',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5),
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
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
              for (final v in presets)
                _DarkChip(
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

class _DarkChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _DarkChip({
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
            color:
                active ? AppColors.gold : Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color:
                  active ? AppColors.gold : Colors.white.withValues(alpha: 0.2),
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
// STEP 4: RINCIAN ITEM (OPSIONAL)
// ============================================================

class _RincianItem {
  final String nama;
  final int qty;
  final int? harga;

  const _RincianItem({required this.nama, required this.qty, this.harga});
}

class _RincianItemCard extends StatelessWidget {
  final List<_RincianItem> items;
  final VoidCallback onTap;

  const _RincianItemCard({required this.items, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasItems = items.isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: hasItems
                  ? AppColors.navy.withValues(alpha: 0.2)
                  : AppColors.slate200,
              style: hasItems ? BorderStyle.solid : BorderStyle.solid,
              width: 1.5,
            ),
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
                    child: const Text(
                      '4',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'RINCIAN ITEM (opsional)',
                    style: TextStyle(
                      color: AppColors.slate600,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.bgWash,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.receipt_long_outlined,
                      color: AppColors.navy,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasItems
                              ? '${items.length} item terisi'
                              : 'Tambah rincian belanja',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Detail belanja seperti nota kasir',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.slate600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppColors.slate400),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RincianItemSheet extends StatefulWidget {
  final List<_RincianItem> initial;

  const _RincianItemSheet({required this.initial});

  @override
  State<_RincianItemSheet> createState() => _RincianItemSheetState();
}

class _RincianItemSheetState extends State<_RincianItemSheet> {
  late final List<_RincianItem> _items;
  final _namaController = TextEditingController();
  final _qtyController = TextEditingController(text: '1');
  final _hargaController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.initial);
  }

  @override
  void dispose() {
    _namaController.dispose();
    _qtyController.dispose();
    _hargaController.dispose();
    super.dispose();
  }

  void _add() {
    final nama = _namaController.text.trim();
    final qty = int.tryParse(_qtyController.text.trim()) ?? 0;
    final harga = int.tryParse(_hargaController.text.trim());
    if (nama.isEmpty || qty <= 0) return;
    setState(() {
      _items.add(_RincianItem(nama: nama, qty: qty, harga: harga));
      _namaController.clear();
      _qtyController.text = '1';
      _hargaController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.only(top: 12, bottom: 16),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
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
                  'Rincian Item',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final it = _items[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${it.qty}× ${it.nama}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.slate800,
                            ),
                          ),
                        ),
                        if (it.harga != null)
                          Text(
                            _formatRp(it.harga!),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.slate600,
                            ),
                          ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: AppColors.danger,
                            size: 20,
                          ),
                          onPressed: () =>
                              setState(() => _items.removeAt(i)),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _namaController,
                      decoration: const InputDecoration(
                        labelText: 'Nama item',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _qtyController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Qty',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _hargaController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Harga (opsional)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _add,
                      icon: const Icon(Icons.add),
                      label: const Text('Tambah'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(_items),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Simpan'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// STEP 5: TIMEOUT PICKER
// ============================================================

class _DurasiPreset {
  final int minutes;
  final String label;

  const _DurasiPreset({required this.minutes, required this.label});
}

class _TimeoutPicker extends StatelessWidget {
  final int minutes;
  final int min;
  final int max;
  final List<_DurasiPreset> presets;
  final ValueChanged<int> onChanged;

  const _TimeoutPicker({
    required this.minutes,
    required this.min,
    required this.max,
    required this.presets,
    required this.onChanged,
  });

  String _displayDurasi(int m) {
    if (m < 60) return '$m menit';
    final h = m ~/ 60;
    final rest = m % 60;
    if (rest == 0) return '$h jam';
    return '$h jam $rest menit';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.bgWash,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.timer_outlined,
                color: AppColors.navy,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'KEDALUWARSA DALAM: ',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.slate600,
                  letterSpacing: 0.6,
                ),
              ),
              Text(
                _displayDurasi(minutes),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: AppColors.navy,
            inactiveTrackColor: AppColors.slate200,
            thumbColor: AppColors.navy,
            overlayColor: AppColors.navy.withValues(alpha: 0.15),
            trackHeight: 4,
          ),
          child: Slider(
            value: minutes.toDouble().clamp(min.toDouble(), max.toDouble()),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: (max - min) ~/ 5,
            onChanged: (v) => onChanged(v.toInt()),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in presets)
              _LightChip(
                label: p.label,
                active: minutes == p.minutes,
                onTap: () => onChanged(p.minutes),
              ),
          ],
        ),
      ],
    );
  }
}

class _LightChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _LightChip({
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
// STEP 6: ALAMAT
// ============================================================

class _SavedAlamat {
  final String label;
  final String full;
  final bool isDefault;

  const _SavedAlamat({
    required this.label,
    required this.full,
    this.isDefault = false,
  });
}

class _AlamatCard extends StatelessWidget {
  final _SavedAlamat? selected;
  final bool useGps;
  final _SavedAlamat dummyAlamat;
  final VoidCallback onGpsTap;
  final ValueChanged<_SavedAlamat> onAlamatTap;

  const _AlamatCard({
    required this.selected,
    required this.useGps,
    required this.dummyAlamat,
    required this.onGpsTap,
    required this.onAlamatTap,
  });

  @override
  Widget build(BuildContext context) {
    return _FormCard(
      step: 6,
      label: 'ALAMAT TUJUAN',
      trailing: GestureDetector(
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Kelola alamat — segera hadir')),
          );
        },
        child: const Text(
          '+ Kelola Alamat',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AlamatOptionTile(
            icon: Icons.my_location,
            iconColor: AppColors.success,
            title: 'Gunakan Lokasi Saat Ini',
            subtitle: 'Otomatis dari GPS HP kamu',
            active: useGps,
            onTap: onGpsTap,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(child: Divider(color: AppColors.slate200)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'ATAU PILIH ALAMAT TERSIMPAN',
                  style: TextStyle(
                    color: AppColors.slate400,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const Expanded(child: Divider(color: AppColors.slate200)),
            ],
          ),
          const SizedBox(height: 10),
          _SavedAlamatTile(
            alamat: dummyAlamat,
            active: selected?.label == dummyAlamat.label,
            onTap: () => onAlamatTap(dummyAlamat),
          ),
          const SizedBox(height: 10),
          const Text(
            'Alamat hanya terlihat Zasha setelah order diambil.',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.slate400,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}

class _AlamatOptionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;

  const _AlamatOptionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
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
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: active ? AppColors.bgWash : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? AppColors.navy : AppColors.slate200,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.slate600,
                      ),
                    ),
                  ],
                ),
              ),
              if (active)
                const Icon(
                  Icons.check_circle,
                  color: AppColors.navy,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavedAlamatTile extends StatelessWidget {
  final _SavedAlamat alamat;
  final bool active;
  final VoidCallback onTap;

  const _SavedAlamatTile({
    required this.alamat,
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
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: active ? AppColors.bgWash : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? AppColors.navy : AppColors.slate200,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.navy.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.home_outlined,
                  color: AppColors.navy,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          alamat.label,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate800,
                          ),
                        ),
                        if (alamat.isDefault) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.gold,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'DEFAULT',
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alamat.full,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.slate600,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              if (active)
                const Icon(
                  Icons.check_circle,
                  color: AppColors.navy,
                  size: 20,
                )
              else
                const Icon(
                  Icons.chevron_right,
                  color: AppColors.slate400,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// STEP 7: PAYMENT METHOD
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
// TRUST NOTICE + SYARAT FOOTER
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
          const Icon(
            Icons.verified_user_outlined,
            color: AppColors.navy,
            size: 20,
          ),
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

class _SyaratFooter extends StatelessWidget {
  const _SyaratFooter();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: RichText(
        textAlign: TextAlign.center,
        text: const TextSpan(
          style: TextStyle(
            fontSize: 11,
            color: AppColors.slate400,
            height: 1.4,
          ),
          children: [
            TextSpan(text: 'Dengan posting kamu setuju '),
            TextSpan(
              text: 'Syarat & Ketentuan',
              style: TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.underline,
              ),
            ),
          ],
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
      decoration: const BoxDecoration(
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
            child: enabled
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Posting Sekarang',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward, size: 18),
                    ],
                  )
                : const Text(
                    'Lengkapi form dulu',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
