import 'package:flutter/material.dart';
import '../../../../theme/colors.dart';
import '../domain/bidding_order.dart';

/// Stepper horizontal — dipakai di semua kategori order (Umum + Jastip
/// manual/bidding), TIDAK bergantung ke `jastip_toko` (yang cuma terisi
/// untuk jalur Jastip katalog, layar terpisah `JastipOrderScreen`).
///
/// Mode default (2 tahap, `pickups` null atau `length <= 1`) dipetakan
/// LANGSUNG dari `order.status`:
///   sepakat/berjalan → tahap 1 ("Dikerjakan" / "Proses Belanja & Antar")
///   selesai          → tahap 2 ("Selesai")
///
/// Mode jastip multi-lokasi (`pickups.length > 1`): jumlah tahap = jumlah
/// pickup (TIDAK ada tahap "selesai" terpisah — definisi sama persis
/// dengan `_buildPickupChecklist` di matched_screen.dart supaya kedua
/// widget yang tampil bersamaan tidak kontradiktif). Tahap ke-i "selesai"
/// kalau `pickups[i].visitedAt != null`; kalau `order.status == selesai`
/// semua tahap dianggap selesai (order selesai = semua lokasi sudah
/// dikunjungi).
///
/// Label tahap 1 (mode default) beda untuk kategori Jastip (cek
/// `kategori.nama`, case-insensitive) — tidak perlu field baru dari
/// backend.
///
/// Visual node bulat + centang + label (gaya Shopee), meniru
/// `_StageNode`/`_JastipTimeline` di `jastip_order_screen.dart` (Case 31)
/// — TAPI jumlah tahap tetap DINAMIS (bukan fixed 5 seperti jastip toko).
/// Baris ringkasan teks di bawah timeline (format lama "Tahap X/2") sudah
/// dihapus — label per-node (`_labels`) sudah representatif sendiri, sama
/// seperti referensinya yang juga tidak punya baris ringkasan terpisah.
///
/// Animasi implicit-only (AnimatedContainer) — tidak pakai
/// AnimationController supaya ringan.
class OrderStepper extends StatelessWidget {
  final String status;
  final String kategoriNama;
  final List<PickupPoint>? pickups;

  const OrderStepper({
    super.key,
    required this.status,
    required this.kategoriNama,
    this.pickups,
  });

  static const _animDuration = Duration(milliseconds: 350);

  bool get _isMultiPickup => pickups != null && pickups!.length > 1;

  String get _tahap1Label {
    return kategoriNama.toLowerCase().contains('jastip')
        ? 'Proses Belanja & Antar'
        : 'Dikerjakan';
  }

  List<String> get _labels {
    if (_isMultiPickup) {
      return [for (var i = 0; i < pickups!.length; i++) 'Lokasi ${i + 1}'];
    }
    return [_tahap1Label, 'Selesai'];
  }

  int get _activeIdx {
    if (_isMultiPickup) {
      if (status == BiddingOrder.statusSelesai) return pickups!.length;
      return pickups!.where((p) => p.visitedAt != null).length;
    }
    return status == BiddingOrder.statusSelesai ? 1 : 0;
  }

  @override
  Widget build(BuildContext context) {
    final active = _activeIdx;
    final labels = _labels;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          _OrderStepNode(
            label: labels[i],
            done: i < active,
            active: i == active,
          ),
          if (i < labels.length - 1)
            Expanded(
              child: Padding(
                // Align garis ke tengah lingkaran 26px: (26/2) - lineHeight/2 = 12
                padding: const EdgeInsets.only(top: 12),
                child: AnimatedContainer(
                  duration: _animDuration,
                  curve: Curves.easeInOut,
                  height: 2,
                  decoration: BoxDecoration(
                    color: i < active ? AppColors.navy : AppColors.slate200,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Node lingkaran + label, gaya Shopee — meniru visual `_StageNode`
/// (`jastip_order_screen.dart`), diduplikasi kecil di sini karena
/// `_StageNode` privat ke file itu (bukan dependency lintas file).
class _OrderStepNode extends StatelessWidget {
  final String label;
  // done = tahap SUDAH TERLEWATI (sebelum active). active = tahap SEDANG.
  final bool done;
  final bool active;

  const _OrderStepNode({
    required this.label,
    required this.done,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // Selesai: navy solid. Aktif: navy + ring gold tipis.
              // Belum: putih + border abu.
              color: (done || active) ? AppColors.navy : Colors.white,
              border: active
                  ? Border.all(color: AppColors.gold, width: 2.5)
                  : done
                      ? null
                      : Border.all(color: AppColors.slate200, width: 1.5),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.25),
                        blurRadius: 6,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: done
                ? const Icon(Icons.check_rounded,
                    size: 14, color: Colors.white)
                : active
                    ? Center(
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.gold,
                          ),
                        ),
                      )
                    : null,
          ),
          const SizedBox(height: 5),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              height: 1.25,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active
                  ? AppColors.navyDark
                  : done
                      ? AppColors.slate600
                      : AppColors.slate400,
            ),
          ),
        ],
      ),
    );
  }
}
