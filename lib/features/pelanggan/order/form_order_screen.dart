import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../theme/colors.dart';
import '../dashboard/categories.dart';

// Minimum order (Rp). Module-level supaya bisa dipakai sheet rincian juga.
const int _budgetMinOrder = 10000;

class FormOrderScreen extends StatefulWidget {
  final String? initialKategoriId;

  const FormOrderScreen({super.key, this.initialKategoriId});

  @override
  State<FormOrderScreen> createState() => _FormOrderScreenState();
}

class _FormOrderScreenState extends State<FormOrderScreen> {
  // Step 1: Kategori & Detail
  Category? _selectedCategory;
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  bool _showDesc = false;

  // Step 2: Budget
  int _budgetSlider = 50000;
  final List<_RincianItem> _rincianItems = [];
  // Track which source was last edited: 'slider' or 'rincian'
  String _budgetSource = 'slider';
  // Metode bayar (diakses via icon bank di budget). Default cash, bisa diganti.
  String? _metodeBayar = 'cash';
  String? _metodeBayarLabel = 'Cash / Tunai';

  // Step 3: Batas Waktu
  int _timeoutMinutes = 15;
  bool _showTimeoutChips = true;

  // Step 4: Alamat (default = saved)
  String _alamatMode = 'saved'; // 'saved' atau 'gps'

  static const _budgetMin = _budgetMinOrder;
  static const _budgetMax = 1000000;
  static const _budgetStep = 5000;
  static const _timeoutMin = 5;
  static const _timeoutMax = 240;
  static const _timeoutPresets = [
    _DurasiPreset(minutes: 15, label: '15 menit'),
    _DurasiPreset(minutes: 30, label: '30 menit'),
    _DurasiPreset(minutes: 60, label: '1 jam'),
    _DurasiPreset(minutes: 120, label: '2 jam'),
    _DurasiPreset(minutes: 240, label: '4 jam'),
  ];

  // Dummy saved address
  static const _savedAlamatLabel = 'Rumah';
  static const _savedAlamatDetail =
      'Jl. Soekarno Hatta No. 123, Krajan, Kebomas, Gresik';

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

  // Total rincian (qty × harga jika ada, kalau tidak ada harga skip)
  int get _rincianTotal {
    int total = 0;
    for (final r in _rincianItems) {
      if (r.harga != null) total += r.harga! * r.qty;
    }
    return total;
  }

  // Budget final: nilai terakhir yang diisi
  int get _budgetFinal {
    if (_budgetSource == 'rincian' && _rincianTotal > 0) return _rincianTotal;
    return _budgetSlider;
  }

  bool get _isFormValid {
    // Metode bayar tidak wajib (default 'cash'), hanya bisa diganti via icon bank.
    return _selectedCategory != null &&
        _titleController.text.trim().length >= 4 &&
        _budgetFinal >= _budgetMin &&
        _timeoutMinutes >= _timeoutMin &&
        _alamatMode.isNotEmpty;
  }

  String get _timeoutType => _timeoutMinutes <= 60 ? 'singkat' : 'panjang';

  DateTime get _timeoutAt =>
      DateTime.now().add(Duration(minutes: _timeoutMinutes));

  String get _alamatFinal => _alamatMode == 'gps'
      ? 'GPS:current_location'
      : '$_savedAlamatLabel: $_savedAlamatDetail';

