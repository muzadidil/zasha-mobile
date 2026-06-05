import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../theme/colors.dart';
import 'domain/jastip_models.dart';
import 'state/jastip_cart_notifier.dart';

/// Layar checkout jastip — preview order sebelum konfirmasi.
///
/// **UI only** untuk Bagian 2: form alamat (text), rincian, hitung total.
/// Backend `POST /v1/jastip/order` belum ada → tombol "Konfirmasi Order"
/// tetap render tapi onTap stub (SnackBar). Ongkir placeholder "Menghitung…"
/// — algoritma estimasi (haversine ke toko + tarif jastip) di Bagian 3.
class JastipCheckoutScreen extends ConsumerStatefulWidget {
  const JastipCheckoutScreen({super.key});

  @override
  ConsumerState<JastipCheckoutScreen> createState() =>
      _JastipCheckoutScreenState();
}

class _JastipCheckoutScreenState extends ConsumerState<JastipCheckoutScreen> {
  final TextEditingController _alamatCtrl = TextEditingController();
  final TextEditingController _catatanCtrl = TextEditingController();

  @override
  void dispose() {
    _alamatCtrl.dispose();
    _catatanCtrl.dispose();
    super.dispose();
  }

  /// Validasi sebelum submit. Cuma cek alamat non-kosong untuk Bagian 2.
  /// Validasi lain (jam buka toko, max-jarak, dst) di Bagian 3 saat backend
  /// order endpoint siap.
  bool get _canSubmit => _alamatCtrl.text.trim().isNotEmpty;

  void _submit() {
    // Backend order endpoint belum ada — stub feedback supaya user tahu
    // tombolnya berfungsi tapi fitur belum aktif. Akan di-wire ke POST
    // /v1/jastip/order di Bagian 3.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Konfirmasi order belum tersedia — fitur menyusul di update berikutnya.',
        ),
        behavior: SnackBarBehavior.floating,
        duration: Duration(milliseconds: 1800),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(jastipCartProvider);

    // Defensive: cart kosong (mis. user buka /jastip/checkout via deeplink)
    // → tampilkan empty state + back ke /jastip. Cegah crash di summary
    // calculations.
    if (cart.isEmpty) {
      return _buildEmptyScaffold(context);
    }

    final toko = cart.tokoAktif;
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/jastip/keranjang'),
        ),
        title: const Text(
          'Checkout',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          _SectionLabel('Alamat Pengiriman'),
          const SizedBox(height: 8),
          _AlamatField(
            controller: _alamatCtrl,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 18),
          if (toko != null) ...[
            _SectionLabel('Toko'),
            const SizedBox(height: 8),
            _TokoBox(toko: toko),
            const SizedBox(height: 18),
          ],
          _SectionLabel('Rincian Produk'),
          const SizedBox(height: 8),
          _RincianBox(cart: cart),
          const SizedBox(height: 18),
          _SectionLabel('Catatan untuk Penjual (opsional)'),
          const SizedBox(height: 8),
          _CatatanField(controller: _catatanCtrl),
          const SizedBox(height: 18),
          _SectionLabel('Ringkasan Biaya'),
          const SizedBox(height: 8),
          _RingkasanBox(cart: cart),
        ],
      ),
      bottomNavigationBar: _SubmitBar(
        cart: cart,
        canSubmit: _canSubmit,
        onSubmit: _submit,
      ),
    );
  }

  Widget _buildEmptyScaffold(BuildContext context) {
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
          'Checkout',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
      ),
      body: Center(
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
                'Tambah produk dari katalog jastip dulu sebelum checkout.',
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

// ── Alamat field ───────────────────────────────────────────────────────

class _AlamatField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  const _AlamatField({required this.controller, required this.onChanged});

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
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(
          hintText: 'Contoh: Jl. Kalimantan No. 12, Sumbersari, Jember',
          hintStyle: TextStyle(
            fontSize: 13,
            color: AppColors.slate400,
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: Padding(
            padding: EdgeInsets.only(left: 12, right: 8, top: 12),
            child: Icon(Icons.place_outlined,
                size: 18, color: AppColors.navy),
          ),
          prefixIconConstraints: BoxConstraints(minWidth: 38, minHeight: 0),
          border: InputBorder.none,
          contentPadding: EdgeInsets.fromLTRB(0, 12, 12, 12),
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

// ── Toko box ───────────────────────────────────────────────────────────

class _TokoBox extends StatelessWidget {
  final JastipToko toko;
  const _TokoBox({required this.toko});

  @override
  Widget build(BuildContext context) {
    final alamat = toko.alamatToko ?? toko.alamat;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(
              color: AppColors.navy.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.storefront_outlined,
                size: 18, color: AppColors.navy),
          ),
          const SizedBox(width: 10),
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
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      alamat,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.slate600,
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
}

// ── Rincian produk box ─────────────────────────────────────────────────

class _RincianBox extends StatelessWidget {
  final JastipCartState cart;
  const _RincianBox({required this.cart});

  @override
  Widget build(BuildContext context) {
    final items = cart.items;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            _RincianItem(item: items[i]),
            if (i < items.length - 1)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Divider(height: 1, color: AppColors.slate200),
              ),
          ],
        ],
      ),
    );
  }
}

class _RincianItem extends StatelessWidget {
  final JastipCartItem item;
  const _RincianItem({required this.item});

  @override
  Widget build(BuildContext context) {
    final p = item.produk;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Qty pill di kiri.
          Container(
            constraints: const BoxConstraints(minWidth: 28),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.navy.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Text(
              '${item.qty}×',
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
                  p.nama,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate800,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_formatRp(p.hargaFinal)} / pcs',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.slate600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if ((p.biayaAdmin ?? 0) > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '+ admin ${_formatRp((p.biayaAdmin ?? 0).round())} / pcs',
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.slate400,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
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
    );
  }
}

// ── Ringkasan biaya box ────────────────────────────────────────────────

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
          // Ongkir placeholder — perhitungan haversine ke toko + tarif
          // jastip di Bagian 3. Tampilan "Menghitung…" tetap konsisten dgn
          // mockup spec; total bawah pakai cart.totalHarga (tanpa ongkir)
          // supaya gak salah display angka.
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

// ── Submit bar ─────────────────────────────────────────────────────────

class _SubmitBar extends StatelessWidget {
  final JastipCartState cart;
  final bool canSubmit;
  final VoidCallback onSubmit;
  const _SubmitBar({
    required this.cart,
    required this.canSubmit,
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
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text(
                'Konfirmasi Order',
                style: TextStyle(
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
