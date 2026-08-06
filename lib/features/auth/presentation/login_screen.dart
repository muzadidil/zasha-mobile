import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../theme/colors.dart';
import '../../../shared/providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _hpController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _showPassword = false;

  @override
  void dispose() {
    _hpController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final hp = _hpController.text.trim();
    final password = _passwordController.text;

    if (hp.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Isi nomor HP dan password')),
      );
      return;
    }

    final success = await ref.read(authProvider.notifier).login(
          hp: hp,
          password: password,
        );

    if (!mounted) return;

    if (success) {
      context.go('/home');
    } else {
      final error = ref.read(authProvider).error ?? 'Login gagal';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Dekorasi aksen — 2 lingkaran samar, murni visual, opacity
          // rendah supaya tidak mengganggu keterbacaan form di atasnya.
          Positioned(
            top: -60,
            right: -60,
            child: _AccentCircle(color: AppColors.gold, size: 200, opacity: 0.06),
          ),
          Positioned(
            bottom: -80,
            left: -80,
            child: _AccentCircle(color: AppColors.navy, size: 220, opacity: 0.04),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  Center(
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: AppColors.navy,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.navy.withValues(alpha: 0.22),
                            blurRadius: 28,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.all(Radius.circular(24)),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Image.asset(
                            'assets/images/zs-mark.png',
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                            errorBuilder: (_, _, _) => const Center(
                              child: Text(
                                'Z',
                                style: TextStyle(
                                  color: AppColors.gold,
                                  fontSize: 38,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'Selamat datang',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Masuk ke Zasha untuk lanjut pesan',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.slate400,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 36),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: AppColors.slate200),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.navy.withValues(alpha: 0.05),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _LabeledField(
                          label: 'Nomor HP',
                          child: TextField(
                            controller: _hpController,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9+]'),
                              ),
                            ],
                            decoration: _fieldDecoration(
                              hintText: '08xxxxxxxxxx',
                              icon: Icons.phone_outlined,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        _LabeledField(
                          label: 'Password',
                          child: TextField(
                            controller: _passwordController,
                            obscureText: !_showPassword,
                            decoration: _fieldDecoration(
                              hintText: '••••••••',
                              icon: Icons.lock_outline,
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _showPassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  color: AppColors.slate400,
                                  size: 20,
                                ),
                                onPressed: () => setState(
                                  () => _showPassword = !_showPassword,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: auth.isLoading ? null : _login,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.gold,
                              foregroundColor: AppColors.navyDark,
                              disabledBackgroundColor:
                                  AppColors.gold.withValues(alpha: 0.5),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: 0,
                            ),
                            child: auth.isLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.navyDark,
                                    ),
                                  )
                                : const Text(
                                    'Masuk',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Belum punya akun? ',
                        style: TextStyle(
                          color: AppColors.slate600,
                          fontSize: 14,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => context.push('/register'),
                        child: const Text(
                          'Daftar',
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
        ],
      ),
      // Konsen TOS dipasang sebagai footer yang menempel di dasar layar
      // (pola app profesional), BUKAN item terakhir di dalam area scroll —
      // dulu begitu, jadi teksnya menggantung tepat di bawah baris "Daftar"
      // dengan ruang kosong menganga di bawahnya (konten login lebih pendek
      // dari tinggi layar). bottomNavigationBar = slot footer permanen
      // Scaffold, isinya bebas (tidak harus nav bar). SafeArea(top: false)
      // supaya tidak ketiban gesture bar Android.
      bottomNavigationBar: const SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: _TosConsentText(),
        ),
      ),
    );
  }

  /// Styling field seragam (nomor HP + password) — icon leading, background
  /// abu sangat muda, border tipis. Dipakai dua-duanya supaya konsisten
  /// tanpa duplikasi styling per field.
  InputDecoration _fieldDecoration({
    required String hintText,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: AppColors.slate400, fontSize: 14),
      prefixIcon: Icon(icon, color: AppColors.slate400, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.bgWash,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.slate200, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.slate200, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.navy, width: 1.5),
      ),
    );
  }
}

/// Lingkaran samar dekoratif — aksen background, murni visual, tidak
/// interaktif (IgnorePointer implisit karena tidak ada GestureDetector).
class _AccentCircle extends StatelessWidget {
  final Color color;
  final double size;
  final double opacity;

  const _AccentCircle({
    required this.color,
    required this.size,
    required this.opacity,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: opacity),
      ),
    );
  }
}

/// Teks konsen TOS + Privacy Policy di bawah tombol Masuk. Link buka
/// `LegalPageScreen` (fetch dari backend) DI DALAM APP, bukan browser.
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
          // \n eksplisit: tanpa ini semua span mengalir jadi satu paragraf
          // dan titik putusnya ikut lebar layar, sehingga nama link kepotong
          // di tengah ("Syarat &" / "Ketentuan"). Dipaksa 2 baris rapi:
          // kalimat di baris 1, kedua link di baris 2.
          const TextSpan(text: 'Dengan masuk, kamu menyetujui\n'),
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
