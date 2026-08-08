# Case 03 — Jawaban (bagian zasha_mobile / Flutter pelanggan)

Tanggal: 7 Agustus 2026 — commit `bb986ff`

## Implementasi

- `_PickupItemRow` (nama/qty/harga, 3 `TextEditingController`),
  `_firstPickupItems` (titik pertama) + `_PickupRow.items` (titik
  tambahan).
- `_buildLokasiItemTable()` / `_buildLokasiItemRow()` — tabel 3 kolom +
  tombol "+ Tambah Item" + total per lokasi.
- `_buildDeskripsiCard()` (deskripsi global + toggle Catatan/Tabel lama)
  **disembunyikan** untuk `tipeLokasi=='jastip'` — kategori lain tidak
  berubah.
- `_buildPickupsPayload()` diperluas sertakan `items[]` per titik (hanya
  jalur Jastip); `_cariMitra()` tidak lagi kirim `deskripsi`/`rincian`
  global untuk kategori ini.

## Verifikasi

`dart analyze` bersih.

## File yang diubah

```
lib/features/pelanggan/order/widgets/order_form_content.dart
```

Commit: `bb986ff`
