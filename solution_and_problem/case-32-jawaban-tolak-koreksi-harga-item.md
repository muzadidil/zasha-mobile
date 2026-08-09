# Case 32 — Jawaban (bagian zasha_mobile)

Tanggal: 9 Agustus 2026

## Analisa

Kontrak API dari case pasangan (`zasha-app/solution_and_problem/zasha-app/case-32-jawaban-tolak-koreksi-harga-item.md`)
sudah selesai duluan sebelum sisi ini dieksekusi:

```
PATCH /api/bidding/orders/{uuid}/pickup-items/{itemId}/tolak
Auth: Bearer token pelanggan
Body: (kosong)
200 → { message, order: <BiddingPresenter payload, item terkait status=ditolak, subtotal=0> }
404 → order/item tidak ditemukan
422 → item sudah final (dikunci/ditolak)
```

Riset kode konfirmasi peta prompt akurat:

- `PickupItem` (`domain/bidding_order.dart:126-177`) — `status` disimpan
  sebagai `String` polos dari JSON, TANPA enum/validasi ketat. Nilai baru
  `'ditolak'` otomatis diterima tanpa perubahan model apa pun.
- `BiddingRepository.kunciPickupItem()` (`data/bidding_repository.dart:233-250`)
  — pola PATCH + parse `data['order']` jadi `BiddingOrder` penuh (BUKAN
  patch lokal `withPickupItemLocked`/`applyKoreksiHarga`) — dipakai
  sebagai template persis untuk `tolakPickupItem()` baru.
- Widget rincian item PERMANEN memang belum ada sama sekali di
  `order_matched_content.dart` — event `RincianItemDikoreksiEvent`
  (baris 263-271, sebelum perubahan) cuma trigger `_poll()` (refetch
  diam-diam), tidak ada UI dedicated. Konfirmasi temuan prompt akurat.
- `_buildKoreksiBanner` (`matched_screen.dart:1506+`, legacy, tidak
  dirujuk router) dipakai sebagai referensi pola (state item pending,
  format `_formatRp`, warna danger untuk highlight) — TIDAK di-copy
  mentah karena desain baru ini beda: bukan banner reaktif-saat-event,
  tapi daftar permanen semua item (termasuk yang sudah `dikunci`), dan
  TIDAK ada tombol "Setuju"/dismiss (cuma "Tolak"), TIDAK ada countdown.
- **Gap FCM routing (poin 3 ANALISA)**: `fcm_service.dart::_routeByType()`
  (baris 251-262) HANYA punya cabang untuk `type == 'chat'` dan
  `type == 'announcement'`. Tap notif `type=rincian_item_dikoreksi`
  (dan `type=item_ditolak` baru dari case-32 backend) **TIDAK punya
  routing sama sekali** — notif tampil, tap tidak menavigasi ke mana
  pun. Ini gap PRE-EXISTING (dari case-07/16 backend yang sudah kirim
  FCM `rincian_item_dikoreksi` sejak awal, mobile tidak pernah
  di-wiring). **DI LUAR SCOPE case-32** (yang diminta: bangun widget +
  repository + status baru, bukan perbaiki FCM routing) — dilaporkan di
  sini sesuai instruksi ANALISA poin 3, TIDAK diperbaiki karena
  perbaikan itu nambah scope (butuh keputusan route target: langsung ke
  order aktif via uuid, yang belum ada helper `_navigate` by uuid, cuma
  by orderId numeric untuk chat).

## Tugas & keputusan UX

Semua aturan UX dari prompt diikuti persis (tidak ada yang diubah):
1. Render semua item per pickup, dikelompokkan per titik (`urutan`).
2. Item `ditolak` — dicoret (`TextDecoration.lineThrough`), subtotal
   dari backend sudah `0` (exclude di source, tidak perlu hitung ulang
   di Flutter).
