# Case 01 — Jawaban (bagian zasha_mobile / Flutter pelanggan)

Tanggal: 7 Agustus 2026

## Implementasi (commit `43cd623`)

- **`order_form_content.dart`**:
  - State baru `_extraPickups` (`List<_PickupRow>`) — titik ke-2 dst.
    Titik pertama tetap `_pickupAlamat/_pickupLat/_pickupLng` (tidak diubah).
  - `_buildPickupCard()` — render baris tambahan + tombol
    "+ Tambah Alamat Jemput" (max 10 total), pola sama persis "+ Tambah
    baris" di tabel rincian item yang sudah ada. Tiap baris pakai
    `GooglePickupMapPickerScreen` yang sama, ada tombol hapus (×).
  - `_isFormValid` — baris tambahan wajib lengkap (alamat+lat+lng)
    sebelum tombol "Cari Mitra" aktif.
  - `_buildPickupsPayload()` — gabungkan titik pertama + `_extraPickups`
    valid jadi 1 list.
- **`bidding_repository.dart`** — `createOrder()` terima parameter
  opsional `pickups`, HANYA dikirim kalau totalnya > 1 (order 1 titik =
  payload wire format identik dengan sebelum fitur ini).

## Verifikasi

`dart analyze` bersih, tidak ada error.

## File yang diubah

```
lib/features/pelanggan/order/widgets/order_form_content.dart
lib/features/pelanggan/order/data/bidding_repository.dart
```

Commit: `43cd623` — "Add \"+ Tambah Alamat Jemput\" dynamic list to jastip order form"
