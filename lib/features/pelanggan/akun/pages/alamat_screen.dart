import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/errors/api_exception.dart';
import '../../../../core/errors/user_friendly_error.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';
import '../data/alamat_repository.dart';
import 'map_picker_screen.dart';

class AlamatScreen extends ConsumerStatefulWidget {
  const AlamatScreen({super.key});

  @override
  ConsumerState<AlamatScreen> createState() => _AlamatScreenState();
}

class _AlamatScreenState extends ConsumerState<AlamatScreen> {
  // Busy state per-alamat (set-default / delete) — supaya tombol per kartu
  // jadi spinner sendiri tanpa block kartu lain.
  final Set<int> _busyIds = <int>{};
  // Create lewat FAB — disable tombol biar gak double tap.
  bool _creating = false;

  bool _isBusy(int id) => _busyIds.contains(id);

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final asyncList = ref.watch(alamatsProvider);
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          ScreenHeader(
            title: 'Alamat Tersimpan',
            subtitle: _subtitleFor(asyncList),
            showBack: true,
          ),
          Expanded(
            child: asyncList.when(
              loading: () => const _LoadingAlamat(),
              error: (e, _) => _ErrorAlamat(
                message: userFriendlyError(e),
                onRetry: () => ref.invalidate(alamatsProvider),
              ),
              data: (result) => _buildList(result),
            ),
          ),
        ],
      ),
      floatingActionButton: _buildFab(asyncList),
    );
  }

  String _subtitleFor(AsyncValue<AlamatListResult> async) {
    final r = async.value;
    if (r == null) return 'Memuat…';
    return '${r.total} dari ${r.max} alamat tersimpan';
  }

  Widget _buildFab(AsyncValue<AlamatListResult> async) {
    final r = async.value;
    // Saat loading: tetap tampil tapi disabled. Saat data ada & sudah penuh:
    // disabled + label berbeda.
    final isFull = r != null && r.total >= r.max;
    final disabled = _creating || isFull || r == null;
    return FloatingActionButton.extended(
      onPressed: disabled ? null : _openCreateForm,
      backgroundColor: disabled
          ? AppColors.slate200
          : AppColors.navy,
      foregroundColor: Colors.white,
      icon: _creating
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.add),
      label: Text(
        isFull ? 'Penuh (${r.max}/${r.max})' : 'Tambah Alamat',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _buildList(AlamatListResult result) {
    final list = result.alamats;
    return RefreshIndicator(
      color: AppColors.navy,
      onRefresh: () => ref.refresh(alamatsProvider.future),
      child: list.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 80),
                _EmptyAlamat(),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final item = list[i];
                return _AlamatCard(
                  item: item,
                  busy: _isBusy(item.id),
                  onEdit: () => _openEditForm(item),
                  onSetDefault: item.isDefault
                      ? null
                      : () => _setDefault(item),
                  onDelete: () => _confirmDelete(item),
                );
              },
            ),
    );
  }

  // ── Actions ───────────────────────────────────────────────────────────

  Future<void> _openCreateForm() async {
    final input = await showModalBottomSheet<_AlamatFormResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _AlamatFormSheet(),
    );
    if (input == null || !mounted) return;
    setState(() => _creating = true);
    try {
      final created = await ref.read(alamatRepositoryProvider).createAlamat(
            label: input.label,
            alamat: input.alamat,
            lokasiLat: input.lokasiLat,
            lokasiLng: input.lokasiLng,
            isDefault: input.isDefault ? true : null,
          );
      ref.invalidate(alamatsProvider);
      if (!mounted) return;
      _showSnack('Alamat "${created.label}" ditambahkan');
    } on ApiException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      _showSnack(userFriendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _openEditForm(AlamatPelanggan existing) async {
    final input = await showModalBottomSheet<_AlamatFormResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AlamatFormSheet(existing: existing),
    );
    if (input == null || !mounted) return;
    setState(() => _busyIds.add(existing.id));
    try {
      final updated = await ref.read(alamatRepositoryProvider).updateAlamat(
            id: existing.id,
            label: input.label,
            alamat: input.alamat,
            lokasiLat: input.lokasiLat,
            lokasiLng: input.lokasiLng,
            isDefault: input.isDefault,
          );
      ref.invalidate(alamatsProvider);
      if (!mounted) return;
      _showSnack('Alamat "${updated.label}" diperbarui');
    } on ApiException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      _showSnack(userFriendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(existing.id));
    }
  }

  Future<void> _setDefault(AlamatPelanggan item) async {
    if (_isBusy(item.id)) return;
    setState(() => _busyIds.add(item.id));
    try {
      final updated =
          await ref.read(alamatRepositoryProvider).setDefaultAlamat(item.id);
      ref.invalidate(alamatsProvider);
      if (!mounted) return;
      _showSnack('"${updated.label}" dijadikan default');
    } on ApiException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      _showSnack(userFriendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(item.id));
    }
  }

  Future<void> _confirmDelete(AlamatPelanggan item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Hapus alamat?'),
        content: Text(
          'Alamat "${item.label}" akan dihapus permanen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busyIds.add(item.id));
    try {
      await ref.read(alamatRepositoryProvider).deleteAlamat(item.id);
      ref.invalidate(alamatsProvider);
      if (!mounted) return;
      _showSnack('Alamat "${item.label}" dihapus');
    } on ApiException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      _showSnack(userFriendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(item.id));
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? AppColors.danger : null,
      ),
    );
  }
}

