// Form order — konsep bidding ala inDrive.
// User set budget + alamat, lalu tap "Cari Mitra" untuk masuk ke bidding screen
// (radar pulse → offer cards dari mitra).
//
// Logic backend (payload + Riverpod) dipertahankan. Layout di-redesign.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../theme/colors.dart';
import '../akun/profile_provider.dart';
import '../dashboard/categories.dart';

class _TabelRow {
  _TabelRow()
      : keteranganCtrl = TextEditingController(),
        nominalCtrl = TextEditingController();

  final TextEditingController keteranganCtrl;
  final TextEditingController nominalCtrl;
  int nominal = 0;

  void dispose() {
    keteranganCtrl.dispose();
    nominalCtrl.dispose();
  }
}

class _ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    final formatted = int.parse(digits).toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]}.',
        );
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class FormOrderScreen extends ConsumerStatefulWidget {
  final String? initialKategoriId;

  const FormOrderScreen({super.key, this.initialKategoriId});

  @override
  ConsumerState<FormOrderScreen> createState() => _FormOrderScreenState();
}

class _FormOrderScreenState extends ConsumerState<FormOrderScreen> {
  static const int _budgetMin = 15000;
  static const int _budgetStep = 5000;
  static const int _budgetMax = 1000000;

  Category? _selectedCategory;
  final _descController = TextEditingController();

  // Mode catatan: false = teks bebas, true = tabel keterangan + nominal
  bool _useTabel = false;
  final List<_TabelRow> _tabelRows = <_TabelRow>[];

  int _budget = _budgetMin;
  String _alamatMode = 'saved'; // 'saved' | 'gps'
  final String _metodeBayar = 'cash';

  int get _totalTabel => _tabelRows.fold(0, (s, r) => s + r.nominal);

  SavedAlamat? get _savedAlamat {
    final list = ref.read(profileProvider).alamatList;
    if (list.isEmpty) return null;
    return list.firstWhere(
      (a) => a.isDefault,
      orElse: () => list.first,
    );
  }

  String get _savedAlamatLabel => _savedAlamat?.label ?? 'Belum ada';
  String get _savedAlamatDetail =>
      _savedAlamat?.detail ?? 'Tambahkan alamat dulu di menu Akun';

  @override
  void initState() {
    super.initState();
    _tabelRows.add(_TabelRow());
    if (widget.initialKategoriId != null) {
      _selectedCategory = kCategories.firstWhere(
        (c) => c.id == widget.initialKategoriId,
        orElse: () => kCategories.first,
      );
    } else {
      _selectedCategory = kCategories[1]; // default Antar Makanan
    }
  }

  @override
  void dispose() {
    _descController.dispose();
    for (final r in _tabelRows) {
      r.dispose();
    }
    super.dispose();
  }

  bool get _isFormValid =>
      _selectedCategory != null && _budget >= _budgetMin;

  String get _alamatLabel => _alamatMode == 'gps'
      ? 'Lokasi saat ini (GPS)'
      : '$_savedAlamatLabel — $_savedAlamatDetail';

  Map<String, dynamic> get _payload => {
        'kategori': _selectedCategory?.id,
        'deskripsi': _descController.text.trim(),
        'budget': _budget,
        'timeout_type': 'singkat',
        'alamat': _alamatLabel,
        'metode_bayar': _metodeBayar,
      };

  void _onPlus() {
    if (_budget < _budgetMax) {
      setState(() => _budget += _budgetStep);
    }
  }

  void _onMinus() {
    if (_budget > _budgetMin) {
      setState(() => _budget -= _budgetStep);
    }
  }

  void _onChip(int v) {
    final next = _budget + v;
    setState(() => _budget = next > _budgetMax ? _budgetMax : next);
  }

