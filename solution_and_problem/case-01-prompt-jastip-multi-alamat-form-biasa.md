# Case 01 — Prompt (bagian zasha_mobile / Flutter pelanggan)

> Lihat juga `zasha-app/solution_and_problem/zasha-app/case-01-prompt-jastip-multi-alamat-form-biasa.md`
> untuk konteks lengkap fitur & keputusan bisnis (backend).

## Tugas (bagian Flutter pelanggan)

UI: list dinamis **"+ Tambah Alamat Jemput"** di `order_form_content.dart`
(`OrderFlowScreen`/`OrderFormContent`), tiap baris 1 map picker — ikuti
pola UI list dinamis yang sudah ada di form (rincian item per baris).

Kirim titik-titik ini ke backend (`bidding_repository.dart` /
`createOrder()`) sebagai field `pickups[]`.

## Aturan main

- Jangan ubah UI final yang sudah jadi, kecuali nambah UI baru khusus
  untuk fitur ini.
- Order 1-toko lama (satu titik jemput) harus tetap jalan persis seperti
  sekarang — payload wire format identik kalau cuma 1 titik.
