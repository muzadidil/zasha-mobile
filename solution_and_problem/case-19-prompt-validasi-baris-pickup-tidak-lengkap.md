# Case 19 — Validasi Baris Pickup Tidak Lengkap (Silent Data Loss)

## Latar belakang

Ditemukan 8 Agustus 2026 dari investigasi order production (`harga_ajuan`
648.200, `pickups: null` walau user yakin isi 3 lokasi). Root cause
kemungkinan besar: baris "+ Tambah Alamat Jemput" (`_extraPickups`) di
`order_form_content.dart` bisa TERLIHAT terisi (`alamat` ada teksnya) tapi
`lat`/`lng` tetap `null` — misal user ketik di kotak pencarian tapi tidak
tap salah satu saran dropdown (`GooglePickupMapPickerScreen`, cuma
`_confirm()` yang benar-benar mengembalikan `lat`/`lng`, ketikan mentah di
`_searchCtrl` tidak otomatis jadi koordinat).

`_buildPickupsPayload()` (`order_form_content.dart` baris ~820) SKIP diam-
diam baris yang `lat`/`lng`-nya null:
```dart
for (final row in _extraPickups) {
  if (row.alamat == null || row.lat == null || row.lng == null) continue;
  ...
}
```
Tidak ada validasi/peringatan ke user kalau ini terjadi — order tetap bisa
disubmit dengan titik yang hilang tanpa sepengetahuan pelanggan.

## Tugas

1. **`_isFormValid`** (atau validasi setara sebelum tombol "Cari Mitra"
   aktif) — untuk kategori `tipeLokasi=='jastip'`, cek SETIAP baris di
   `_extraPickups` yang SUDAH ditambahkan (row exists di list) — kalau ada
   baris dengan `alamat != null` (user sudah interaksi) TAPI
   `lat == null || lng == null` (belum confirm lewat picker) → tombol
   "Cari Mitra" **TERKUNCI**, tampilkan pesan jelas per baris (mis. label
   merah "Belum pilih lokasi dari daftar" di bawah baris yang bermasalah).
2. **`GooglePickupMapPickerScreen`** — pertimbangkan UX tambahan: kalau
   user ketik text di search box TAPI belum tap saran apapun, lalu tekan
   tombol "Konfirmasi"/back — beri prompt "Pilih salah satu lokasi dari
   daftar dulu" alih-alih diam-diam kembali dengan hasil kosong/lama.
3. **`_pickExtraPickupLocation()`** — pastikan kalau `Navigator.pop`
   result `null` (user cancel/back tanpa confirm), baris TETAP di state
   "belum lengkap" (bukan silently retain alamat lama yang salah) — cek
   dulu kode existing sudah begini atau belum.

## Yang BELUM diputuskan — tanya user kalau perlu

- Kalau ternyata root cause SEBENARNYA beda dari dugaan di atas (misal
  bug lain yang belum ketemu), laporkan balik dengan temuan aktual
  sebelum nulis fix — JANGAN asumsi dugaan investigasi ini 100% benar,
  ini best-effort dari trace kode tanpa akses device log langsung.

## Cara balas — WAJIB

Tulis ke `case-19-jawaban-validasi-baris-pickup-tidak-lengkap.md`
(folder sama), commit hash. Update
`zasha-app/solution_and_problem/README.md`.
