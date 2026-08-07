import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/api_exception.dart';
import '../../../theme/colors.dart';
import '../dashboard/domain/kategori.dart';
import '../../../shared/providers/auth_provider.dart';
import 'data/bidding_repository.dart';
import 'domain/bidding_order.dart';
import 'widgets/nota_pdf.dart';

/// Layar detail order pelanggan — read-only view + 1 action button.
///
/// Data di-pass via constructor (BiddingOrder). Tidak fetch ulang — riwayat
/// provider sudah punya snapshot lengkap. Pure UI screen.
///
/// Action bottom:
///  - status mencari/nego/sepakat → "Batalkan Order"
///  - status selesai/batal/expired → "Order Lagi" (push /form pre-select kategori)
class OrderDetailScreen extends ConsumerStatefulWidget {
  final BiddingOrder order;

  const OrderDetailScreen({super.key, required this.order});

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  bool _cancelling = false;

  BiddingOrder get o => widget.order;

  // ── Helpers status / format ──────────────────────────────────────────────

  _StatusKind get _kind => _kindOf(o.status);

  // Tombol batal disembunyikan sementara (semua kategori order) — keputusan
  // 7 Agustus 2026, lihat prompts/hapus-tombol-batal-order.md. Backend tetap
  // hidup, cuma trigger UI ini yang dimatikan. Set
  // AppConfig.tampilkanTombolBatalOrder = true untuk mengaktifkan lagi.
  bool get _canCancel =>
      AppConfig.tampilkanTombolBatalOrder &&
      (_kind == _StatusKind.mencari ||
          _kind == _StatusKind.nego ||
          _kind == _StatusKind.sepakat);

  bool get _canOrderLagi =>
      _kind == _StatusKind.selesai ||
      _kind == _StatusKind.batal ||
      _kind == _StatusKind.expired;

  bool get _showMitra {
    final s = _kind;
    return (s == _StatusKind.sepakat ||
            s == _StatusKind.berjalan ||
            s == _StatusKind.selesai) &&
        o.zasha != null &&
        (o.zasha!.nama).trim().isNotEmpty;
  }

  bool get _useHargaDeal =>
      o.hargaSepakat != null &&
      (_kind == _StatusKind.sepakat ||
          _kind == _StatusKind.berjalan ||
          _kind == _StatusKind.selesai);

  String get _judul {
    final t = o.title?.trim();
    if (t != null && t.isNotEmpty) return t;
    final d = o.deskripsi?.trim();
    if (d != null && d.isNotEmpty) {
      return d.length <= 60 ? d : '${d.substring(0, 60)}…';
    }
    return o.kategori.nama;
  }

  // ── Actions ──────────────────────────────────────────────────────────────

