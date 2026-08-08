# Case 14 — Jawaban (bagian zasha_mobile / Flutter pelanggan)

Tanggal: 8 Agustus 2026

## Implementasi

- **`bidding_order.dart`** — `OrderKategori` tambah field `tipeLokasi` +
  getter `isJastipAtauOjek` (sama pola dengan mitra).
- **`matched_screen.dart` / `order_matched_content.dart`** — **TIDAK
  diubah**. Asumsi di prompt diverifikasi benar: PIN pertama SUDAH
  tampilan-saja read-only sejak awal (pelanggan tidak pernah input PIN),
  caption sudah "Sebut ke mitra saat ketemu" untuk PIN pertama (beda dari
  handover yang captionnya "Sebutkan PIN ini ke mitra saat barang
  diserahkan"), dan `_pinCardValue()` murni render string apa adanya
  tanpa asumsi panjang. Tidak ada perubahan yang dibutuhkan.

## File yang diubah

```
lib/features/pelanggan/order/domain/bidding_order.dart
```