// ── Loading state ─────────────────────────────────────────────────────
class _LoadingAlamat extends StatelessWidget {
  const _LoadingAlamat();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: AppColors.navy),
          SizedBox(height: 14),
          Text(
            'Memuat alamat…',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.slate600,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Error state ───────────────────────────────────────────────────────
class _ErrorAlamat extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorAlamat({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: AppColors.danger,
              size: 48,
            ),
            const SizedBox(height: 14),
            const Text(
              'Gagal memuat alamat',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message.replaceFirst('Exception: ', ''),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Coba lagi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────
class _EmptyAlamat extends StatelessWidget {
  const _EmptyAlamat();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('🏠', style: TextStyle(fontSize: 48)),
            SizedBox(height: 14),
            Text(
              'Belum ada alamat tersimpan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Tap "Tambah Alamat" untuk simpan alamat yang sering kamu pakai.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Card ──────────────────────────────────────────────────────────────
IconData _iconFromLabel(String label) {
  final l = label.toLowerCase();
  if (l.contains('rumah') || l.contains('home') || l.contains('kos')) {
    return Icons.home_outlined;
  }
  if (l.contains('kantor') || l.contains('kerja') || l.contains('office')) {
    return Icons.work_outline;
  }
  return Icons.place_outlined;
}

class _AlamatCard extends StatelessWidget {
  final AlamatPelanggan item;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback? onSetDefault;
  final VoidCallback onDelete;

  const _AlamatCard({
    required this.item,
    required this.busy,
    required this.onEdit,
    required this.onSetDefault,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: busy ? null : onEdit,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: item.isDefault
                  ? AppColors.navy.withValues(alpha: 0.3)
                  : AppColors.slate200,
              width: item.isDefault ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.navy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(_iconFromLabel(item.label),
                    color: AppColors.navy, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate800,
                            ),
                          ),
                        ),
                        if (item.isDefault) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.gold.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: const Text(
                              'Default',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: AppColors.goldDark,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.alamat,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.slate600,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                )
              else
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_vert,
                    color: AppColors.slate400,
                    size: 20,
                  ),
                  onSelected: (v) {
                    switch (v) {
                      case 'edit':
                        onEdit();
                      case 'default':
                        onSetDefault?.call();
                      case 'delete':
                        onDelete();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 18),
                          SizedBox(width: 10),
                          Text('Edit alamat'),
                        ],
                      ),
                    ),
                    if (onSetDefault != null)
                      const PopupMenuItem(
                        value: 'default',
                        child: Row(
                          children: [
                            Icon(Icons.star_outline_rounded, size: 18),
                            SizedBox(width: 10),
                            Text('Jadikan default'),
                          ],
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded,
                              size: 18, color: AppColors.danger),
                          SizedBox(width: 10),
                          Text(
                            'Hapus alamat',
                            style: TextStyle(color: AppColors.danger),
                          ),
                        ],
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

// ── Form Sheet ────────────────────────────────────────────────────────
class _AlamatFormResult {
  final String label;
  final String alamat;
  final double? lokasiLat;
  final double? lokasiLng;
  final bool isDefault;
  const _AlamatFormResult({
    required this.label,
    required this.alamat,
    required this.lokasiLat,
    required this.lokasiLng,
    required this.isDefault,
  });
}

class _AlamatFormSheet extends StatefulWidget {
  final AlamatPelanggan? existing;

  const _AlamatFormSheet({this.existing});

  @override
  State<_AlamatFormSheet> createState() => _AlamatFormSheetState();
}

class _AlamatFormSheetState extends State<_AlamatFormSheet> {
  late final TextEditingController _labelController;
  late bool _isDefault;
  String? _labelError;
  String? _pickError;
  // Alamat sekarang HANYA bisa diisi via map picker. State lokal nampung
  // hasil pilih (alamat formatted + lat/lng).
  String? _pickedAlamat;
  double? _pickedLat;
  double? _pickedLng;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _labelController = TextEditingController(text: ex?.label ?? '');
    _isDefault = ex?.isDefault ?? false;
    _pickedAlamat = ex?.alamat;
    _pickedLat = ex?.lokasiLat;
    _pickedLng = ex?.lokasiLng;
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _openMapPicker() async {
    final initial = (_pickedLat != null && _pickedLng != null)
        ? LatLng(_pickedLat!, _pickedLng!)
        : null;
    final result = await Navigator.of(context).push<MapPickerResult>(
      MaterialPageRoute(
        builder: (_) => MapPickerScreen(initial: initial),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _pickedAlamat = result.alamat;
      _pickedLat = result.lat;
      _pickedLng = result.lng;
      _pickError = null;
    });
  }

  void _submit() {
    final label = _labelController.text.trim();
    final alamat = _pickedAlamat?.trim() ?? '';
    setState(() {
      _labelError = label.length < 2
          ? 'Label minimal 2 karakter'
          : (label.length > 50 ? 'Label maksimal 50 karakter' : null);
      _pickError = alamat.length < 5
          ? 'Pilih lokasi dulu di peta'
          : (alamat.length > 500 ? 'Alamat maksimal 500 karakter' : null);
    });
    if (_labelError != null || _pickError != null) return;
    Navigator.of(context).pop(_AlamatFormResult(
      label: label,
      alamat: alamat,
      lokasiLat: _pickedLat,
      lokasiLng: _pickedLng,
      isDefault: _isDefault,
    ));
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
        child: SingleChildScrollView(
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  _isEdit ? 'Edit Alamat' : 'Tambah Alamat',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate800,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  controller: _labelController,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 50,
                  decoration: InputDecoration(
                    labelText: 'Label (cth: Rumah, Kos, Kantor)',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    errorText: _labelError,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _AlamatPickerField(
                  alamat: _pickedAlamat,
                  hasCoord: _pickedLat != null && _pickedLng != null,
                  errorText: _pickError,
                  onTap: _openMapPicker,
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: CheckboxListTile(
                  value: _isDefault,
                  onChanged: (v) => setState(() => _isDefault = v ?? false),
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: AppColors.navy,
                  title: const Text(
                    'Jadikan alamat default',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.slate800,
                    ),
                  ),
                  subtitle: const Text(
                    'Dipakai otomatis saat posting order',
                    style: TextStyle(fontSize: 11, color: AppColors.slate600),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.slate600,
                          side: const BorderSide(color: AppColors.slate200),
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Batal'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: _submit,
                        icon: Icon(
                          _isEdit ? Icons.save_outlined : Icons.add,
                          size: 18,
                        ),
                        label: Text(
                          _isEdit ? 'Simpan' : 'Tambah Alamat',
                          style:
                              const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.navy,
                          foregroundColor: Colors.white,
                          padding:
                              const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Alamat picker field (read-only, tap → MapPickerScreen) ───────────
class _AlamatPickerField extends StatelessWidget {
  final String? alamat;
  final bool hasCoord;
  final String? errorText;
  final VoidCallback onTap;

  const _AlamatPickerField({
    required this.alamat,
    required this.hasCoord,
    required this.errorText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;
    final isEmpty = alamat == null || alamat!.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              border: Border.all(
                color: hasError
                    ? AppColors.danger
                    : AppColors.slate400.withValues(alpha: 0.6),
                width: hasError ? 1.4 : 1,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.map_outlined,
                  color: hasError ? AppColors.danger : AppColors.navy,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isEmpty ? 'Pilih di peta' : 'Alamat lengkap',
                        style: TextStyle(
                          fontSize: 11,
                          color: hasError
                              ? AppColors.danger
                              : AppColors.slate600,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isEmpty
                            ? 'Tap untuk pilih lokasi di peta'
                            : alamat!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: isEmpty
                              ? AppColors.slate400
                              : AppColors.slate800,
                          fontWeight: isEmpty
                              ? FontWeight.w500
                              : FontWeight.w600,
                        ),
                      ),
                      if (!isEmpty && hasCoord) ...[
                        const SizedBox(height: 2),
                        const Text(
                          'Lokasi GPS sudah disimpan',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.slate400,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right,
                    color: AppColors.slate400, size: 22),
              ],
            ),
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 6),
            child: Text(
              errorText!,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}
