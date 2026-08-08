# Fix: UI "+ Tambah Alamat Jemput" tidak muncul untuk kategori Jasa Titip

> Ditemukan 7 Agustus 2026 lewat screenshot user — testing form order kategori
> "Jasa Titip" (id 22) di app pelanggan, TIDAK ADA tombol "+ Tambah Alamat
> Jemput" sama sekali. Backend sudah dites via curl langsung dan TERBUKTI
> jalan (order test #850, kirim 2 titik pickup, tersimpan benar) — jadi ini
> murni bug UI, bukan backend.

## Root cause

Kategori "Jasa Titip" (id 22) sudah punya `tipe_lokasi: "jastip"` di
database (fitur 3-titik Ojek/Jastip yang sudah lebih dulu jalan, lihat
`order_form_content.dart` baris ~907-915 dan commit terkait 6 Agustus 2026).

Karena `cat.tipeLokasi != null`, form order render **`_buildTitikLokasiCard()`**
(kartu 2-kolom "Tempat Beli" / "Antar Ke (Pelanggan)") — BUKAN
**`_buildPickupCard()`** (kartu lama, 1-kolom "Alamat Pickup").

Tapi UI "+ Tambah Alamat Jemput" untuk fitur multi-pickup (commit `43cd623`,
7 Agustus 2026) ditaruh di `_buildPickupCard()` — kartu yang **sudah tidak
lagi dirender** untuk kategori dengan `tipe_lokasi != null` seperti Jasa
Titip. Ada komentar eksplisit di kode (baris ~907-910) yang bilang kategori
`tipeLokasi != null` "TIDAK BOLEH lagi render `_buildPickupCard()` sama
sekali" — jadi fitur kemarin ditaruh di kartu yang memang sengaja dimatikan
untuk kategori ini.

## Yang perlu dicek & diputuskan

1. Kategori mana saja yang punya `tipe_lokasi != null` vs `butuh_alamat_pickup
   && tipe_lokasi == null`? (dari hasil `GET /v1/kategoris` kemarin: "Jasa
   Titip"=jastip, "OJEK"/"OJEK Ukhti"=ojek, keduanya `tipe_lokasi` terisi.
   "Travel"/"Charter mobil" = `butuh_alamat_pickup=true` tapi `tipe_lokasi:
   null`.)
2. Fitur multi-pickup ini ditujukan untuk kategori **Jastip** — yang di
   production SEKARANG sudah tipe_lokasi='jastip', bukan lagi jalur lama.
   Artinya UI-nya harus dipindah/ditambah ke `_buildTitikLokasiCard()`
   (field "Tempat Beli"), BUKAN `_buildPickupCard()`.
3. Backend sudah siap menerima field `jemput_alamat/jemput_lat/jemput_lng`
   (titik pertama, sudah dipakai `_buildTitikLokasiCard()`) + `pickups[]`
   (titik tambahan, sudah ada dari commit kemarin) — kemungkinan besar tidak
   perlu ubah backend sama sekali, murni pindah lokasi UI di Flutter.

## Tugas

Pindahkan/tambahkan UI "+ Tambah Alamat Jemput" (list dinamis titik jemput
tambahan, map picker per baris, tombol hapus) ke dalam
`_buildTitikLokasiCard()`, khusus di bagian "Tempat Beli" (jemput) — jangan
sentuh bagian "Antar Ke (Pelanggan)" (itu titik tujuan, selalu 1, tidak
multi). Kode `_extraPickups` state dan `_buildPickupsPayload()` dari commit
`43cd623` kemungkinan bisa di-reuse langsung, cuma dipindah tempat render +
disambungkan ke payload yang dipakai jalur `tipeLokasi != null` (yang kirim
`jemput_alamat/jemput_lat/jemput_lng`, bukan `alamat_pickup*`).

Setelah selesai, tulis hasil analisa/kerja ke `jawaban/` (lihat instruksi
folder di `prompts/jastip-multi-alamat-form-biasa.md` kalau perlu diingat
lagi caranya), sertakan commit hash.