  Future<void> _downloadNota() async {
    final messenger = ScaffoldMessenger.of(context);
    final nama = ref.read(authProvider).user?.nama ?? '';
    try {
      await exportPelangganNotaPdf(order: o, pelangganNama: nama);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Gagal membuat PDF nota. Coba lagi.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }


  Future<void> _confirmCancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan order?'),
        content: Text(
          'Yakin batalkan order ini? "$_judul" akan jadi status batal.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Tidak'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!mounted) return;
    setState(() => _cancelling = true);
    try {
      await ref
          .read(biddingRepositoryProvider)
          .cancelOrder(o.uuid, 'Dibatalkan dari Detail Order');
      if (!mounted) return;
      ref.invalidate(pelangganOrdersProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Order dibatalkan'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  void _orderLagi() {
    final slug = slugifyKategori(o.kategori.nama);
    context.go('/form?kategori=$slug');
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final badge = _badgeStyle(_kind);

    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: AppColors.slate800,
        title: const Text(
          'Detail Order',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 16, 12),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: badge.bg,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text(
                badge.label,
                style: TextStyle(
                  color: badge.fg,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeaderCard(order: o, judul: _judul),
            const SizedBox(height: 14),
            _Section(
              title: 'Lokasi',
              icon: Icons.location_on_outlined,
              child: Text(
                o.alamat.isEmpty ? '-' : o.alamat,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.slate800,
                  height: 1.4,
                ),
              ),
            ),
            if (o.jadwalMulai != null) ...[
              const SizedBox(height: 14),
              _Section(
                title: 'Jadwal acara',
                icon: Icons.event_outlined,
                child: Text(
                  _formatJadwal(o.jadwalMulai!),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate800,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if ((o.deskripsi ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              _Section(
                title: 'Catatan dari kamu',
                icon: Icons.sticky_note_2_outlined,
                child: Text(
                  o.deskripsi!.trim(),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.slate800,
                    height: 1.5,
                  ),
                ),
              ),
            ],
            if (_hasRincian(o.rincian)) ...[
              const SizedBox(height: 14),
              _RincianSection(rincian: o.rincian),
            ],
            const SizedBox(height: 14),
            _AnggaranSection(
              useDeal: _useHargaDeal,
              value: _useHargaDeal ? o.hargaSepakat! : o.hargaAjuan,
              metodeBayar: o.metodeBayar,
            ),
            if (_showMitra) ...[
              const SizedBox(height: 14),
              _MitraSection(zasha: o.zasha!),
            ],
            // Download nota PDF — tersedia setelah deal (sepakat/berjalan/
            // selesai). Rincian nota diambil dari tabel rincian / item jastip.
            if (_kind == _StatusKind.sepakat ||
                _kind == _StatusKind.berjalan ||
                _kind == _StatusKind.selesai) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _downloadNota,
                icon: const Icon(Icons.picture_as_pdf_outlined,
                    size: 18, color: AppColors.gold),
                label: const Text(
                  'Download Nota PDF',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.slate200),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: _BottomBar(
        canCancel: _canCancel,
        canOrderLagi: _canOrderLagi,
        cancelling: _cancelling,
        onCancel: _cancelling ? null : _confirmCancel,
        onOrderLagi: _orderLagi,
      ),
    );
  }

  // Defensive rincian shape probe — sama pola dengan renderer.
  static bool _hasRincian(dynamic r) {
    if (r == null) return false;
    if (r is String) return r.trim().isNotEmpty;
    if (r is List) return r.isNotEmpty;
    if (r is Map) return r.isNotEmpty;
    return false;
  }
}

// ─── Header card ────────────────────────────────────────────────────────────

class _HeaderCard extends StatelessWidget {
  final BiddingOrder order;
  final String judul;

  const _HeaderCard({required this.order, required this.judul});

  @override
  Widget build(BuildContext context) {
    final icon = iconForKategori(nama: order.kategori.nama);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.navy.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 24, color: AppColors.navy),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  judul,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate800,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _Chip(label: order.kategori.nama),
                    Text(
                      '· ${_formatRelative(order.createdAt)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.slate400,
                        fontWeight: FontWeight.w700,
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

class _Chip extends StatelessWidget {
  final String label;
  const _Chip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.navy,
        ),
      ),
    );
  }
}

// ─── Section wrapper ────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Widget child;

  const _Section({
    required this.title,
    required this.child,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: AppColors.slate600),
                const SizedBox(width: 6),
              ],
              Text(
                title,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate600,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

// ─── Rincian section (defensive renderer) ───────────────────────────────────

class _RincianSection extends StatelessWidget {
  final dynamic rincian;
  const _RincianSection({required this.rincian});

  @override
  Widget build(BuildContext context) {
    final r = rincian;
    if (r is String) {
      // Free-form text rincian (legacy / catatan panjang)
      return _Section(
        title: 'Rincian',
        icon: Icons.list_alt_rounded,
        child: Text(
          r.trim(),
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.slate800,
            height: 1.5,
          ),
        ),
      );
    }
    if (r is List) {
      final items = <_RincianItem>[];
      int total = 0;
      for (final raw in r) {
        if (raw is Map) {
          final ket = (raw['keterangan'] ?? '').toString().trim();
          final nomRaw = raw['nominal'];
          int nom = 0;
          if (nomRaw is num) {
            nom = nomRaw.toInt();
          } else if (nomRaw is String) {
            nom = int.tryParse(nomRaw) ?? 0;
          }
          if (ket.isNotEmpty || nom > 0) {
            items.add(_RincianItem(keterangan: ket, nominal: nom));
            total += nom;
          }
        }
      }
      if (items.isEmpty) return const SizedBox.shrink();
      return _Section(
        title: 'Rincian',
        icon: Icons.list_alt_rounded,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final it in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        it.keterangan.isEmpty ? '-' : it.keterangan,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.slate800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _formatRp(it.nominal),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate800,
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 18),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Total',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate600,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                Text(
                  _formatRp(total),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _RincianItem {
  final String keterangan;
  final int nominal;
  const _RincianItem({required this.keterangan, required this.nominal});
}

// ─── Anggaran section ───────────────────────────────────────────────────────

class _AnggaranSection extends StatelessWidget {
  final bool useDeal;
  final int value;
  final String? metodeBayar;

  const _AnggaranSection({
    required this.useDeal,
    required this.value,
    required this.metodeBayar,
  });

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Anggaran',
      icon: Icons.payments_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                _formatRp(value),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: useDeal
                      ? AppColors.gold.withValues(alpha: 0.18)
                      : AppColors.navy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  useDeal ? 'Harga Deal' : 'Tawaran',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: useDeal ? AppColors.goldDark : AppColors.navy,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
          if ((metodeBayar ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.account_balance_wallet_outlined,
                    size: 14, color: AppColors.slate600),
                const SizedBox(width: 6),
                Text(
                  'Bayar: ${_metodeLabel(metodeBayar!)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.slate600,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _metodeLabel(String raw) {
    switch (raw.toLowerCase()) {
      case 'cash':
        return 'Cash';
      case 'transfer':
        return 'Transfer';
      case 'emoney':
      case 'e-money':
        return 'E-Money';
      default:
        return raw;
    }
  }
}

// ─── Mitra section ──────────────────────────────────────────────────────────

class _MitraSection extends StatelessWidget {
  final dynamic zasha; // ZashaInfo
  const _MitraSection({required this.zasha});

  @override
  Widget build(BuildContext context) {
    final nama = (zasha.nama as String).trim();
    final inisial = nama.isNotEmpty ? nama[0].toUpperCase() : '?';
    final rating = zasha.ratingAvg as double;
    final totalOrder = zasha.totalOrder as int;
    return _Section(
      title: 'Mitra',
      icon: Icons.person_outline,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              inisial,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.goldDark,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate800,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.star_rounded,
                        size: 14, color: AppColors.gold),
                    const SizedBox(width: 4),
                    Text(
                      rating > 0 ? rating.toStringAsFixed(1) : 'Belum ada',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.slate600,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '$totalOrder order',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.slate400,
                        fontWeight: FontWeight.w700,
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

// ─── Bottom bar (sticky action) ─────────────────────────────────────────────

class _BottomBar extends StatelessWidget {
  final bool canCancel;
  final bool canOrderLagi;
  final bool cancelling;
  final VoidCallback? onCancel;
  final VoidCallback onOrderLagi;

  const _BottomBar({
    required this.canCancel,
    required this.canOrderLagi,
    required this.cancelling,
    required this.onCancel,
    required this.onOrderLagi,
  });

  @override
  Widget build(BuildContext context) {
    if (!canCancel && !canOrderLagi) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(
            top: BorderSide(color: AppColors.slate200),
          ),
        ),
        child: SizedBox(
          width: double.infinity,
          child: canCancel
              ? ElevatedButton.icon(
                  onPressed: onCancel,
                  icon: cancelling
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.cancel_outlined, size: 18),
                  label: Text(cancelling ? 'Membatalkan…' : 'Batalkan Order'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              : ElevatedButton.icon(
                  onPressed: onOrderLagi,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Order Lagi'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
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

// ─── Status kind mapping + badge style (mirror riwayat_screen) ──────────────

enum _StatusKind { mencari, nego, sepakat, berjalan, selesai, batal, expired }

_StatusKind _kindOf(String raw) {
  switch (raw) {
    case BiddingOrder.statusMencari:
    case BiddingOrder.statusPending:
      return _StatusKind.mencari;
    case BiddingOrder.statusNego:
      return _StatusKind.nego;
    case BiddingOrder.statusSepakat:
      return _StatusKind.sepakat;
    case BiddingOrder.statusBerjalan:
      return _StatusKind.berjalan;
    case BiddingOrder.statusSelesai:
      return _StatusKind.selesai;
    case BiddingOrder.statusBatal:
      return _StatusKind.batal;
    case BiddingOrder.statusExpired:
      return _StatusKind.expired;
    default:
      return _StatusKind.mencari;
  }
}

({Color bg, Color fg, String label}) _badgeStyle(_StatusKind k) {
  switch (k) {
    case _StatusKind.mencari:
      return (
        bg: AppColors.info.withValues(alpha: 0.12),
        fg: AppColors.info,
        label: 'Mencari',
      );
    case _StatusKind.nego:
      return (
        bg: const Color(0xFFFFF3CD),
        fg: const Color(0xFF92561C),
        label: 'Negosiasi',
      );
    case _StatusKind.sepakat:
      return (
        bg: AppColors.gold.withValues(alpha: 0.20),
        fg: AppColors.goldDark,
        label: 'Sepakat',
      );
    case _StatusKind.berjalan:
      return (
        bg: const Color(0xFFFFEDD5),
        fg: const Color(0xFFC2410C),
        label: 'Berjalan',
      );
    case _StatusKind.selesai:
      return (
        bg: AppColors.success.withValues(alpha: 0.15),
        fg: AppColors.success,
        label: 'Selesai',
      );
    case _StatusKind.batal:
      return (
        bg: AppColors.danger.withValues(alpha: 0.12),
        fg: AppColors.danger,
        label: 'Batal',
      );
    case _StatusKind.expired:
      return (
        bg: AppColors.slate200.withValues(alpha: 0.6),
        fg: AppColors.slate600,
        label: 'Expired',
      );
  }
}

// ─── Format helpers ─────────────────────────────────────────────────────────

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

// Nama bulan hand-rolled (bukan DateFormat 'id_ID') — app tidak pernah
// panggil initializeDateFormatting, locale id_ID belum tentu ter-load.
const List<String> _bulanSingkatId = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String _formatJadwal(DateTime d) {
  final jam = '${d.hour.toString().padLeft(2, '0')}'
      ':${d.minute.toString().padLeft(2, '0')}';
  return '${d.day} ${_bulanSingkatId[d.month - 1]} ${d.year} · $jam';
}

String _formatRelative(DateTime? dt) {
  if (dt == null) return '-';
  final diff = DateTime.now().difference(dt);
  if (diff.isNegative || diff.inSeconds < 60) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays == 1) return 'Kemarin';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  final dd = dt.day.toString().padLeft(2, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  return '$dd/$mm';
}