  Map<String, dynamic> get _payload {
    final desc = _descController.text.trim();
    final title = _titleController.text.trim();
    return {
      'kategori': _selectedCategory?.id,
      'deskripsi': desc.isEmpty ? title : '$title\n\n$desc',
      'budget': _budgetFinal,
      'rincian_item': _rincianItems
          .map((r) => {'nama': r.nama, 'qty': r.qty, 'harga': r.harga})
          .toList(),
      'timeout_type': _timeoutType,
      'timeout_at': _timeoutAt.toIso8601String(),
      'alamat': _alamatFinal,
      'metode_bayar': _metodeBayar,
    };
  }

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
        // Kalau ada rincian dengan harga → budget jadi total rincian
        if (_rincianTotal > 0) {
          _budgetSource = 'rincian';
        }
      });
    }
  }

  Future<void> _pickMetodeBayar() async {
    final result = await showModalBottomSheet<_MetodeBayarResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MetodeBayarSheet(selected: _metodeBayar),
    );
    if (result != null) {
      setState(() {
        _metodeBayar = result.value;
        _metodeBayarLabel = result.label;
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
                        // Step 1: Kategori & Detail
                        _FormCard(
                          step: 1,
                          label: 'KATEGORI & DETAIL',
                          child: _KategoriDetailFields(
                            category: _selectedCategory,
                            onPickCategory: _pickCategory,
                            titleController: _titleController,
                            descController: _descController,
                            showDesc: _showDesc,
                            onToggleDesc: () =>
                                setState(() => _showDesc = !_showDesc),
                            onChanged: () => setState(() {}),
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Step 2: Budget (slider + rincian + metode bayar)
                        _BudgetCard(
                          budget: _budgetFinal,
                          sliderValue: _budgetSlider,
                          min: _budgetMin,
                          max: _budgetMax,
                          step: _budgetStep,
                          rincianCount: _rincianItems.length,
                          metodeBayarLabel: _metodeBayarLabel,
                          belowMin: _budgetFinal < _budgetMin,
                          fromRincian: _budgetSource == 'rincian' &&
                              _rincianTotal > 0,
                          onSliderChanged: (v) => setState(() {
                            _budgetSlider = v;
                            _budgetSource = 'slider';
                          }),
                          onAddRincian: _editRincian,
                          onPickMetode: _pickMetodeBayar,
                        ),
                        const SizedBox(height: 14),
                        // Step 3: Batas Waktu (slider + chips only)
                        _FormCard(
                          step: 3,
                          label: 'BATAS WAKTU',
                          trailing: _ChevronToggle(
                            expanded: _showTimeoutChips,
                            onTap: () => setState(
                                () => _showTimeoutChips = !_showTimeoutChips),
                          ),
                          child: _TimeoutPicker(
                            minutes: _timeoutMinutes,
                            min: _timeoutMin,
                            max: _timeoutMax,
                            presets: _timeoutPresets,
                            showChips: _showTimeoutChips,
                            onChanged: (m) =>
                                setState(() => _timeoutMinutes = m),
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Step 4: Alamat (saved kiri + GPS kanan)
                        _FormCard(
                          step: 4,
                          label: 'ALAMAT TUJUAN',
                          trailing: GestureDetector(
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content:
                                      Text('Kelola alamat — segera hadir'),
                                ),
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
                          child: _AlamatPicker(
                            mode: _alamatMode,
                            savedLabel: _savedAlamatLabel,
                            savedDetail: _savedAlamatDetail,
                            onPickSaved: () =>
                                setState(() => _alamatMode = 'saved'),
                            onPickGps: () =>
                                setState(() => _alamatMode = 'gps'),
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
// CHEVRON TOGGLE (reusable)
// ============================================================

class _ChevronToggle extends StatelessWidget {
  final bool expanded;
  final VoidCallback onTap;

  const _ChevronToggle({required this.expanded, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AnimatedRotation(
          turns: expanded ? 0.5 : 0,
          duration: const Duration(milliseconds: 200),
          child: const Icon(
            Icons.expand_more,
            color: AppColors.slate600,
            size: 20,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// STEP 1: KATEGORI + DETAIL (gabungan)
// ============================================================

class _KategoriDetailFields extends StatelessWidget {
  final Category? category;
  final VoidCallback onPickCategory;
  final TextEditingController titleController;
  final TextEditingController descController;
  final bool showDesc;
  final VoidCallback onToggleDesc;
  final VoidCallback onChanged;

  const _KategoriDetailFields({
    required this.category,
    required this.onPickCategory,
    required this.titleController,
    required this.descController,
    required this.showDesc,
    required this.onToggleDesc,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CategoryPickerButton(selected: category, onTap: onPickCategory),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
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
            ),
            const SizedBox(width: 8),
            _PlusButton(
              active: showDesc,
              onTap: onToggleDesc,
              tooltip: showDesc ? 'Tutup deskripsi' : 'Tambah deskripsi',
            ),
          ],
        ),
        const Text(
          'Judul min 4 karakter. Deskripsi opsional.',
          style: TextStyle(fontSize: 10, color: AppColors.slate400),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: showDesc
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      TextField(
                        controller: descController,
                        onChanged: (_) => onChanged(),
                        minLines: 3,
                        maxLines: 8,
                        maxLength: 1000,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.slate800,
                        ),
                        decoration: InputDecoration(
                          hintText:
                              'Detail lengkap: ukuran, warna, merk, patokan, dll (opsional)',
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
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _PlusButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;
  final String? tooltip;

  const _PlusButton({required this.active, required this.onTap, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: active ? AppColors.navy : AppColors.bgWash,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 36,
          height: 36,
          child: AnimatedRotation(
            turns: active ? 0.125 : 0,
            duration: const Duration(milliseconds: 200),
            child: Icon(
              Icons.add,
              color: active ? Colors.white : AppColors.navy,
              size: 20,
            ),
          ),
        ),
      ),
    );
    if (tooltip == null) return btn;
    return Tooltip(message: tooltip!, child: btn);
  }
}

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
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.navy.withValues(alpha: 0.15),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        selected!.emoji,
                        style: const TextStyle(fontSize: 22),
                      ),
                    ),
                    const SizedBox(width: 10),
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
                              fontSize: 11,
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
// STEP 2: BUDGET CARD (slider + rincian + metode bayar)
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
  final int sliderValue;
  final int min;
  final int max;
  final int step;
  final int rincianCount;
  final String? metodeBayarLabel;
  final bool belowMin;
  final bool fromRincian;
  final ValueChanged<int> onSliderChanged;
  final VoidCallback onAddRincian;
  final VoidCallback onPickMetode;

  const _BudgetCard({
    required this.budget,
    required this.sliderValue,
    required this.min,
    required this.max,
    required this.step,
    required this.rincianCount,
    required this.metodeBayarLabel,
    required this.belowMin,
    required this.fromRincian,
    required this.onSliderChanged,
    required this.onAddRincian,
    required this.onPickMetode,
  });

  @override
  Widget build(BuildContext context) {
    final komisi = (budget * 0.05).round();
    // Slider value harus tetap di range — kalau budget dari rincian, slider tampilkan budget final
    final displaySlider = budget.clamp(min, max).toDouble();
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
                  '2',
                  style: TextStyle(
                    color: AppColors.navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'BUDGET KAMU',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              _DarkIconButton(
                icon: Icons.add,
                tooltip: rincianCount > 0
                    ? 'Edit rincian ($rincianCount)'
                    : 'Tambah rincian item',
                badge: rincianCount > 0 ? '$rincianCount' : null,
                onTap: onAddRincian,
              ),
              const SizedBox(width: 8),
              _DarkIconButton(
                icon: Icons.account_balance_outlined,
                tooltip: metodeBayarLabel == null
                    ? 'Pilih metode bayar'
                    : 'Metode: $metodeBayarLabel',
                badge: metodeBayarLabel != null ? '✓' : null,
                onTap: onPickMetode,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _formatRp(budget),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (fromRincian) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: const Text(
                      'dari rincian',
                      style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ],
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
          if (belowMin) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.danger.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Minimal order ${_formatRp(min)}. Naikkan budget atau rincian.',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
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
              value: displaySlider,
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: (max - min) ~/ step,
              onChanged: (v) => onSliderChanged(v.toInt()),
            ),
          ),
          if (metodeBayarLabel != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(
                    Icons.payments_outlined,
                    color: AppColors.gold.withValues(alpha: 0.8),
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Bayar via: $metodeBayarLabel',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DarkIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final String? badge;

  const _DarkIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            SizedBox(
              width: 30,
              height: 30,
              child: Icon(icon, color: Colors.white, size: 18),
            ),
            if (badge != null)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badge!,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (tooltip == null) return btn;
    return Tooltip(message: tooltip!, child: btn);
  }
}

// ============================================================
// RINCIAN ITEM BOTTOM SHEET (opsional, dipanggil dari Budget +)
// ============================================================

class _RincianItem {
  final String nama;
  final int qty;
  final int? harga;

  const _RincianItem({required this.nama, required this.qty, this.harga});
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
  final _namaFocus = FocusNode();
  String? _inputError;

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
    _namaFocus.dispose();
    super.dispose();
  }

  int get _total {
    int total = 0;
    for (final r in _items) {
      if (r.harga != null) total += r.harga! * r.qty;
    }
    return total;
  }

  void _add() {
    final nama = _namaController.text.trim();
    final qtyText = _qtyController.text.trim();
    final qty = int.tryParse(qtyText) ?? 0;
    final harga = int.tryParse(_hargaController.text.trim());
    if (nama.isEmpty) {
      setState(() => _inputError = 'Isi nama item dulu');
      _namaFocus.requestFocus();
      return;
    }
    if (qty <= 0) {
      setState(() => _inputError = 'Qty minimal 1');
      return;
    }
    setState(() {
      _items.add(_RincianItem(nama: nama, qty: qty, harga: harga));
      _inputError = null;
      _namaController.clear();
      _qtyController.text = '1';
      _hargaController.clear();
    });
    // Pastikan focus balik ke nama supaya bisa langsung ngetik item berikutnya
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _namaFocus.requestFocus();
    });
  }

  void _remove(int i) {
    setState(() => _items.removeAt(i));
  }

  // Auto-commit input yang masih nyangkut di TextField sebelum tutup sheet.
  // Aturan:
  //  - Kalau nama & harga & qty kosong semua → skip (gak commit)
  //  - Kalau salah satu terisi → commit dengan default sensible:
  //      nama kosong → 'Item ${_items.length + 1}'
  //      qty kosong/0 → 1
  //      harga kosong → null
  void _commitPendingAndClose() {
    final nama = _namaController.text.trim();
    final qtyText = _qtyController.text.trim();
    final hargaText = _hargaController.text.trim();
    final harga = int.tryParse(hargaText);
    final qtyParsed = int.tryParse(qtyText) ?? 0;

    // Cek apakah ada input "berarti" yang nyangkut
    final hasName = nama.isNotEmpty;
    final hasHarga = harga != null && harga > 0;
    // qty default '1' setelah _add() — anggap ada input qty kalau text bukan '1' dan bukan kosong
    final hasCustomQty = qtyText.isNotEmpty && qtyText != '1' && qtyParsed > 0;

    if (hasName || hasHarga || hasCustomQty) {
      final finalNama = nama.isEmpty ? 'Item ${_items.length + 1}' : nama;
      final finalQty = qtyParsed > 0 ? qtyParsed : 1;
      _items.add(_RincianItem(nama: finalNama, qty: finalQty, harga: harga));
    }
    Navigator.of(context).pop(_items);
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _items.isEmpty
                          ? 'Rincian Item (opsional)'
                          : 'Rincian Item (${_items.length})',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                  ),
                  if (_total > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _total < _budgetMinOrder
                            ? AppColors.danger.withValues(alpha: 0.15)
                            : AppColors.gold.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text(
                        'Total: ${_formatRp(_total)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _total < _budgetMinOrder
                              ? AppColors.danger
                              : AppColors.navy,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (_total > 0 && _total < _budgetMinOrder)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.danger,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Total ${_formatRp(_total)} di bawah minimum order ${_formatRp(_budgetMinOrder)}.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Belum ada item. Tambah item satu per satu di bawah.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.slate400,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      )
                    else
                      for (int i = 0; i < _items.length; i++)
                        _RincianRow(
                          key: ValueKey('rincian_$i'),
                          index: i,
                          item: _items[i],
                          onDelete: () => _remove(i),
                        ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _namaController,
                      focusNode: _namaFocus,
                      textInputAction: TextInputAction.next,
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
                      textInputAction: TextInputAction.next,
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
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _add(),
                      decoration: const InputDecoration(
                        labelText: 'Harga',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_inputError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _inputError!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _add,
                      icon: const Icon(Icons.add),
                      label: const Text('Tambah item'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.navy,
                        side: const BorderSide(color: AppColors.navy),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _commitPendingAndClose,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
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

class _RincianRow extends StatelessWidget {
  final int index;
  final _RincianItem item;
  final VoidCallback onDelete;

  const _RincianRow({
    super.key,
    required this.index,
    required this.item,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final sub = item.harga != null ? item.harga! * item.qty : 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: AppColors.bgWash,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Text(
              '${index + 1}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.qty}× ${item.nama}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate800,
                  ),
                ),
                if (item.harga != null)
                  Text(
                    '${_formatRp(item.harga!)} × ${item.qty} = ${_formatRp(sub)}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.slate600,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.delete_outline,
              color: AppColors.danger,
              size: 20,
            ),
            onPressed: onDelete,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

// ============================================================
// METODE BAYAR BOTTOM SHEET (dipanggil dari icon bank di Budget)
// ============================================================

class _MetodeBayarResult {
  final String value;
  final String label;
  const _MetodeBayarResult({required this.value, required this.label});
}

class _MetodeBayarGroup {
  final String title;
  final List<_MetodeBayarOption> options;
  const _MetodeBayarGroup({required this.title, required this.options});
}

class _MetodeBayarOption {
  final String value;
  final String label;
  const _MetodeBayarOption({required this.value, required this.label});
}

const _metodeBayarGroups = [
  _MetodeBayarGroup(
    title: 'Tunai',
    options: [
      _MetodeBayarOption(value: 'cash', label: 'Cash / Tunai'),
    ],
  ),
  _MetodeBayarGroup(
    title: 'Transfer Bank',
    options: [
      _MetodeBayarOption(value: 'transfer_bri', label: 'BRI'),
      _MetodeBayarOption(value: 'transfer_bca', label: 'BCA'),
      _MetodeBayarOption(value: 'transfer_bni', label: 'BNI'),
      _MetodeBayarOption(value: 'transfer_mandiri', label: 'Mandiri'),
    ],
  ),
  _MetodeBayarGroup(
    title: 'E-Money',
    options: [
      _MetodeBayarOption(value: 'dana', label: 'DANA'),
      _MetodeBayarOption(value: 'shopeepay', label: 'ShopeePay'),
      _MetodeBayarOption(value: 'seabank', label: 'SeaBank'),
    ],
  ),
];

class _MetodeBayarSheet extends StatefulWidget {
  final String? selected;

  const _MetodeBayarSheet({required this.selected});

  @override
  State<_MetodeBayarSheet> createState() => _MetodeBayarSheetState();
}

class _MetodeBayarSheetState extends State<_MetodeBayarSheet> {
  String? _picked;
  String? _otherGroup; // 'bank' atau 'emoney'
  final _otherController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _picked = widget.selected;
  }

  @override
  void dispose() {
    _otherController.dispose();
    super.dispose();
  }

  void _select(String value) {
    setState(() {
      _picked = value;
      _otherGroup = null;
      _otherController.clear();
    });
  }

  void _selectOther(String group) {
    setState(() {
      _otherGroup = group;
      _picked = null;
    });
  }

  void _confirm() {
    if (_otherGroup != null) {
      final t = _otherController.text.trim();
      if (t.isEmpty) return;
      final value = '${_otherGroup}_other_${t.toLowerCase().replaceAll(' ', '_')}';
      final label = _otherGroup == 'bank' ? 'Transfer $t' : t;
      Navigator.of(context).pop(_MetodeBayarResult(value: value, label: label));
      return;
    }
    if (_picked == null) return;
    // Cari label dari _picked
    for (final g in _metodeBayarGroups) {
      for (final o in g.options) {
        if (o.value == _picked) {
          final lbl = g.title == 'Transfer Bank' ? 'Transfer ${o.label}' : o.label;
          Navigator.of(context).pop(_MetodeBayarResult(
            value: o.value,
            label: lbl,
          ));
          return;
        }
      }
    }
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.slate200,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Metode Pembayaran',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate800,
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Info untuk Zasha — bayar langsung setelah selesai',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.slate600,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int g = 0; g < _metodeBayarGroups.length; g++) ...[
                      if (g > 0) const SizedBox(height: 14),
                      Text(
                        _metodeBayarGroups[g].title,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate600,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final o in _metodeBayarGroups[g].options)
                            _MetodeChip(
                              label: o.label,
                              active: _picked == o.value,
                              onTap: () => _select(o.value),
                            ),
                          if (_metodeBayarGroups[g].title == 'Transfer Bank')
                            _MetodeChip(
                              label: 'Other',
                              icon: Icons.edit_outlined,
                              active: _otherGroup == 'bank',
                              onTap: () => _selectOther('bank'),
                            ),
                          if (_metodeBayarGroups[g].title == 'E-Money')
                            _MetodeChip(
                              label: 'Other',
                              icon: Icons.edit_outlined,
                              active: _otherGroup == 'emoney',
                              onTap: () => _selectOther('emoney'),
                            ),
                        ],
                      ),
                    ],
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      child: _otherGroup != null
                          ? Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: TextField(
                                controller: _otherController,
                                autofocus: true,
                                decoration: InputDecoration(
                                  labelText: _otherGroup == 'bank'
                                      ? 'Nama bank (cth: Permata)'
                                      : 'Nama e-money (cth: OVO)',
                                  isDense: true,
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed:
                      (_picked == null && _otherGroup == null) ? null : _confirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.slate200,
                    disabledForegroundColor: AppColors.slate400,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Pilih',
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetodeChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool active;
  final VoidCallback onTap;

  const _MetodeChip({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: active ? AppColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: active ? AppColors.navy : AppColors.slate200,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: active ? Colors.white : AppColors.slate600,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : AppColors.slate800,
                ),
              ),
              if (active) ...[
                const SizedBox(width: 6),
                const Icon(Icons.check_circle, size: 14, color: AppColors.gold),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// STEP 3: TIMEOUT PICKER (slider + chips collapsible)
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
  final bool showChips;
  final ValueChanged<int> onChanged;

  const _TimeoutPicker({
    required this.minutes,
    required this.min,
    required this.max,
    required this.presets,
    required this.showChips,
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
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: showChips
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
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
                )
              : const SizedBox.shrink(),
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
// STEP 4: ALAMAT (saved kiri + GPS kanan, GPS pulse)
// ============================================================

class _AlamatPicker extends StatelessWidget {
  final String mode; // 'saved' | 'gps'
  final String savedLabel;
  final String savedDetail;
  final VoidCallback onPickSaved;
  final VoidCallback onPickGps;

  const _AlamatPicker({
    required this.mode,
    required this.savedLabel,
    required this.savedDetail,
    required this.onPickSaved,
    required this.onPickGps,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 3,
                child: _SavedAlamatCard(
                  label: savedLabel,
                  detail: savedDetail,
                  active: mode == 'saved',
                  onTap: onPickSaved,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: _GpsAlamatCard(
                  active: mode == 'gps',
                  onTap: onPickGps,
                ),
              ),
            ],
          ),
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
    );
  }
}

class _SavedAlamatCard extends StatelessWidget {
  final String label;
  final String detail;
  final bool active;
  final VoidCallback onTap;

  const _SavedAlamatCard({
    required this.label,
    required this.detail,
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.navy.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.home_outlined,
                      size: 16,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (active)
                    const Icon(
                      Icons.check_circle,
                      color: AppColors.navy,
                      size: 18,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                detail,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.slate600,
                  height: 1.3,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GpsAlamatCard extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;

  const _GpsAlamatCard({required this.active, required this.onTap});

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
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const _PulseGpsIcon(),
              const SizedBox(height: 8),
              const Text(
                'Lokasi Saat Ini',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate800,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 2),
              Text(
                'Dari GPS HP',
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.slate600.withValues(alpha: 0.8),
                ),
                textAlign: TextAlign.center,
              ),
              if (active)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(
                    Icons.check_circle,
                    color: AppColors.navy,
                    size: 16,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PulseGpsIcon extends StatefulWidget {
  const _PulseGpsIcon();

  @override
  State<_PulseGpsIcon> createState() => _PulseGpsIconState();
}

class _PulseGpsIconState extends State<_PulseGpsIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _ctrl,
            builder: (_, _) {
              final t = _ctrl.value;
              final size = 28 + (16 * t);
              final opacity = (1.0 - t) * 0.5;
              return Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.info.withValues(alpha: opacity),
                ),
              );
            },
          ),
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.info,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.info.withValues(alpha: 0.4),
                  blurRadius: 6,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.my_location,
              color: Colors.white,
              size: 16,
            ),
          ),
        ],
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
