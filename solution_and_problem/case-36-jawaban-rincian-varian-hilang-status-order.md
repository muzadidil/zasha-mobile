# Case 36 — Jawaban (harga varian hilang di layar status order jastip produk)

**Repo**: zasha_mobile. Dikerjakan langsung atas laporan user (screenshot
bertahap: detail produk → checkout sempurna → layar "Menghubungi toko…"
harga varian hilang).

## Masalah

Order jastip produk toko dengan varian berbayar (mis. "Oreo Crumble
Variant: M Large +Rp25.000") — checkout sudah benar tampilkan Rp25.000,
tapi begitu masuk layar status order ("Menghubungi toko…" / nego /
sepakat / berjalan), kartu "Ringkasan Pesanan" balik menampilkan harga
dasar produk saja (Rp5.000), seolah varian tidak pernah dipilih.

## Root Cause

`lib/features/pelanggan/jastip/jastip_order_screen.dart`:

- `_buildOrderSummaryCard()` (dipakai di tahap "mencari"/"menunggu
  kurir") menghitung harga per-item dengan `item.harga * item.qty` —
  tidak menjumlahkan `item.varians[].tambahHarga` sama sekali.
- `_extractProdukTotal()` (dipakai untuk baris "Harga produk" + "Total"
  di kartu ongkir pada nego/sepakat/berjalan) punya bug yang sama.
- Hanya `_RincianItemRow` (dipakai `_RincianPesananCard` di sepakat/
  berjalan) yang sudah benar menghitung `item.harga + tambahHargaVarian`.

Jadi rincian varian sebenarnya tidak pernah hilang dari data (`order.rincian`
tetap membawa `varians[]` lengkap) — cuma 2 dari 3 tempat yang
menampilkannya salah hitung.

## Implementasi

Extract logika `_RincianItemRow` yang sudah benar jadi static helper
`_JastipOrderScreenState._itemSubtotal(item)`:

```dart
static int _itemSubtotal(_ItemVm item) {
  final tambahHargaVarian =
      item.varians.fold<double>(0, (s, v) => s + v.tambahHarga);
  return ((item.harga + tambahHargaVarian) * item.qty).round();
}
```

Dipakai di 3 tempat (disamakan semua):
- `_buildOrderSummaryCard()` — baris harga per-item.
- `_extractProdukTotal()` — total produk untuk kartu ongkir.
- `_RincianItemRow` — diganti dari hitung manual ke panggil helper ini
  (hilangkan duplikasi, bukan behavior baru).

## Verifikasi

- `flutter analyze lib/features/pelanggan/jastip/jastip_order_screen.dart`
  → **No issues found!**
- Belum ditest end-to-end di device — perlu rebuild APK, buat order
  jastip produk dengan varian berbayar, cek rincian tetap tampil benar
  di semua tahap sampai selesai.

## File yang diubah

- `lib/features/pelanggan/jastip/jastip_order_screen.dart`
