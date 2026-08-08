# Case 08 — Jawaban Koreksi Ke-2 (bagian zasha_mobile / Flutter pelanggan) — FINAL

Tanggal: 7 Agustus 2026 — commit `78028a9`

## Bug turunan ditemukan & diperbaiki (bukan dari prompt, ditemukan saat investigasi)

Desain lama reuse kolom `pin` — kartu PIN di **dua** layar
(`matched_screen.dart` dan kembarannya `order_matched_content.dart`,
dipakai `OrderFlowScreen`) selalu menampilkan `order.pin`, yang sebelumnya
di-overwrite backend saat handover PIN di-generate. Karena backend
sekarang TIDAK LAGI overwrite `pin`, tampilan lama akan salah menampilkan
PIN pertama yang sudah expired alih-alih PIN handover yang benar.

## Perbaikan (kedua file, helper `_isHandoverPinContext()` + `_pinCardValue()`)

- `BiddingOrder` (domain model) — field baru `pinHandover` (parsing
  `pin_handover`), ditambahkan ke constructor/fromJson/copyWith/
  `withPickupItemLocked()`.
- Kartu PIN pilih sumber sesuai konteks: order Jastip multi-lokasi
  (`pickups.length > 1`) & status `berjalan` → tampilkan `pinHandover`;
  selain itu → tampilkan `pin` seperti biasa. Caption ikut menyesuaikan.

## Verifikasi

`dart analyze` bersih. **TERVERIFIKASI LANGSUNG dari kode oleh koordinator**
— `_pinCardValue()` sudah benar (baca `bidding_order.dart` &
`order_matched_content.dart`).

## Catatan housekeeping

Beberapa file uncommitted lain (`endpoints.dart`, `pusher_service.dart`,
`places_repository.dart`, `form_order_screen.dart`,
`order_bidding_content.dart`) BUKAN bagian perubahan task ini — sengaja
tidak di-commit di sini (kerjaan sesi lain yang belum di-commit).

## File yang diubah

```
lib/features/pelanggan/order/domain/bidding_order.dart
lib/features/pelanggan/order/matched_screen.dart
lib/features/pelanggan/order/widgets/order_matched_content.dart
```

Commit: `78028a9`