3. Item `pending` — tampil harga baru dari mitra (`hargaSatuan`, field
   ini SUDAH overwrite ke nilai koreksi mitra — harga lama TIDAK
   tersedia dari state order biasa, hanya dari event Pusher terakhir
   yang sudah lewat/tidak reliable dipegang sebagai state permanen,
   jadi widget tetap tampilkan hanya "Harga baru" sesuai data yang
   robust), tombol **"Tolak"** SATU-SATUNYA (tidak ada Setuju/Kunci),
   dua baris keterangan teks statis persis diminta.
4. TIDAK ADA countdown/detik ditampilkan sama sekali.
5. Item `dikunci` — teks "Harga final", tanpa tombol aksi.

## Implementasi

### `lib/core/api/endpoints.dart`
- `biddingTolakPickupItem(uuid, itemId)` (baru) →
  `/v1/bidding/orders/$uuid/pickup-items/$itemId/tolak`.

### `lib/features/pelanggan/order/data/bidding_repository.dart`
- `tolakPickupItem(uuid, itemId)` (baru) — PATCH tanpa body, parse
  `data['order']` jadi `BiddingOrder` penuh (mirror `kunciPickupItem`).

### `lib/features/pelanggan/order/widgets/order_matched_content.dart`
- State baru: `int? _tolakSubmittingItemId` (disable tombol item yang
  sedang diproses saja, bukan seluruh sheet — beda dari
  `_kunciSubmitting` legacy yang global boolean, karena di sini bisa
  ada beberapa item pending sekaligus dari lokasi berbeda).
- `_tolakPickupItem(itemId)` (baru) — panggil repository, `setState`
  `_order = updated`, forward ke `widget.onOrderUpdated`. Error 422
  (race auto-accept timeout vs tap pelanggan) ditangani sebagai
  sukses-diam + `_poll()` refresh, sama pola `_kunciPickupItem` legacy.
- `_buildRincianItemSection(pickups)` + `_buildPickupItemRow(item, lokasiNama)`
  (baru) — widget permanen, dipasang di `_buildMatchedSheetContent()`
  persis di bawah Row tombol Chat/Telepon (area yang ditunjuk user),
  sebelum kartu PIN. Guard `if (order.pickups != null && order.pickups!.isNotEmpty)`
  — order non-jastip/kategori lain (`pickups == null`) tidak menampilkan
  apa pun (perilaku lama, tidak ada perubahan visual untuk order Umum).

## Verifikasi

- `flutter analyze` pada 4 file yang diubah
  (`order_matched_content.dart`, `bidding_repository.dart`,
  `endpoints.dart`, `bidding_order.dart` — file terakhir tidak diubah
  isinya, cuma diverifikasi tidak perlu perubahan status validation):
  **No issues found!**
- Tidak sempat dijalankan di emulator/device (tidak ada environment
  Flutter run di sesi ini) — verifikasi murni lewat `flutter analyze` +
  pembacaan logic manual, mengikuti pola `kunciPickupItem`/
  `_kunciPickupItem` yang sudah pernah bekerja di production (legacy
  `matched_screen.dart`).
- `matched_screen.dart` (legacy) TIDAK disentuh — dikonfirmasi tetap
  hanya dibaca sebagai referensi pola, bukan target edit.

## File yang diubah

- `lib/core/api/endpoints.dart`
- `lib/features/pelanggan/order/data/bidding_repository.dart`
- `lib/features/pelanggan/order/widgets/order_matched_content.dart`

## Rekomendasi tindak lanjut (di luar scope, TIDAK dikerjakan)

- Wiring `fcm_service.dart::_routeByType()` untuk
  `rincian_item_dikoreksi`/`item_ditolak` → arahkan ke layar order aktif
  (`order_matched_content.dart` via `OrderFlowScreen` atau
  `matched_screen.dart` tergantung jalur mana yang jadi target final) —
  gap ini sudah ada sejak case-07/16, bukan regresi dari case-32.

## Commit

Belum di-commit — sesuai batasan task, git tidak disentuh (add/commit/push)
kecuali user konfirmasi ulang kebijakan git untuk task ini.
