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
/// Animasi implicit-only (AnimatedContainer + AnimatedSwitcher) — tidak
/// pakai AnimationController supaya ringan.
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: List.generate(labels.length * 2 - 1, (i) {
            // Index genap = dot tahap, index ganjil = garis penghubung.
            if (i.isOdd) {
              final segmentIdx = i ~/ 2;
              final filled = segmentIdx < active;
              return Expanded(
                child: AnimatedContainer(
                  duration: _animDuration,
                  curve: Curves.easeInOut,
                  height: 3,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: filled ? AppColors.gold : AppColors.slate200,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }
            final stepIdx = i ~/ 2;
            final done = stepIdx < active;
            final isActive = stepIdx == active;
            return AnimatedContainer(
              duration: _animDuration,
              curve: Curves.easeInOut,
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: (done || isActive) ? AppColors.gold : AppColors.slate200,
                border: isActive
                    ? Border.all(color: AppColors.navy, width: 2)
                    : null,
              ),
              child: done
                  ? const Icon(Icons.check, size: 13, color: AppColors.navyDark)
                  : Text(
                      '${stepIdx + 1}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color:
                            isActive ? AppColors.navyDark : AppColors.slate400,
                      ),
                    ),
            );
          }),
        ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: _animDuration,
          child: Text(
            _isMultiPickup
                ? (active >= labels.length
                    ? 'Lokasi ${labels.length}/${labels.length} — Selesai'
                    : 'Lokasi ${active + 1}/${labels.length} — ${labels[active]}')
                : 'Tahap ${active + 1}/2 — ${labels[active]}',
            key: ValueKey(active),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ),
      ],
    );
  }
}
