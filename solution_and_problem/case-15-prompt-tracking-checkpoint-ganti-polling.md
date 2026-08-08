# Case 15 — Prompt (bagian zasha_mobile / Flutter pelanggan)

> Lihat juga file case-15 di `zasha-app` (endpoint/event) dan
> `zasha_mitra` (tombol baru). Cuma untuk kategori Jastip multi-lokasi.

## Tugas (bagian Flutter pelanggan)

`matched_screen.dart`/`order_matched_content.dart` — sekarang subscribe
`MitraLocationUpdated` real-time terus-menerus (lihat kode existing,
`_order.mitraLocation`). Untuk order Jastip multi-lokasi, TAMBAH listener
event baru dari checkpoint (lihat file case-15 zasha-app untuk nama event
pastinya):

1. Saat terima event "Menuju Lokasi N" — peta re-center SEKALI ke titik
   yang ditentukan (lihat file case-15 zasha-app, masih perlu klarifikasi
   titik tengah vs posisi mitra apa adanya) — bukan animasi kontinu, cukup
   1 kali pindah kamera.
2. Saat terima event "Sudah di Lokasi N" (check-in, event Pusher-nya
   mungkin sudah ada dari Case 03/07 — cek dulu) — peta update posisi
   mitra ke koordinat lokasi N (statis, sudah diketahui dari
   `pickups[].lat/lng`).

Order Ojek/Umum — TIDAK berubah, tetap pakai `MitraLocationUpdated`
real-time seperti sekarang.

## Yang BELUM diputuskan

Lihat file case-15 zasha-app § "Yang BELUM diputuskan".
