import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../theme/colors.dart';
import '../../../shared/providers/auth_provider.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _namaController = TextEditingController();
  final _hpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _showPassword = false;

  @override
  void dispose() {
    _namaController.dispose();
    _hpController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  /// Normalize input HP ke format `08...` yang diterima backend.
  /// - `+62812...` → `0812...`
  /// - `62812...`  → `0812...`
  /// - `0812...`   → tetap
  /// Spasi/dash dibuang. Helper local — gak nyentuh shared utility.
  static String _normalizeHp(String raw) {
    final clean = raw.replaceAll(RegExp(r'[\s\-]'), '').trim();
    if (clean.startsWith('+62')) return '0${clean.substring(3)}';
    if (clean.startsWith('62')) return '0${clean.substring(2)}';
    return clean;
  }

  Future<void> _register() async {
    final nama = _namaController.text.trim();
    final hp = _normalizeHp(_hpController.text);
    final password = _passwordController.text;
    final confirm = _confirmController.text;

    if (nama.isEmpty || hp.isEmpty || password.isEmpty) {
      _showError('Semua field wajib diisi');
      return;
    }
    if (nama.length < 3) {
      _showError('Nama minimal 3 karakter');
      return;
    }
    if (!RegExp(r'^08[0-9]{8,13}$').hasMatch(hp)) {
      _showError('Format HP tidak valid (contoh: 081234567890)');
      return;
    }
    if (password.length < 8) {
      _showError('Password minimal 8 karakter');
      return;
    }
    if (password != confirm) {
      _showError('Konfirmasi password tidak cocok');
      return;
    }

    final success = await ref.read(authProvider.notifier).register(
          nama: nama,
          hp: hp,
          password: password,
        );

    if (!mounted) return;

    if (success) {
      context.go('/home');
    } else {
      final error = ref.read(authProvider).error ?? 'Registrasi gagal';
      _showError(error);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.danger),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    // Field errors dari Laravel validator (422) — selain SnackBar yang
    // sering ke-skip, error juga tampil inline di bawah field.
    final fe = auth.fieldErrors;
    final namaErr = fe?['nama']?.first;
    final hpErr = fe?['hp']?.first;
    final passwordErr = fe?['password']?.first;

    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: AppBar(
        title: const Text('Daftar'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              const Text(
                'Buat akun Zasha',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Daftar untuk mulai posting kebutuhanmu',
                style: TextStyle(fontSize: 14, color: AppColors.slate600),
              ),
              const SizedBox(height: 32),
              _LabeledField(
                label: 'Nama Lengkap',
                child: TextField(
                  controller: _namaController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    hintText: 'Nama kamu',
                    prefixIcon: const Icon(Icons.person_outline),
                    errorText: namaErr,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _LabeledField(
                label: 'Nomor HP',
                child: TextField(
                  controller: _hpController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    // Terima digit + '+' di awal supaya user bisa ngetik
                    // "+62812..." — normalize ke "0812..." pas submit.
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
                  ],
                  decoration: InputDecoration(
                    hintText: '08xxx atau +62 8xxx',
                    prefixIcon: const Icon(Icons.phone_outlined),
                    errorText: hpErr,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _LabeledField(
                label: 'Password',
                child: TextField(
                  controller: _passwordController,
                  obscureText: !_showPassword,
                  decoration: InputDecoration(
                    hintText: 'Minimal 8 karakter',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                    ),
                    errorText: passwordErr,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _LabeledField(
                label: 'Konfirmasi Password',
                child: TextField(
                  controller: _confirmController,
                  obscureText: !_showPassword,
                  decoration: const InputDecoration(
                    hintText: 'Ulangi password',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: auth.isLoading ? null : _register,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: auth.isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Daftar',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
              const SizedBox(height: 14),
              const _TosConsentText(),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Sudah punya akun? ',
                    style: TextStyle(color: AppColors.slate600, fontSize: 14),
                  ),
                  GestureDetector(
                    onTap: () => context.go('/login'),
                    child: const Text(
                      'Masuk',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Teks konsen TOS + Privacy Policy di bawah tombol Daftar. Link buka
/// halaman markdown DI DALAM APP (`MarkdownViewScreen`), bukan browser.
class _TosConsentText extends StatelessWidget {
  const _TosConsentText();

  @override
  Widget build(BuildContext context) {
    const baseStyle = TextStyle(fontSize: 11.5, color: AppColors.slate600, height: 1.5);
    const linkStyle = TextStyle(
      fontSize: 11.5,
      color: AppColors.navy,
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.underline,
    );
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          const TextSpan(text: 'Dengan mendaftar, kamu menyetujui '),
          TextSpan(
            text: 'Syarat & Ketentuan',
            style: linkStyle,
            recognizer: TapGestureRecognizer()
              ..onTap = () => context.push('/legal/tos'),
          ),
          const TextSpan(text: ' dan '),
          TextSpan(
            text: 'Kebijakan Privasi',
            style: linkStyle,
            recognizer: TapGestureRecognizer()
              ..onTap = () => context.push('/legal/privacy'),
          ),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;

  const _LabeledField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.slate600,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}
