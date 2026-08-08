# Case 13 — Prompt (bagian zasha_mobile / Flutter pelanggan)

> Lihat juga file case-13 di `zasha-app` (skema DB + endpoint).

## Tugas

Di `order_form_content.dart` (field nama item rincian per lokasi, dari
case 03) — ganti `TextField` nama item jadi widget autocomplete (cek dulu
apakah ada autocomplete lain yang sudah dipakai di app ini, biar
konsisten pola UI-nya) — panggil endpoint kamus dengan debounce (300-500ms,
jangan API call tiap ketikan huruf). Pilih 1 hasil → auto-fill field harga
satuan (pelanggan tetap bisa edit manual setelahnya, bukan read-only).
