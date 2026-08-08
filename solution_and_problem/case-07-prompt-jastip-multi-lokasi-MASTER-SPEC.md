# Case 07 — Prompt MASTER SPEC (bagian zasha_mobile / Flutter pelanggan)

> Lihat juga file case-07 di `zasha-app` (backend lengkap) dan
> `zasha_mitra`. ⚠️ Bagian PIN di §6 aslinya SUDAH DIREVISI Case 08.

## Alur Pelanggan (form order)

1. Buka Jastip → field "alamat sekarang" auto-GPS (reuse pola
   `_maybeAutoFillJemputOjek` yang sudah jalan di Ojek).
2. Tambah lokasi (map picker) → isi rincian item lokasi itu (nama, qty,
   harga satuan). Tiap lokasi tampilkan subtotal belanja + rincian ongkir
   kontribusi lokasi itu (live).
3. Ongkir total ter-update LIVE tiap tambah/hapus/pindah lokasi (pakai
   `JastipMultiWarungOngkirService::hitung()` penuh via
   `EstimasiHargaController`, BUKAN cuma `anchor()`).
4. Tampilkan rincian ongkir final per-lokasi + total. Pelanggan bisa edit
   bebas sebelum submit.
5. Polyline preview rute sebelum order dibuat (sama seperti Ojek).
6. Tombol "Cari Mitra Jastip" → submit, `harga_ajuan` = total ongkir hasil
   hitungan (tetap editable, sesuai perilaku existing).

## Selama Order Berjalan

- **Titik lokasi (jemput A/B/pelanggan) HARUS immutable** selama order
  berjalan — TIDAK BOLEH ikut ter-refresh akibat polling posisi mitra.
  State lokasi statis dan state posisi live mitra HARUS 2
  state/provider Riverpod yang benar-benar terpisah.
- Notifikasi koreksi harga dari mitra: **TIDAK ADA tombol tolak** — cuma
  (a) diam → auto-accept 60 detik, atau (b) edit+kunci manual. Tampilan
  peringatan HARUS mencolok (banner/dialog, bukan cuma badge biasa).
- Serah terima akhir: lihat Case 08 untuk mekanisme PIN handover final
  (BUKAN "swipe tanpa PIN sama sekali" seperti draft asli).
