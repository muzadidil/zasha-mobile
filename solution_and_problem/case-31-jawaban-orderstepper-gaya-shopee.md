# Case 31 — Jawaban (restyle `OrderStepper` gaya Shopee, tetap dinamis)

**Repo**: zasha_mobile SAJA. Tidak ada perubahan `jastip_order_screen.dart`
(`_JastipTimeline`/`_StageNode` — murni referensi, tidak disentuh).

## Analisa (sebelum eksekusi)

1. Dibaca lengkap `_JastipTimeline` (`jastip_order_screen.dart:1486-1543`)
   dan `_StageNode` (`:1545-1625`, termasuk styling teks label yang belum
   sempat terbaca di eksplorasi awal prompt).
2. Dikonfirmasi **kedua class privat** (prefix `_`) ke
   `jastip_order_screen.dart` — tidak bisa di-import/re-use langsung dari
   `order_stepper.dart`. Solusi: duplikasi kecil visual `_StageNode`
   sebagai widget baru `_OrderStepNode` di file `order_stepper.dart`
   sendiri (bukan dependency lintas file ke class privat).
3. Dicek 2 titik pemanggil (`order_matched_content.dart:558-562`,
   `matched_screen.dart:882-886`) — keduanya menaruh `OrderStepper` di
   dalam `Column` biasa dengan `SizedBox(height: 14)` sebagai spacer
   SESUDAH-nya, **tidak ada** height/constraint hardcoded yang
   mengasumsikan tinggi widget lama (garis tipis ~22px). Widget baru
   (lingkaran 26px + label 2 baris di bawahnya, total ~50px) aman
   ditempatkan tanpa perlu ubah parent.
4. Rencana dilaporkan sebelum eksekusi (lihat riwayat percakapan):
   - Struktur baru: `Row` berisi `_OrderStepNode` per tahap + garis
     penghubung `Expanded` di antaranya, pola identik `_JastipTimeline`
     (for-loop, garis align ke tengah lingkaran via `padding top: 12`).
   - Baris ringkasan teks bawah (format lama "Tahap X/2 — ...") —
     **diputuskan dihapus**, karena label per-node dari `_labels` sudah
     representatif sendiri, sama seperti referensi Shopee yang juga
     tidak punya baris ringkasan terpisah. Tidak ada informasi hilang:
     `_tahap1Label` (beda per kategori) tetap muncul sebagai label node
     pertama.

## Implementasi

### `lib/features/pelanggan/order/widgets/order_stepper.dart`

**Tidak diubah** (sesuai batasan): `_isMultiPickup`, `_labels`,
`_activeIdx`, constructor/parameter publik (`status`, `kategoriNama`,
`pickups`).

**Diganti total**: method `build()` — dari `Row` garis+dot bernomor
generik, jadi `Row` node bulat 26px gaya Shopee + garis penghubung,
jumlah node tetap mengikuti `_labels.length` (dinamis, TIDAK
di-hardcode 5).

**Ditambah**: class privat baru `_OrderStepNode` (duplikasi kecil dari
`_StageNode`, styling identik — lingkaran 26×26, `done`→navy solid +
centang, `active`→navy solid + border emas 2.5 + boxShadow glow + dot
emas 8px, belum→putih + border abu; label teks di bawah dengan style
sama: fontSize 10, height 1.25, fontWeight w700/w500, warna
navyDark/slate600/slate400 sesuai state).

**Dihapus**: baris ringkasan teks `AnimatedSwitcher` (format
"Tahap X/2 —..." / "Lokasi X/N — ...") — keputusan sesuai rencana di
atas.

**Docstring class** diupdate untuk mencatat perubahan visual (Case 31)
dan keputusan penghapusan baris ringkasan.

### Pemanggil

**Tidak ada perubahan** di `order_matched_content.dart` maupun
`matched_screen.dart` — parameter (`status`, `kategoriNama`, `pickups`)
identik, tidak ada penyesuaian layout diperlukan (dikonfirmasi poin 3
analisa di atas).

## Verifikasi

- `flutter analyze` pada 3 file terkait (`order_stepper.dart`,
  `order_matched_content.dart`, `matched_screen.dart`): **No issues
  found!**
- Logic dinamis (`_isMultiPickup`/`_labels`/`_activeIdx`) tidak
  tersentuh — perilaku jumlah tahap & tahap aktif identik dengan
  case-26/case-30 (sudah terverifikasi benar dengan data production di
  case-30), murni tampilan visual yang berubah.
- Tidak sempat dijalankan di emulator/device (tidak ada environment
  Flutter run di sesi ini) — verifikasi murni lewat `flutter analyze` +
  pembacaan logic manual. **Rekomendasi**: cek visual di device/emulator
  sebelum build APK, khususnya mode multi-pickup dengan jumlah lokasi
  banyak (label "Lokasi N" bisa berdesakan di layar sempit — `_labels`
  sudah dibungkus `SizedBox(width: 52)` + `maxLines: 2` + ellipsis
  seperti referensi, tapi belum diuji visual langsung untuk N besar,
  mis. >4 lokasi).

## File yang diubah

- `lib/features/pelanggan/order/widgets/order_stepper.dart`

## Batasan dipatuhi

- `jastip_order_screen.dart` (`_JastipTimeline`, `_StageNode`) — **tidak
  disentuh sama sekali**, murni referensi visual.
- Scope zasha_mobile saja, cuma `order_stepper.dart` — 2 file pemanggil
  tidak perlu diubah (dikonfirmasi tidak ada asumsi height yang rusak).
- Logic dinamis tidak diubah, cuma tampilan.
- Rencana dilaporkan sebelum eksekusi kode (sesuai wajib "ANALISA DULU").
- Git: tidak ada operasi git dijalankan (add/commit/push/pull).

## Commit

Belum di-commit — sesuai batasan task, git tidak disentuh
(add/commit/push) kecuali user konfirmasi ulang kebijakan git untuk
task ini.
