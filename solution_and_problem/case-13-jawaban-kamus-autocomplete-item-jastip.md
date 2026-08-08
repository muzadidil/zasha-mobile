# Case 13 — Jawaban (bagian zasha_mobile / Flutter pelanggan)

Tanggal: 8 Agustus 2026 — commit `f777181`

## Implementasi

- `lib/core/api/endpoints.dart` — tambah `jastipItemKamus`.
- `lib/features/pelanggan/order/data/jastip_kamus_repository.dart` (baru)
  — pola sama `PlacesRepository` tapi TANPA session token. Exception
  ditelan (return `[]`) — autocomplete gagal bukan error yang perlu
  ditampilkan ke pelanggan.
- `lib/features/pelanggan/order/widgets/jastip_item_autocomplete_field.dart`
  (baru) — widget field mandiri pakai `CompositedTransformTarget`/
  `OverlayEntry` untuk overlay saran + `Timer` debounce 350ms manual.
  **Overlay custom dipilih (bukan `Autocomplete<T>` bawaan)** karena field
  ini hidup di dalam `Row` sempit (tabel rincian item), widget bawaan
  Flutter mengasumsikan lebar penuh.
- `order_form_content.dart` — `_buildLokasiItemRow()`: `TextField` polos
  untuk `namaCtrl` diganti `JastipItemAutocompleteField`. Method ini
  dipakai baik untuk `_firstPickupItems` maupun `_extraPickups[i].items`
  — 1 edit otomatis berlaku untuk SEMUA titik pickup. Pilih 1 saran →
  isi `row.hargaCtrl.text` + `row.hargaSatuan` (tetap bisa diedit manual).

## Yang TIDAK diubah

`_buildPickupItemsPayload()` — tetap baca dari controller yang sama,
tidak peduli hasil ketik manual atau pilih autocomplete. App mitra tidak
disentuh (autocomplete cuma relevan saat pelanggan POST order).

## Verifikasi

Tidak ada Flutter SDK di environment eksekusi untuk build — kode ditulis
mengikuti pola existing, **belum divalidasi jalan end-to-end**.

## File yang diubah

```
lib/core/api/endpoints.dart
lib/features/pelanggan/order/data/jastip_kamus_repository.dart (baru)
lib/features/pelanggan/order/widgets/jastip_item_autocomplete_field.dart (baru)
lib/features/pelanggan/order/widgets/order_form_content.dart
```

Commit: `f777181`
