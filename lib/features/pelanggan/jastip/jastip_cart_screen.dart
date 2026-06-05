import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/errors/user_friendly_error.dart';
import '../../../theme/colors.dart';
import '../akun/widgets/alamat_picker_card.dart';
import '../order/data/bidding_repository.dart';
import 'data/jastip_repository.dart';
import 'domain/jastip_models.dart';
import 'state/jastip_cart_notifier.dart';

/// Layar keranjang jastip — list item + section checkout inline (alamat,
/// catatan, ringkasan biaya, konfirmasi). Sebelumnya checkout halaman
/// terpisah; di-merge ke sini supaya user gak loncat 2 layar buat 1 task.
///
/// Stateful karena perlu controllers (alamat + catatan) + cek `canSubmit`
/// reaktif tiap user ngetik di alamat field.
class JastipCartScreen extends ConsumerStatefulWidget {
  const JastipCartScreen({super.key});

  @override
  ConsumerState<JastipCartScreen> createState() => _JastipCartScreenState();
}

class _JastipCartScreenState extends ConsumerState<JastipCartScreen> {
  // Mode alamat ('saved' / 'gps') — sama pattern dgn form_order_screen.
  // Default 'saved' — kebanyakan user punya alamat tersimpan default; GPS
  // mode kalau user lagi keluar rumah / mau dianter ke lokasi sekarang.
  AlamatMode _alamatMode = AlamatMode.saved;
  final TextEditingController _catatanCtrl = TextEditingController();

  /// True selama POST create order in-flight. UI: tombol disable + spinner
  /// + alamat picker non-interactive (cegah ganti mode mid-submit).
  bool _submitting = false;

  @override
  void dispose() {
    _catatanCtrl.dispose();
    super.dispose();
  }

  /// Submit syarat:
  ///   - Mode saved → harus ada alamat default dgn koord valid
  ///   - Mode gps  → selalu OK (GPS path punya fallback Gresik)
  ///   - Tidak sedang submit
  /// Cek pakai `AlamatPickerResult.isMissingCoordForSaved` (sama logic dgn
  /// `_savedAlamatMissingCoord` di form_order_screen).
  bool _canSubmit() {
    if (_submitting) return false;
    final r = AlamatPickerResult.from(ref, _alamatMode);
    return !r.isMissingCoordForSaved;
  }

