# Fix — UI "+ Tambah Alamat Jemput" Tidak Muncul untuk Jasa Titip

Tanggal: 7 Agustus 2026 (lanjutan sesi sebelumnya)
Sumber tugas: `prompts/fix-multi-pickup-ui-salah-kartu.md`

## Root cause (dikonfirmasi, sama dengan diagnosis di prompt)

Kategori "Jasa Titip" (id 22) sudah migrasi ke `tipe_lokasi: 'jastip'`
(fitur 3-titik yang lebih baru). Karena `cat.tipeLokasi != null`, form order
render `_buildTitikLokasiCard()` (kartu 2-kolom "Tempat Beli" / "Antar Ke")
— bukan `_buildPickupCard()` (kartu lama 1-kolom).

Fitur multi-pickup dari commit `43cd623` (7 Agustus 2026, sesi sebelumnya)
ditaruh di `_buildPickupCard()`, kartu yang sengaja TIDAK dirender lagi
untuk kategori `tipeLokasi != null` (ada guard `if/else if` eksplisit di
`build()`). Hasilnya: tombol "+ Tambah Alamat Jemput" tidak pernah muncul
untuk Jasa Titip di production.

Backend **tidak bermasalah** — `BiddingService::createOrder()` menerima
`$data['pickups']` independen dari `tipe_lokasi` kategori (dicek ulang di
`app/Services/BiddingService.php` baris 172-198 & 266-280), jadi curl test
manual (order #850) memang bisa sukses walau field `jemput_*` dan `pickups`
dikirim bersamaan.

## Perbaikan yang dilakukan

Murni perubahan Flutter, **tidak ada perubahan backend**:

1. **`_buildTitikLokasiCard()`** — tambah render `_extraPickups` (list
   dinamis) + tombol "+ Tambah Alamat Jemput" di bagian "Tempat Beli",
   HANYA untuk `tipeLokasi == 'jastip'` (gate `if (tipeLokasi == 'jastip')`).
   Bagian "Antar Ke (Pelanggan)" di bawahnya tidak disentuh sama sekali —
   sesuai instruksi, titik antar selalu 1.
2. **`_buildPickupsPayload()`** — sebelumnya selalu ambil titik pertama dari
   `_pickupAlamat/_pickupLat/_pickupLng` (field kartu lama). Sekarang
   deteksi jalur aktif: kalau `cat.tipeLokasi == 'jastip'`, titik pertama
   diambil dari `_jemputAlamat/_jemputLat/_jemputLng` (field "Tempat Beli"
   di kartu baru) — `_extraPickups` tetap list yang sama untuk kedua jalur.
3. **`_isFormValid`** — tambah validasi: kalau `tipeLokasi == 'jastip'` dan
   ada baris `_extraPickups` yang belum lengkap (lat/lng masih null), tombol
   "Cari Mitra" tetap terkunci — sama aturan dengan jalur legacy
   `butuhAlamatPickup`.
4. **`_cariMitra()`** — kondisi kirim `pickups` diperluas dari
   `needsPickup ? ... : null` jadi `(needsPickup || tipeLokasi == 'jastip') ? ... : null`.
5. **`_pickCategory()`** — tambah `_extraPickups.clear()` saat pelanggan
   pindah dari kategori `tipeLokasi=='jastip'` ke kategori lain (sebelumnya
   cuma di-clear kalau pindah dari `butuhAlamatPickup`, jadi baris tambahan
   dari Jasa Titip bisa nyangkut kalau user ganti ke kategori lain lalu
   balik lagi).

`_buildPickupCard()` (kartu lama) TIDAK diubah/dihapus — tetap dipakai apa
adanya untuk kategori legacy `butuh_alamat_pickup=true` yang belum migrasi
ke `tipe_lokasi` (kalau masih ada), fitur multi-pickup di kartu itu tetap
jalan seperti sebelumnya untuk kasus itu.

## Verifikasi

- `dart analyze lib/features/pelanggan/order/widgets/order_form_content.dart`
  — **bersih, tidak ada error/warning**.
- Tidak sempat test manual di device/emulator (di luar kapasitas environment
  ini) — **rekomendasi: build APK baru, test kategori "Jasa Titip" end-to-end**
  (tambah 2+ titik "Tempat Beli", submit, cek order tersimpan dengan
  `pickups` terisi di response `GET /bidding/orders/{uuid}`).

## File yang diubah

```
zasha_mobile/lib/features/pelanggan/order/widgets/order_form_content.dart
```

Commit: `zasha_mobile` — `37fab1f` "Fix: move multi-pickup UI to Tempat Beli card for Jastip tipe_lokasi"

(Catatan: `pubspec.lock` dan file plugin registrant Windows/macOS ikut
berubah saat `dart analyze` dijalankan (bump versi dependency transitive)
— sengaja TIDAK di-commit karena tidak terkait fix ini.)
