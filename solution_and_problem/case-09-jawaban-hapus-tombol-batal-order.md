# Case 09 — Jawaban (bagian zasha_mobile / Flutter pelanggan)

## Implementasi — flag baru `AppConfig.tampilkanTombolBatalOrder` (default `false`)

1. `lib/core/config/app_config.dart` — tambah
   `static const bool tampilkanTombolBatalOrder = false;`.
2. `order_detail_screen.dart` — `_canCancel` di-AND dengan flag. Tombol
   "Batalkan Order" di bottom bar otomatis hilang.
3. `order_bidding_content.dart` — tombol teks "Batalkan pencarian"
   (step searching/offers, host produksi `OrderFlowScreen`) dibungkus flag.
4. `order_flow_screen.dart` — back-button di step searching/offers
   sebelumnya trigger `_confirmCancelSearch`. Sekarang no-op kalau flag
   mati — tidak ada jalur tersembunyi cancel lewat back button.
5. `jastip_order_screen.dart` — 3 titik tombol batal (`_CancelButton`
   status mencari & menunggu-kurir, `TextButton` status nego) semua
   dibungkus flag.
6. `riwayat_screen.dart` — `canCancel` di `_openActionSheet` di-AND
   dengan flag.

## Diaudit tapi TIDAK diubah (bukan tombol cancel order sungguhan)

- `form_order_screen.dart` — dead code, route `/form` sudah dialihkan ke
  `OrderFlowScreen`, tidak reachable dari UI produksi.
- `matched_screen.dart` — semua kata "Batal" adalah tombol dialog
  (batalkan kunci-harga / tutup dialog), bukan cancel-order.
- FAQ/ToS (`assets/legal/*.md`, `syarat_screen.dart`) — dibiarkan apa
  adanya, substansi masih benar (backend tetap mendukung).

## Verifikasi

`flutter analyze` — no issues found.

## Cara mengaktifkan kembali

Set `AppConfig.tampilkanTombolBatalOrder = true`, lalu (opsional)
kembalikan `_confirmCancelSearch` tanpa syarat di `order_flow_screen.dart`.

## Catatan

Sesi eksekutor sempat lapor "bukan git repository" (salah, repo ada) —
dikoreksi & commit dilakukan oleh koordinator: **`dc3e3fd`**.

## File yang diubah

```
lib/core/config/app_config.dart
lib/features/pelanggan/order/order_detail_screen.dart
lib/features/pelanggan/order/widgets/order_bidding_content.dart
lib/features/pelanggan/order/order_flow_screen.dart
lib/features/pelanggan/jastip/jastip_order_screen.dart
lib/features/pelanggan/riwayat/riwayat_screen.dart
```

Commit: `dc3e3fd`
