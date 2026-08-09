# Case 26 — Jawaban (progress bar dinamis jastip, sisi pelanggan)

## Analisa

Riset di prompt (`case-26-prompt-...md`) sudah menemukan akar masalah:
`OrderStepper` (`order_stepper.dart`) hardcode 2 tahap dari `order.status`,
sama sekali tidak melihat `order.pickups`. Widget lain di layar yang sama,
`_buildPickupChecklist` (`matched_screen.dart:1597-1666`), SUDAH dinamis
dan benar — loop per `pickups[i]`, status dari `visitedAt != null`, hanya
render kalau `pickups.length > 1`.

**Pemanggil `OrderStepper` (grep `OrderStepper(`):**
1. `matched_screen.dart:882-885`
2. `order_matched_content.dart:558`

Keduanya menerima objek `BiddingOrder` (`_order`) yang sudah punya field
`pickups` (`List<PickupPoint>?`) — tidak ada pemanggil lain di luar
`zasha_mobile`, jadi menambah parameter opsional baru aman (tidak breaking).

**Definisi "tahap" yang dipakai (disamakan dengan `_buildPickupChecklist`):**
- Mode default (`pickups == null || pickups.length <= 1`): **tidak berubah
  sama sekali** — tetap 2 tahap generik ("Dikerjakan"/"Proses Belanja &
  Antar" → "Selesai"), guard eksplisit `pickups != null && pickups.length > 1`
  sama seperti guard checklist.
- Mode jastip multi-lokasi (`pickups.length > 1`): total tahap = jumlah
  pickup (**tidak** +1 untuk tahap "selesai" terpisah) — mengikuti
  `_buildPickupChecklist` yang murni menandai per-lokasi "Dikunjungi"/"Belum
  dikunjungi" tanpa tahap akhir tambahan. Tahap ke-i dianggap selesai kalau
  `pickups[i].visitedAt != null`; kalau `order.status == selesai`, semua
  tahap dipaksa selesai (order selesai berarti seluruh lokasi sudah
  dikunjungi, walau race-condition data belum sempat sync `visitedAt`
  terakhir).

**Rekomendasi soal duplikasi info (poin 3 di prompt):** tetap dipisah,
TIDAK digabung. `OrderStepper` menampilkan progress ringkas horizontal
(dots + garis, cocok untuk sekilas lihat), `_buildPickupChecklist`
menampilkan detail per-alamat (untuk tahu lokasi mana yang belum). Setelah
perubahan ini keduanya memakai sumber data & definisi tahap yang sama
persis (`pickups[i].visitedAt`), jadi tidak ada lagi angka yang
kontradiktif — cukup itu untuk menyelesaikan bug yang dilaporkan.
Menggabungkan jadi satu widget adalah perubahan struktur UI yang lebih
besar, di luar scope task ini.

## Implementasi

### `lib/features/pelanggan/order/widgets/order_stepper.dart`

- Tambah parameter opsional `final List<PickupPoint>? pickups` (default
  `null`) — tidak breaking untuk pemanggil lain.
- Tambah getter `_isMultiPickup => pickups != null && pickups!.length > 1`.
- `_labels`: kalau `_isMultiPickup`, generate `['Lokasi 1', 'Lokasi 2', ...]`
  sejumlah `pickups.length`; selain itu tetap `[_tahap1Label, 'Selesai']`
  seperti semula.
- `_activeIdx`: kalau `_isMultiPickup`, hitung
  `pickups.where((p) => p.visitedAt != null).length`, atau
  `pickups.length` penuh kalau `status == statusSelesai`; selain itu logic
  lama tidak berubah.
- Teks ringkasan bawah: kalau `_isMultiPickup`, format
  `'Lokasi $active/$total — $label'` (bukan hardcode `/2`), dengan guard
  index supaya tidak out-of-range saat `active == labels.length` (semua
  lokasi selesai) — fallback ke `'Lokasi $total/$total — Selesai'`. Mode
  default tetap `'Tahap ${active+1}/2 — ${labels[active]}'` seperti semula.
- Dot-rendering loop (`List.generate`) tidak diubah — sudah otomatis benar
  untuk N tahap berapa pun karena berbasis `labels.length` dan
  `stepIdx < active` / `stepIdx == active`.

### Pemanggil (pass `pickups` dari order yang sudah ada)

`matched_screen.dart:882-886`:
```diff
 OrderStepper(
   status: _order.status,
   kategoriNama: _order.kategori.nama,
+  pickups: _order.pickups,
 ),
```

`order_matched_content.dart:558`:
```diff
-OrderStepper(status: _order.status, kategoriNama: _order.kategori.nama),
+OrderStepper(
+  status: _order.status,
+  kategoriNama: _order.kategori.nama,
+  pickups: _order.pickups,
+),
```

## Verifikasi

- `flutter analyze` pada 3 file yang diubah: **No issues found!**
- Tidak ada perubahan backend, tidak ada perubahan signature yang
  breaking (parameter baru opsional, default `null` → perilaku lama
  persis sama untuk semua pemanggil existing yang tidak pass `pickups`
  eksplisit, dan untuk kedua pemanggil yang sekarang pass `pickups`,
  guard `_isMultiPickup` menjaga perilaku `pickups.length <= 1` tetap
  identik dengan sebelumnya).
- Tidak sempat dijalankan di emulator/device (tidak ada environment
  Flutter run di sesi ini) — verifikasi murni lewat `flutter analyze` +
  pembacaan logic manual (index bounds untuk kasus "semua lokasi selesai"
  sudah di-guard eksplisit).

## File yang diubah

- `lib/features/pelanggan/order/widgets/order_stepper.dart`
- `lib/features/pelanggan/order/matched_screen.dart`
- `lib/features/pelanggan/order/widgets/order_matched_content.dart`

## Commit

Belum di-commit — sesuai batasan task, git tidak disentuh (add/commit/push)
kecuali user konfirmasi ulang kebijakan git untuk task ini.
