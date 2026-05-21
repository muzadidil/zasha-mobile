import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';

enum LaporKind { abuse, bug }

class LaporFormScreen extends StatefulWidget {
  final LaporKind kind;

  const LaporFormScreen({super.key, required this.kind});

  @override
  State<LaporFormScreen> createState() => _LaporFormScreenState();
}

class _LaporFormScreenState extends State<LaporFormScreen> {
  String? _category;
  final _descController = TextEditingController();
  final _orderIdController = TextEditingController();
  bool _submitting = false;

  static const _abuseCategories = [
    'Penipuan',
    'Pelecehan / Tidak sopan',
    'Konten ilegal',
    'Spam',
    'Lainnya',
  ];

  static const _bugCategories = [
    'Aplikasi crash',
    'Tombol tidak respon',
    'Tampilan rusak',
    'Notifikasi tidak masuk',
    'Lainnya',
  ];

  bool get _isAbuse => widget.kind == LaporKind.abuse;

  List<String> get _categories =>
      _isAbuse ? _abuseCategories : _bugCategories;

  String get _title =>
      _isAbuse ? 'Laporkan Penyalahgunaan' : 'Laporkan Bug';

  String get _subtitle => _isAbuse
      ? 'Tim Zasha akan investigasi laporanmu'
      : 'Bantu kami perbaiki aplikasi';

  String get _placeholder => _isAbuse
      ? 'Ceritakan apa yang terjadi. Sebutkan nama Zasha, ID order, dan kronologinya.'
      : 'Apa yang terjadi? Langkah-langkah reproduksi, HP yang dipakai, dll.';

  bool get _canSubmit =>
      _category != null &&
      _descController.text.trim().length >= 10 &&
      !_submitting;

  @override
  void dispose() {
    _descController.dispose();
    _orderIdController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _submitting = true);
    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isAbuse
              ? 'Laporan terkirim. Tim akan investigasi 1×24 jam.'
              : 'Laporan bug terkirim. Terima kasih!',
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.success,
      ),
    );
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) context.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          ScreenHeader(
            title: _title,
            subtitle: _subtitle,
            showBack: true,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
              children: [
                _SectionLabel(label: _isAbuse ? 'JENIS PELANGGARAN' : 'JENIS BUG'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in _categories)
                      _CategoryChip(
                        label: c,
                        active: _category == c,
                        onTap: () => setState(() => _category = c),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                if (_isAbuse) ...[
                  const _SectionLabel(label: 'ID ORDER (OPSIONAL)'),
                  const SizedBox(height: 8),
                  _TextBox(
                    controller: _orderIdController,
                    hint: 'cth: ZS12345',
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 18),
                ],
                const _SectionLabel(label: 'DETAIL LAPORAN'),
                const SizedBox(height: 8),
                _TextBox(
                  controller: _descController,
                  hint: _placeholder,
                  multiline: true,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_descController.text.trim().length}/500 · min 10 karakter',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.slate400,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.privacy_tip_outlined,
                        color: AppColors.navy,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isAbuse
                              ? 'Laporan kamu rahasia. Pihak yang dilaporkan tidak tahu kamu yang melapor.'
                              : 'Laporan bug bantu kami perbaiki Zasha. Jangan tulis password atau data sensitif.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.slate600,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _canSubmit ? _submit : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.slate200,
                disabledForegroundColor: AppColors.slate400,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.4,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.send_rounded, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          _canSubmit ? 'Kirim Laporan' : 'Lengkapi form dulu',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: AppColors.slate600,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _CategoryChip({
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: active ? AppColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: active ? AppColors.navy : AppColors.slate200,
              width: active ? 1.5 : 1,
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

class _TextBox extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool multiline;
  final ValueChanged<String> onChanged;

  const _TextBox({
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.multiline = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        minLines: multiline ? 5 : 1,
        maxLines: multiline ? 10 : 1,
        maxLength: multiline ? 500 : 32,
        style: const TextStyle(
          fontSize: 13,
          color: AppColors.slate800,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(
            fontSize: 13,
            color: AppColors.slate400,
            height: 1.4,
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: InputBorder.none,
          counterText: '',
        ),
      ),
    );
  }
}