  Future<void> _pickCategory() async {
    final picked = await showModalBottomSheet<Category>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategorySheet(selected: _selectedCategory),
    );
    if (picked != null) {
      setState(() => _selectedCategory = picked);
    }
  }

  void _cariMitra() {
    if (!_isFormValid) return;
    debugPrint('Order payload: $_payload');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _BiddingScreen(
          kategori: _selectedCategory!,
          budget: _budget,
          alamatLabel: _alamatLabel,
          step: _budgetStep,
          minimum: _budgetMin,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cat = _selectedCategory!;
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 140),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                Transform.translate(
                  offset: const Offset(0, -28),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        _buildKategoriCard(cat),
                        const SizedBox(height: 14),
                        _buildAlamatCard(),
                        const SizedBox(height: 14),
                        _buildBudgetCard(),
                        const SizedBox(height: 14),
                        _buildDeskripsiCard(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _buildCtaBar(),
          ),
        ],
      ),
    );
  }

  // ── Header navy ─────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.only(top: 52, left: 16, right: 16, bottom: 60),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark, AppColors.navyDeepest],
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => context.go('/home'),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Buat Pesanan',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Atur tawaranmu ala inDrive',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Card: Kategori ──────────────────────────────────────────────────────
  Widget _buildKategoriCard(Category cat) {
    return _card(
      onTap: _pickCategory,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6DA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(cat.emoji, style: const TextStyle(fontSize: 26)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'KATEGORI',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  cat.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1A2240),
                  ),
                ),
                Text(
                  cat.desc,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF4B5680),
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Color(0xFF8892B0)),
        ],
      ),
    );
  }

  // ── Card: Alamat ────────────────────────────────────────────────────────
  Widget _buildAlamatCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'ALAMAT TUJUAN',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF8892B0),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _alamatOption(
                  selected: _alamatMode == 'saved',
                  icon: Icons.location_on_outlined,
                  title: 'Alamat tersimpan',
                  subtitle: _savedAlamatLabel,
                  onTap: () => setState(() => _alamatMode = 'saved'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _alamatOption(
                  selected: _alamatMode == 'gps',
                  icon: Icons.gps_fixed,
                  title: 'Lokasi saat ini',
                  subtitle: 'GPS aktif',
                  onTap: () => setState(() => _alamatMode = 'gps'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _alamatOption({
    required bool selected,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppColors.navy : Colors.white,
          border: Border.all(
            color: selected ? AppColors.navy : AppColors.slate200,
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? AppColors.gold : AppColors.navy,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF1A2240),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: selected
                    ? Colors.white.withValues(alpha: 0.75)
                    : const Color(0xFF8892B0),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Card: Budget (besar, ala inDrive) ───────────────────────────────────
  Widget _buildBudgetCard() {
    final atMin = _budget <= _budgetMin;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.gold,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'HARGA TAWARANMU',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _circleBtn(
                icon: Icons.remove,
                gold: false,
                enabled: !atMin,
                onTap: _onMinus,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _formatRp(_budget),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Min. ${_formatRp(_budgetMin)} · step ${_formatRp(_budgetStep)}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              _circleBtn(
                icon: Icons.add,
                gold: true,
                enabled: true,
                onTap: _onPlus,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              _quickChip(5000),
              _quickChip(10000),
              _quickChip(25000),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quickChip(int v) {
    return GestureDetector(
      onTap: () => _onChip(v),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '+ Rp ${v ~/ 1000}k',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _circleBtn({
    required IconData icon,
    required bool gold,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: gold
          ? AppColors.gold
          : Colors.white.withValues(alpha: enabled ? 0.18 : 0.08),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? onTap : null,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: gold
                ? null
                : Border.all(
                    color: Colors.white.withValues(alpha: enabled ? 0.25 : 0),
                  ),
          ),
          child: Icon(
            icon,
            color: gold
                ? AppColors.navyDark
                : Colors.white.withValues(alpha: enabled ? 1 : 0.3),
            size: 22,
          ),
        ),
      ),
    );
  }

  // ── Card: Deskripsi (opsional) ──────────────────────────────────────────
  Widget _buildDeskripsiCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'CATATAN UNTUK MITRA (opsional)',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              _modeToggle(),
            ],
          ),
          const SizedBox(height: 10),
          if (_useTabel) _buildTabel() else _buildCatatan(),
        ],
      ),
    );
  }

  Widget _modeToggle() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgWash,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _modeTab(label: 'Catatan', active: !_useTabel, onTap: () {
            setState(() => _useTabel = false);
          }),
          _modeTab(label: 'Tabel', active: _useTabel, onTap: () {
            setState(() => _useTabel = true);
          }),
        ],
      ),
    );
  }

  Widget _modeTab({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: active
                ? const Color(0xFF1A2240)
                : const Color(0xFF8892B0),
          ),
        ),
      ),
    );
  }

  Widget _buildCatatan() {
    return TextField(
      controller: _descController,
      maxLines: 3,
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 13, color: Color(0xFF1A2240)),
      decoration: InputDecoration(
        hintText: 'Mis. "Ayam geprek level 3, es teh, bungkus 2"',
        hintStyle: const TextStyle(
          fontSize: 13,
          color: Color(0xFF8892B0),
        ),
        filled: true,
        fillColor: AppColors.bgWash,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.all(12),
      ),
    );
  }

  Widget _buildTabel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header kolom
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  'KETERANGAN',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  'NOMINAL',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF8892B0),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              SizedBox(width: 30),
            ],
          ),
        ),
        // Rows
        ...List.generate(_tabelRows.length, _buildTabelRow),
        const SizedBox(height: 8),
        // Tombol tambah baris
        OutlinedButton.icon(
          onPressed: () => setState(() => _tabelRows.add(_TabelRow())),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Tambah baris'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.navy,
            side: BorderSide(color: AppColors.navy.withValues(alpha: 0.3)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10),
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        // Total perkiraan
        if (_totalTabel > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.bgWash,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Text(
                    'TOTAL PERKIRAAN',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF4B5680),
                      letterSpacing: 0.4,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _formatRp(_totalTabel),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTabelRow(int i) {
    final row = _tabelRows[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: TextField(
              controller: row.keteranganCtrl,
              style: const TextStyle(fontSize: 12, color: Color(0xFF1A2240)),
              decoration: _denseInput(
                hint: i == 0 ? 'Mis. Nasi padang' : 'Item lain',
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: row.nominalCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                _ThousandsFormatter(),
              ],
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1A2240),
              ),
              decoration: _denseInput(hint: '0', prefix: 'Rp '),
              onChanged: (v) {
                final n = int.tryParse(v.replaceAll('.', '')) ?? 0;
                setState(() => row.nominal = n);
              },
            ),
          ),
          SizedBox(
            width: 30,
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: Icon(
                Icons.close,
                size: 18,
                color: _tabelRows.length > 1
                    ? AppColors.danger
                    : AppColors.slate200,
              ),
              onPressed: _tabelRows.length > 1
                  ? () => setState(() {
                        _tabelRows.removeAt(i).dispose();
                      })
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _denseInput({String? hint, String? prefix}) {
    return InputDecoration(
      hintText: hint,
      prefixText: prefix,
      isDense: true,
      filled: true,
      fillColor: AppColors.bgWash,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF8892B0)),
      prefixStyle: const TextStyle(
        fontSize: 11,
        color: Color(0xFF8892B0),
        fontWeight: FontWeight.w700,
      ),
    );
  }

  // ── Bottom CTA bar ──────────────────────────────────────────────────────
  Widget _buildCtaBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      decoration: BoxDecoration(
        color: AppColors.bgWash,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _isFormValid ? _cariMitra : null,
            icon: const Icon(Icons.search, size: 22),
            label: const Text(
              'Cari Mitra',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navyDark,
              disabledBackgroundColor: AppColors.slate200,
              disabledForegroundColor: AppColors.slate400,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 6,
              shadowColor: AppColors.gold.withValues(alpha: 0.5),
            ),
          ),
        ),
      ),
    );
  }

  // ── White card helper ───────────────────────────────────────────────────
  Widget _card({required Widget child, VoidCallback? onTap}) {
    final container = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.slate200),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return container;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: container,
      ),
    );
  }
}

