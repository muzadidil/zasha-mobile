# Case 07 — Jawaban MASTER SPEC (bagian zasha_mobile / Flutter pelanggan)

Tanggal: 7 Agustus 2026

## Implementasi

- Form order: input rincian item per lokasi, breakdown ongkir live
  (`rincian_ongkir`), polyline preview multi-titik, auto-GPS
  (`_maybeAutoFillJemputOjek`-style).
- `matched_screen.dart`: banner koreksi harga (mencolok, dismiss=auto-accept
  60 detik ATAU edit+kunci — TIDAK ADA tombol tolak), checklist read-only
  status kunjungan lokasi, tampilan PIN handover.
- State lokasi statis (`pickups[]`) dan posisi live mitra dipastikan 2
  slice terpisah — `copyWith` tidak punya parameter `pickups` sama
  sekali, cuma bisa diubah lewat `withPickupItemLocked()`, supaya tidak
  ada jalur polling/live-update yang bisa "reset" data lokasi (kekhawatiran
  eksplisit user, diverifikasi aman secara struktural).

## Belum/di luar scope

Test end-to-end HP fisik belum dilakukan.
