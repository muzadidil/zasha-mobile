# Case 10 — Jawaban (bagian zasha_mobile / Flutter pelanggan)

## Implementasi

1. `jastip_models.dart` — `JastipKategoriItem`: tambah field
   `iconImageUrl`, parsing dari `json['icon_image_url']` (pakai helper
   `_nonEmptyString` yang sudah ada).
2. `jastip_category_row.dart` — `_CategoryTile.build()`: kalau
   `kategori.iconImageUrl` tidak null, render `CachedNetworkImage`
   (62x62, `ClipRRect` radius 21) dengan `placeholder`/`errorWidget`
   fallback ke `Icon` (`_look`). Kalau null → langsung `Icon` seperti
   semula. Tile "Semua" tetap `Icons.grid_view_rounded`. Background aksen
   warna tidak diubah. Import `cached_network_image` (sudah dipakai
   proyek ini di `jastip_produk_grid.dart`, ikut konvensi yang ada).

## Verifikasi

`flutter analyze` — No issues found. Tidak sempat build/run app.

## Belum di-commit

Working tree `zasha_mobile` sudah punya banyak perubahan lain yang tidak
terkait task ini — eksekutor tidak membuat commit git. File yang disentuh
persis 2 file di atas.

## File yang diubah

```
lib/features/pelanggan/jastip/domain/jastip_models.dart
lib/features/pelanggan/jastip/widgets/jastip_category_row.dart
```