String _formatRp(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return 'Rp ${buf.toString()}';
}

// ════════════════════════════════════════════════════════════════════════
// CATEGORY PICKER SHEET
// ════════════════════════════════════════════════════════════════════════
class _CategorySheet extends StatelessWidget {
  final Category? selected;
  const _CategorySheet({required this.selected});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, controller) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.slate200,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Pilih Kategori',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1A2240),
                  ),
                ),
              ),
            ),
            Expanded(
              child: GridView.builder(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 0.9,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: kCategories.length,
                itemBuilder: (_, i) {
                  final c = kCategories[i];
                  final isSel = selected?.id == c.id;
                  return GestureDetector(
                    onTap: () => Navigator.pop(context, c),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSel ? AppColors.navy : Colors.white,
                        border: Border.all(
                          color: isSel ? AppColors.navy : AppColors.slate200,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(c.emoji,
                              style: const TextStyle(fontSize: 28)),
                          const SizedBox(height: 6),
                          Text(
                            c.name,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isSel
                                  ? Colors.white
                                  : const Color(0xFF1A2240),
                            ),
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
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════
// BIDDING SCREEN (radar pulse + offer cards from mitra)
// ════════════════════════════════════════════════════════════════════════
class _BiddingScreen extends StatefulWidget {
  final Category kategori;
  final int budget;
  final String alamatLabel;
  final int step;
  final int minimum;

  const _BiddingScreen({
    required this.kategori,
    required this.budget,
    required this.alamatLabel,
    required this.step,
    required this.minimum,
  });

  @override
  State<_BiddingScreen> createState() => _BiddingScreenState();
}

class _BiddingScreenState extends State<_BiddingScreen> {
  late int _currentBid = widget.budget;
  final List<_Offer> _offers = [];
  bool _matched = false;
  _Offer? _matchedOffer;

  static final _pool = <_Offer>[
    _Offer(
      id: 'andi',
      nama: 'Andi Pratama',
      rating: 4.9,
      trips: 1240,
      kendaraan: 'Honda Beat 2022',
      plat: 'P 4271 KZ',
      warna: Color(0xFF1F8A5B),
      eta: 4,
      jarak: 1.2,
      deltaHarga: 0,
    ),
    _Offer(
      id: 'siti',
      nama: 'Siti Rahmawati',
      rating: 4.7,
      trips: 580,
      kendaraan: 'Yamaha Mio M3',
      plat: 'P 5614 PQ',
      warna: Color(0xFFD45D9C),
      eta: 7,
      jarak: 2.0,
      deltaHarga: 5000,
    ),
    _Offer(
      id: 'joko',
      nama: 'Joko Susanto',
      rating: 4.8,
      trips: 920,
      kendaraan: 'Honda Vario 125',
      plat: 'P 8132 ST',
      warna: Color(0xFF2A6FDB),
      eta: 9,
      jarak: 2.6,
      deltaHarga: 0,
    ),
  ];

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < _pool.length; i++) {
      Future.delayed(Duration(milliseconds: 1800 + i * 1500), () {
        if (mounted) {
          setState(() => _offers.add(_pool[i]));
        }
      });
    }
  }

  void _onPlus() => setState(() => _currentBid += widget.step);
  void _onMinus() {
    if (_currentBid > widget.minimum) {
      setState(() => _currentBid -= widget.step);
    }
  }

  void _onAccept(_Offer o) {
    setState(() {
      _matched = true;
      _matchedOffer = o;
    });
  }

  void _onReject(_Offer o) {
    setState(() => _offers.removeWhere((x) => x.id == o.id));
  }

  @override
  Widget build(BuildContext context) {
    if (_matched && _matchedOffer != null) {
      return _MatchedScreen(
        mitra: _matchedOffer!,
        hargaDeal: _matchedOffer!.hargaWithBid(_currentBid),
        onClose: () => Navigator.of(context).pop(),
      );
    }

    final sorted = [..._offers]
      ..sort((a, b) =>
          a.hargaWithBid(_currentBid).compareTo(b.hargaWithBid(_currentBid)));

    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: _offers.isEmpty
                  ? _buildSearching()
                  : _buildOffers(sorted),
            ),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 52, 16, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back,
                  color: Colors.white, size: 20),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _offers.isEmpty
                      ? 'Mencari mitra…'
                      : '${_offers.length} mitra menawarkan',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${widget.kategori.emoji} ${widget.kategori.name}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearching() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      child: Column(
        children: [
          const _RadarPulse(),
          const SizedBox(height: 20),
          const Text(
            'Menyebar ke mitra terdekat…',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1A2240),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Mitra sedang melihat tawaranmu sebesar ${_formatRp(_currentBid)}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF4B5680),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOffers(List<_Offer> sorted) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: sorted
            .map((o) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _OfferCard(
                    offer: o,
                    customerBid: _currentBid,
                    onAccept: () => _onAccept(o),
                    onReject: () => _onReject(o),
                  ),
                ))
            .toList(growable: false),
      ),
    );
  }

  Widget _buildBottomBar() {
    final atMin = _currentBid <= widget.minimum;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      color: AppColors.bgWash,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.navy, AppColors.navyDark],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.25),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _bottomCircleBtn(
                    icon: Icons.remove,
                    gold: false,
                    enabled: !atMin,
                    onTap: _onMinus,
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        const Text(
                          'TAWARANMU SEKARANG',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Colors.white70,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatRp(_currentBid),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _bottomCircleBtn(
                    icon: Icons.add,
                    gold: true,
                    enabled: true,
                    onTap: _onPlus,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Batalkan pencarian',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF4B5680),
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomCircleBtn({
    required IconData icon,
    required bool gold,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: gold
          ? AppColors.gold
          : Colors.white.withValues(alpha: enabled ? 0.18 : 0.08),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? onTap : null,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: gold
                ? null
                : Border.all(
                    color: Colors.white.withValues(alpha: enabled ? 0.25 : 0),
                  ),
          ),
          child: Icon(
            icon,
            color: gold
                ? AppColors.navyDark
                : Colors.white.withValues(alpha: enabled ? 1 : 0.3),
            size: 18,
          ),
        ),
      ),
    );
  }
}

