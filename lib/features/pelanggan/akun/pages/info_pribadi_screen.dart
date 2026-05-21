import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/auth_provider.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';
import '../profile_provider.dart';

class InfoPribadiScreen extends ConsumerWidget {
  const InfoPribadiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final profile = ref.watch(profileProvider);
    final nama = profile.namaOverride ?? user?.nama ?? '-';
    final email = profile.emailOverride ?? user?.email;

    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          const ScreenHeader(
            title: 'Info Pribadi',
            subtitle: 'Data akun yang kamu daftarkan',
            showBack: true,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _FieldCard(
                  icon: Icons.person_outline,
                  label: 'Nama Lengkap',
                  value: nama,
                  onEdit: () => _editNama(context, ref, nama),
                ),
                const SizedBox(height: 10),
                _FieldCard(
                  icon: Icons.phone_outlined,
                  label: 'Nomor HP',
                  value: user?.hp ?? '-',
                  trailing: const _VerifiedBadge(),
                  lockedHint: 'Perlu verifikasi ulang untuk ganti',
                ),
                const SizedBox(height: 10),
                _FieldCard(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  value: email ?? 'Belum diisi',
                  faded: email == null,
                  onEdit: () => _editEmail(context, ref, email),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Ketuk pensil di tiap field untuk edit. Nomor HP butuh verifikasi ulang lewat WhatsApp kalau diubah.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.slate400.withValues(alpha: 0.9),
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editNama(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final result = await _showEditDialog(
      context: context,
      title: 'Ubah Nama',
      label: 'Nama Lengkap',
      initial: current,
      hint: 'Minimal 2 karakter',
      validator: (v) {
        if (v.trim().length < 2) return 'Nama minimal 2 karakter';
        return null;
      },
    );
    if (result == null || !context.mounted) return;
    ref.read(profileProvider.notifier).setNama(result.trim());
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Nama diperbarui'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _editEmail(
    BuildContext context,
    WidgetRef ref,
    String? current,
  ) async {
    final result = await _showEditDialog(
      context: context,
      title: 'Ubah Email',
      label: 'Email',
      initial: current ?? '',
      hint: 'cth: kamu@email.com',
      keyboardType: TextInputType.emailAddress,
      validator: (v) {
        final t = v.trim();
        if (t.isEmpty) return null; // boleh dikosongkan
        final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t);
        if (!ok) return 'Format email tidak valid';
        return null;
      },
    );
    if (result == null || !context.mounted) return;
    final trimmed = result.trim();
    ref
        .read(profileProvider.notifier)
        .setEmail(trimmed.isEmpty ? null : trimmed);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(trimmed.isEmpty ? 'Email dihapus' : 'Email diperbarui'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<String?> _showEditDialog({
    required BuildContext context,
    required String title,
    required String label,
    required String initial,
    required String hint,
    required String? Function(String) validator,
    TextInputType keyboardType = TextInputType.text,
  }) async {
    final controller = TextEditingController(text: initial);
    String? errorText;
    final result = await showDialog<String>(
      context: context,
      builder: (dCtx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: Text(title),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: controller,
                    keyboardType: keyboardType,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: label,
                      hintText: hint,
                      isDense: true,
                      border: const OutlineInputBorder(),
                      errorText: errorText,
                    ),
                    onChanged: (_) {
                      if (errorText != null) {
                        setLocal(() => errorText = null);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dCtx).pop(),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final err = validator(controller.text);
                    if (err != null) {
                      setLocal(() => errorText = err);
                      return;
                    }
                    Navigator.of(dCtx).pop(controller.text);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    return result;
  }
}

class _FieldCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool faded;
  final Widget? trailing;
  final VoidCallback? onEdit;
  final String? lockedHint;

  const _FieldCard({
    required this.icon,
    required this.label,
    required this.value,
    this.faded = false,
    this.trailing,
    this.onEdit,
    this.lockedHint,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.navy.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 18, color: AppColors.navy),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate600,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color:
                            faded ? AppColors.slate400 : AppColors.slate800,
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
              if (onEdit != null) ...[
                const SizedBox(width: 6),
                Material(
                  color: AppColors.bgWash,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    onTap: onEdit,
                    borderRadius: BorderRadius.circular(8),
                    child: const SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (lockedHint != null)
            Padding(
              padding: const EdgeInsets.only(left: 50, top: 4),
              child: Text(
                lockedHint!,
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.slate400,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _VerifiedBadge extends StatelessWidget {
  const _VerifiedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(100),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified, size: 12, color: AppColors.success),
          SizedBox(width: 4),
          Text(
            'Verified',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: AppColors.success,
            ),
          ),
        ],
      ),
    );
  }
}
