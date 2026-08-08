# Case 10 — Prompt (bagian zasha_mobile / Flutter pelanggan)

> Lihat juga file case-10 di `zasha-app`.

## Root cause

`jastip_category_row.dart` — method `_look` (class `_CategoryTile`)
hardcode `IconData` berdasarkan `kategori?.slug`, sama sekali tidak
membaca field gambar dari backend.

## Tugas

1. Cek `JastipKategoriItem` (`jastip_models.dart`) — parsing
   `icon_image_url` dari JSON, tambahkan kalau belum ada.
2. `jastip_category_row.dart` — `_CategoryTile.build()`: kalau
   `kategori.iconImageUrl` tidak null, render `Image.network(...)` (atau
   `CachedNetworkImage` kalau sudah dipakai pola serupa di proyek ini)
   pengganti `Icon(...)`, shape squircle sama (62x62, radius 21). Kalau
   null → FALLBACK ke `_look` (Material Icon) — jangan hapus fallback.
3. Tile "Semua" (kategori `null`) TETAP `Icons.grid_view_rounded`, tidak
   ada gambar upload untuk tile ini.
4. State `active` (warna aksen background) tetap boleh berubah di
   belakang gambar (opacity, bukan tint ke gambar).
