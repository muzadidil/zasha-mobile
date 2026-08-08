# Case 14 — Prompt (bagian zasha_mobile / Flutter pelanggan)

> ⚠️ PERUBAHAN SENSITIF. Lihat juga file case-14 di `zasha-app` (backend)
> dan `zasha_mitra`.

## Tugas (bagian Flutter pelanggan)

Kartu PIN di `matched_screen.dart`/`order_matched_content.dart` (sudah
ada `_pinCardValue()`/`_isHandoverPinContext()` dari case 08) — TAMBAH
kondisi baru untuk kategori jastip/ojek status `sepakat`: caption ganti
jadi "Sebut ke mitra saat ketemu" tapi TETAP tampilan-saja.

**VERIFIKASI dulu** asumsi: apakah pelanggan memang TIDAK PERNAH input
PIN di app manapun (PIN pertama cuma diinput MITRA)? Kalau benar,
kemungkinan besar TIDAK ADA perubahan yang dibutuhkan di sisi Flutter
pelanggan — jangan asumsi, cek dulu sebelum ubah kode.
