import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/api_exception.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';
import '../data/laporan_repository.dart';

enum LaporKind { abuse, bug }

enum _Severity { low, medium, high, critical }

extension on _Severity {
  String get apiValue => name;
  String get label => name[0].toUpperCase() + name.substring(1);
}

class LaporFormScreen extends ConsumerStatefulWidget {
  final LaporKind kind;

  const LaporFormScreen({super.key, required this.kind});

  @override
  ConsumerState<LaporFormScreen> createState() => _LaporFormScreenState();
}

class _LaporFormScreenState extends ConsumerState<LaporFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  _Severity _severity = _Severity.low;
  bool _submitting = false;

  bool get _isBug => widget.kind == LaporKind.bug;
  String get _kategori => _isBug ? 'bug' : 'abuse';
  String get _title => _isBug ? 'Laporkan Bug' : 'Laporkan Penyalahgunaan';
  String get _subtitle => _isBug
      ? 'Ceritakan masalah supaya tim bisa benerin'
      : 'Ceritakan kejadian, tim akan menindaklanjuti';

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    setState(() => _submitting = true);
    try {
      await ref.read(laporanRepositoryProvider).submit(
            kategori: _kategori,
            title: _titleController.text.trim(),
            deskripsi: _descController.text.trim(),
            severity: _isBug ? _severity.apiValue : null,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Laporan terkirim. Tim kami akan menindaklanjuti.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      final code = e.statusCode;
      final String msg;
      if (code == 422) {
        msg = e.message;
      } else if (code == 429) {
        msg = 'Terlalu banyak laporan, coba lagi nanti.';
      } else {
        msg = 'Gagal kirim, coba lagi.';
      }
      _showError(msg);
    } catch (_) {
      if (!mounted) return;
      _showError('Gagal kirim, coba lagi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: AppColors.danger,
        behavior: SnackBarBehavior.floating,
      ),
    );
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Label('Judul'),
                    TextFormField(
                      controller: _titleController,
                      maxLength: 200,
                      textInputAction: TextInputAction.next,
                      decoration: _decor('Singkat & jelas'),
                      buildCounter: (_, {required currentLength,
                              required isFocused, maxLength}) =>
                          null,
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return 'Judul wajib diisi';
                        if (t.length < 3) return 'Judul minimal 3 karakter';
                        if (t.length > 200) return 'Maks 200 karakter';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    const _Label('Deskripsi'),
                    TextFormField(
                      controller: _descController,
                      maxLength: 5000,
                      maxLines: 6,
                      textInputAction: TextInputAction.newline,
                      decoration: _decor(
                        'Tulis kronologi, lokasi/waktu, dan detail penting.',
                      ),
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return 'Deskripsi wajib diisi';
                        if (t.length < 10) return 'Deskripsi minimal 10 karakter';
                        if (t.length > 5000) return 'Maks 5000 karakter';
                        return null;
                      },
                    ),
                    if (_isBug) ...[
                      const SizedBox(height: 6),
                      const _Label('Severity'),
                      DropdownButtonFormField<_Severity>(
                        value: _severity,
                        decoration: _decor(null),
                        items: _Severity.values
                            .map(
                              (s) => DropdownMenuItem<_Severity>(
                                value: s,
                                child: Text(s.label),
                              ),
                            )
                            .toList(),
                        onChanged: _submitting
                            ? null
                            : (v) {
                                if (v != null) {
                                  setState(() => _severity = v);
                                }
                              },
                      ),
                    ],
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: AppColors.navyDark,
                          disabledBackgroundColor:
                              AppColors.gold.withValues(alpha: 0.5),
                          disabledForegroundColor: AppColors.navyDark,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                          elevation: 4,
                          shadowColor: AppColors.gold.withValues(alpha: 0.4),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    AppColors.navyDark,
                                  ),
                                ),
                              )
                            : const Text('Kirim Laporan'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _decor(String? hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          color: AppColors.slate400.withValues(alpha: 0.9),
          fontSize: 13,
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.slate200),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.slate200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.navy, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
        ),
      );
}

class _Label extends StatelessWidget {
  final String text;

  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: AppColors.slate600,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