  Future<void> _submit() async {
    final cart = ref.read(jastipCartProvider);
    if (cart.isEmpty || cart.tokoAktif == null) return;
    final picker = AlamatPickerResult.from(ref, _alamatMode);
    if (picker.isMissingCoordForSaved) return; // defensive

    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    setState(() => _submitting = true);
    try {
      // Resolve koord (saved → savedCoord langsung; gps → Geolocator dgn
      // fallback Gresik). Async — bisa makan beberapa detik di GPS path.
      final coord = await picker.resolveCoord();
      if (!mounted) return;

      // POST create order. Backend kembaliin uuid order.
      final uuid = await ref
          .read(jastipRepositoryProvider)
          .createJastipOrder(
            tokoId: cart.tokoAktif!.id,
            items: [
              for (final it in cart.items)
                (produkId: it.produk.id, qty: it.qty),
            ],
            alamat: picker.composeLabel(),
            lat: coord.lat,
            lng: coord.lng,
            catatan: _catatanCtrl.text,
          );
      if (!mounted) return;

      // Clear cart sebelum navigate supaya kalau user back ke /jastip,
      // badge cart sudah reset (gak ada item leftover).
      ref.read(jastipCartProvider.notifier).clear();

      // Try fetch BiddingOrder via biddingStatus(uuid) → push ke
      // /orders/matched (MatchedScreen — PIN, tracking, rating yang sama
      // dgn order kategori lain). Kalau fetch gagal (backend belum expose
      // jastip uuid di endpoint bidding/status), fallback ke /riwayat
      // supaya user tetap dapat path lihat order-nya.
      try {
        final status = await ref
            .read(biddingRepositoryProvider)
            .getStatus(uuid);
        if (!mounted) return;
        router.go('/orders/matched', extra: status.order);
      } catch (_) {
        if (!mounted) return;
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Order berhasil dibuat. Cek riwayat untuk lihat status.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(milliseconds: 2000),
          ),
        );
        router.go('/riwayat');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(userFriendlyError(e)),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _confirmClear(JastipCartNotifier notifier) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kosongkan keranjang?'),
        content: const Text(
          'Semua item di keranjang akan dihapus. Aksi ini tidak bisa dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true) notifier.clear();
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(jastipCartProvider);
    final notifier = ref.read(jastipCartProvider.notifier);

    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/jastip'),
        ),
        title: const Text(
          'Keranjang',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
        actions: [
          if (!cart.isEmpty)
            TextButton(
              onPressed: () => _confirmClear(notifier),
              child: const Text(
                'Hapus Semua',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: cart.isEmpty
          ? const _EmptyCart()
          : _CartContent(
              cart: cart,
              alamatMode: _alamatMode,
              onAlamatModeChanged: (m) => setState(() => _alamatMode = m),
              catatanCtrl: _catatanCtrl,
            ),
      bottomNavigationBar: cart.isEmpty
          ? null
          : _SubmitBar(
              cart: cart,
              canSubmit: _canSubmit(),
              submitting: _submitting,
              onSubmit: _submit,
            ),
    );
  }
}

// ── Body content (scrollable: produk list → section checkout inline) ───

class _CartContent extends ConsumerWidget {
  final JastipCartState cart;
  final AlamatMode alamatMode;
  final ValueChanged<AlamatMode> onAlamatModeChanged;
  final TextEditingController catatanCtrl;

  const _CartContent({
    required this.cart,
    required this.alamatMode,
    required this.onAlamatModeChanged,
    required this.catatanCtrl,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        if (cart.tokoAktif != null) _TokoHeader(toko: cart.tokoAktif!),
        const SizedBox(height: 12),
        // ── List produk keranjang ────────────────────────────────────
        for (final item in cart.items) ...[
          _CartItemTile(item: item),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 8),

        // ── Section checkout (inline, di bawah list produk) ──────────
        // Pakai shared AlamatPickerCard (sama dgn form_order_screen) —
        // pilihan saved/gps + warning kalau saved tapi koord missing.
        AlamatPickerCard(
          mode: alamatMode,
          onModeChanged: onAlamatModeChanged,
        ),

        const SizedBox(height: 18),
        const _SectionLabel('Catatan untuk Penjual (opsional)'),
        const SizedBox(height: 8),
        _CatatanField(controller: catatanCtrl),

        const SizedBox(height: 18),
        const _SectionLabel('Ringkasan Biaya'),
        const SizedBox(height: 8),
        _RingkasanBox(cart: cart),
      ],
    );
  }
}

// ── Toko header (info toko aktif) ──────────────────────────────────────

class _TokoHeader extends StatelessWidget {
  final JastipToko toko;
  const _TokoHeader({required this.toko});

  @override
  Widget build(BuildContext context) {
    final alamat = toko.alamatToko ?? toko.alamat;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          const Icon(Icons.storefront_outlined,
              color: AppColors.navy, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  toko.namaToko,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate800,
                  ),
                ),
                if (alamat != null)
                  Text(
                    alamat,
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
    );
  }
}

// ── Item tile (foto + nama + harga + qty stepper + subtotal) ──────────

class _CartItemTile extends ConsumerWidget {
  final JastipCartItem item;
  const _CartItemTile({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(jastipCartProvider.notifier);
    final produk = item.produk;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ItemImage(url: produk.foto),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        produk.nama,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate800,
                          height: 1.3,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => notifier.removeItem(produk.id),
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.slate400,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _formatRp(produk.hargaFinal),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                if ((produk.biayaAdmin ?? 0) > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '+ admin ${_formatRp((produk.biayaAdmin ?? 0).round())}/pcs',
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.slate400,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _QtyStepper(
                      qty: item.qty,
                      maxQty: produk.stok,
                      onDec: () =>
                          notifier.updateQty(produk.id, item.qty - 1),
                      onInc: () =>
                          notifier.updateQty(produk.id, item.qty + 1),
                    ),
                    const Spacer(),
                    Text(
                      _formatRp(item.total),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemImage extends StatelessWidget {
  final String? url;
  const _ItemImage({required this.url});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: AppColors.slate100,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.image_outlined,
          size: 26, color: AppColors.slate400),
    );
    if (url == null || url!.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: CachedNetworkImage(
        imageUrl: url!,
        width: 64,
        height: 64,
        fit: BoxFit.cover,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}

class _QtyStepper extends StatelessWidget {
  final int qty;
  final int maxQty;
  final VoidCallback onDec;
  final VoidCallback onInc;
  const _QtyStepper({
    required this.qty,
    required this.maxQty,
    required this.onDec,
    required this.onInc,
  });

  @override
  Widget build(BuildContext context) {
    final canInc = qty < maxQty;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _QtyBtn(icon: Icons.remove_rounded, onTap: onDec),
          Container(
            constraints: const BoxConstraints(minWidth: 28),
            alignment: Alignment.center,
            child: Text(
              '$qty',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
          ),
          _QtyBtn(
            icon: Icons.add_rounded,
            onTap: canInc ? onInc : null,
          ),
        ],
      ),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _QtyBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = onTap == null ? AppColors.slate200 : AppColors.navy;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 28,
        height: 28,
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

// ── Section label ──────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: AppColors.slate600,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

// ── Catatan field ──────────────────────────────────────────────────────

class _CatatanField extends StatelessWidget {
  final TextEditingController controller;
  const _CatatanField({required this.controller});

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
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(
          hintText: 'Mis. minta tolong dipisahin saus pedasnya.',
          hintStyle: TextStyle(
            fontSize: 13,
            color: AppColors.slate400,
            fontWeight: FontWeight.w500,
          ),
          border: InputBorder.none,
          contentPadding: EdgeInsets.fromLTRB(12, 12, 12, 12),
          isDense: true,
        ),
        style: const TextStyle(
          fontSize: 13,
          color: AppColors.slate800,
          height: 1.4,
        ),
      ),
    );
  }
}

// ── Ringkasan biaya (subtotal + admin + ongkir placeholder + total) ───

class _RingkasanBox extends StatelessWidget {
  final JastipCartState cart;
  const _RingkasanBox({required this.cart});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        children: [
          _RingkasanRow(
            label: 'Subtotal produk',
            value: _formatRp(cart.totalProduk),
          ),
          if (cart.totalAdmin > 0) ...[
            const SizedBox(height: 6),
            _RingkasanRow(
              label: 'Biaya admin',
              value: _formatRp(cart.totalAdmin),
            ),
          ],
          const SizedBox(height: 6),
          // Ongkir placeholder — algoritma estimasi (haversine ke toko +
          // tarif jastip) menyusul Bagian 3 saat backend order siap.
          const _RingkasanRow(
            label: 'Ongkir',
            value: 'Menghitung…',
            valueColor: AppColors.slate400,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.slate200),
          ),
          _RingkasanRow(
            label: 'Total',
            value: _formatRp(cart.totalHarga),
            bold: true,
          ),
          const SizedBox(height: 4),
          const Text(
            'Belum termasuk ongkir.',
            style: TextStyle(
              fontSize: 10,
              color: AppColors.slate400,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}

class _RingkasanRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;
  const _RingkasanRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: bold ? 14 : 12,
            color: bold ? AppColors.slate800 : AppColors.slate600,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 16 : 12,
            color: valueColor ?? (bold ? AppColors.navy : AppColors.slate800),
            fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

// ── Submit bar (Total kiri + Konfirmasi Order kanan) ──────────────────

class _SubmitBar extends StatelessWidget {
  final JastipCartState cart;
  final bool canSubmit;
  final bool submitting;
  final VoidCallback onSubmit;
  const _SubmitBar({
    required this.cart,
    required this.canSubmit,
    required this.submitting,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16, 12, 16, 12 + MediaQuery.of(context).viewPadding.bottom,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Total',
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.slate600,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              Text(
                _formatRp(cart.totalHarga),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: canSubmit ? onSubmit : null,
              icon: submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: AppColors.navyDark,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline, size: 18),
              label: Text(
                submitting ? 'Mengirim…' : 'Konfirmasi Order',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navyDark,
                disabledBackgroundColor: AppColors.slate200,
                disabledForegroundColor: AppColors.slate600,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Empty cart ─────────────────────────────────────────────────────────

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88, height: 88,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(22),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.shopping_cart_outlined,
                size: 40,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Keranjang kosong',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tambah produk dari katalog jastip dulu.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: () => context.go('/jastip'),
              icon: const Icon(Icons.storefront_outlined, size: 18),
              label: const Text('Lihat Katalog'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18, vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