// ── Offer model ─────────────────────────────────────────────────────────
class _Offer {
  final String id;
  final String nama;
  final double rating;
  final int trips;
  final String kendaraan;
  final String plat;
  final Color warna;
  final int eta;
  final double jarak;
  final int deltaHarga;

  const _Offer({
    required this.id,
    required this.nama,
    required this.rating,
    required this.trips,
    required this.kendaraan,
    required this.plat,
    required this.warna,
    required this.eta,
    required this.jarak,
    required this.deltaHarga,
  });

  int hargaWithBid(int bid) => bid + deltaHarga;
}

// ── Offer card ──────────────────────────────────────────────────────────
class _OfferCard extends StatelessWidget {
  final _Offer offer;
  final int customerBid;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _OfferCard({
    required this.offer,
    required this.customerBid,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final harga = offer.hargaWithBid(customerBid);
    final sama = offer.deltaHarga == 0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.slate200),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            blurRadius: 14,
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
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [offer.warna, offer.warna.withValues(alpha: 0.85)],
                  ),
                ),
                child: Center(
                  child: Text(
                    offer.nama[0].toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            offer.nama,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1A2240),
                            ),
                          ),
                        ),
                        Text(
                          '${offer.trips} trip',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF8892B0),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.star,
                            size: 12, color: Color(0xFFD9A400)),
                        const SizedBox(width: 2),
                        Text(
                          offer.rating.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFD9A400),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            offer.kendaraan,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF4B5680),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.access_time,
                            size: 12, color: Color(0xFF8892B0)),
                        const SizedBox(width: 3),
                        Text(
                          '${offer.eta} mnt',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF8892B0),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(Icons.route,
                            size: 12, color: Color(0xFF8892B0)),
                        const SizedBox(width: 3),
                        Text(
                          '${offer.jarak.toStringAsFixed(1).replaceAll(".", ",")} km',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF8892B0),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: sama
                  ? const Color(0xFFEAFBF1)
                  : const Color(0xFFFFF8E2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        sama
                            ? 'SAMA DENGAN TAWARANMU'
                            : '+ ${_formatRp(offer.deltaHarga)} DARI TAWARANMU',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: sama
                              ? AppColors.success
                              : const Color(0xFFA07700),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _formatRp(harga),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1A2240),
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF4B5680),
                    side: const BorderSide(color: AppColors.slate200),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Tolak'),
                ),
                const SizedBox(width: 6),
                ElevatedButton(
                  onPressed: onAccept,
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        sama ? AppColors.gold : AppColors.navy,
                    foregroundColor:
                        sama ? AppColors.navyDark : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: const Text('Terima'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Matched screen ──────────────────────────────────────────────────────
class _MatchedScreen extends StatelessWidget {
  final _Offer mitra;
  final int hargaDeal;
  final VoidCallback onClose;

  const _MatchedScreen({
    required this.mitra,
    required this.hargaDeal,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.navy, AppColors.navyDark],
              ),
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(28),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(24, 64, 24, 32),
            child: Center(
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppColors.gold,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.gold.withValues(alpha: 0.4),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.check,
                      size: 36,
                      color: AppColors.navyDark,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Mitra ditemukan!',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Mitra sedang menuju ke kamu',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: AppColors.slate200),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              mitra.warna,
                              mitra.warna.withValues(alpha: 0.85),
                            ],
                          ),
                        ),
                        child: Center(
                          child: Text(
                            mitra.nama[0].toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 22,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              mitra.nama,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF1A2240),
                              ),
                            ),
                            Row(
                              children: [
                                const Icon(Icons.star,
                                    size: 12, color: Color(0xFFD9A400)),
                                const SizedBox(width: 2),
                                Text(
                                  '${mitra.rating.toStringAsFixed(1)} · ${mitra.trips} trip',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF4B5680),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${mitra.kendaraan} · ${mitra.plat}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF4B5680),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.bgWash,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'HARGA DEAL',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF8892B0),
                                  letterSpacing: 0.4,
                                ),
                              ),
                              Text(
                                _formatRp(hargaDeal),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'SAMPAI',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF8892B0),
                                letterSpacing: 0.4,
                              ),
                            ),
                            Text(
                              '± ${mitra.eta} menit',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1A2240),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {},
                          icon: const Icon(Icons.chat_bubble_outline,
                              size: 16),
                          label: const Text('Chat'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.navy,
                            backgroundColor: AppColors.bgWash,
                            side: const BorderSide(color: AppColors.slate200),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {},
                          icon: const Icon(Icons.call, size: 16),
                          label: const Text('Telepon'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.navy,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onClose,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: BorderSide(
                    color: AppColors.danger.withValues(alpha: 0.3),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Selesai',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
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

// ── Radar pulse animation ───────────────────────────────────────────────
class _RadarPulse extends StatefulWidget {
  const _RadarPulse();
  @override
  State<_RadarPulse> createState() => _RadarPulseState();
}

class _RadarPulseState extends State<_RadarPulse>
    with TickerProviderStateMixin {
  late final List<AnimationController> _ctrls;

  @override
  void initState() {
    super.initState();
    _ctrls = List.generate(
      3,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(seconds: 2),
      ),
    );
    for (var i = 0; i < 3; i++) {
      Future.delayed(Duration(milliseconds: i * 600), () {
        if (mounted) _ctrls[i].repeat();
      });
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      height: 120,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ..._ctrls.map(
            (c) => AnimatedBuilder(
              animation: c,
              builder: (ctx, child) => Opacity(
                opacity: (1 - c.value) * 0.45,
                child: Transform.scale(
                  scale: 0.5 + c.value * 1.4,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border:
                          Border.all(color: AppColors.navy, width: 2),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.navy, AppColors.navyDark],
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.35),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(Icons.radar,
                color: AppColors.gold, size: 24),
          ),
        ],
      ),
    );
  }
}
