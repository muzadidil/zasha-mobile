# Case 03 — Prompt (bagian zasha_mobile / Flutter pelanggan)

> Lihat juga file case-03 di `zasha-app` (skema DB + endpoint) dan
> `zasha_mitra` (UI koreksi harga mitra).

## Tugas (bagian Flutter pelanggan)

1. Ubah tabel "Catatan untuk Mitra" existing (2 kolom, global 1 order)
   jadi tabel PER TITIK LOKASI, 3 kolom (nama item, qty, harga satuan),
   ditempel di bawah tiap baris "Tempat Beli" di kartu
   `_buildTitikLokasiCard()`. Total baris = qty × harga (auto), total per
   lokasi ditampilkan juga.
2. Hapus (sembunyikan) untuk kategori `tipeLokasi=='jastip'`: field
   `deskripsi` global + toggle mode "Catatan" (teks bebas) + tabel 2-kolom
   lama. Kategori lain TIDAK berubah.
3. Baris "Antar Ke (Pelanggan)" TIDAK butuh rincian item.

## Aturan main

`harga_ajuan` TIDAK dipengaruhi total rincian item — tetap input
terpisah.
