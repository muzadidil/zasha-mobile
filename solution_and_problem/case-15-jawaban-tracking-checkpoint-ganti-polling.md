# Case 15 — Jawaban (bagian zasha_mobile / Flutter pelanggan)

Tanggal: 8 Agustus 2026

> Lihat file case-15 jawaban zasha-app untuk detail backend (payload event,
> nama route, keputusan scope). Nama event final dipakai apa adanya:
> `MitraMenujuLokasi`.

## Keputusan/asumsi

- Titik re-center peta: dipakai **bounds-fit** antara snapshot GPS mitra
  (dari payload event) dan titik pickup tujuan — pola yang SAMA PERSIS
  dengan `_fitTrackingBounds()` existing (yang sudah dipakai untuk
  mitra↔lokasi pelanggan). Ini otomatis menampilkan KEDUA titik terlihat
  di layar (bukan cuma posisi mitra apa adanya, bukan titik geografis
  tengah dihitung manual) — konsisten dengan perilaku camera yang sudah
  ada, tidak menambah pola baru. Kalau user maksudnya beda (mis. titik
  geografis tengah exact tanpa padding/bounds), bagian ini perlu direvisi
  — tandai sebagai asumsi, BUKAN keputusan final yang sudah dikonfirmasi.
- Cuma **`matched_screen.dart`** (jalur push/riwayat, tracking map
  dedicated) yang dapat camera-move penuh. **`order_matched_content.dart`**
  (dipakai `order_flow_screen.dart`, bottom-sheet order aktif) SENGAJA
  cuma refetch status, TIDAK ada camera-move — wiring callback baru ke map
  controller host itu lebih besar dari scope case ini, dicatat sebagai
  gap di bawah.

## Implementasi

- **`core/realtime/pusher_service.dart`**:
  - Bind event baru `MitraMenujuLokasi` di `subscribeOrder()` (channel
    sama dgn `MitraLocationUpdated`, `order.{uuid}`).
  - Class baru `MitraMenujuLokasiEvent extends OrderRealtimeEvent` —
    field `orderUuid`, `pickupId`, `lat`, `lng`, `sentAt`. Payload
    match persis `app/Events/MitraMenujuLokasi.php`.
- **`features/pelanggan/order/matched_screen.dart`**:
  - `_onRealtimeEvent()` — case baru `MitraMenujuLokasiEvent`, panggil
    `_onMenujuLokasi(pickupId, lat, lng)`. SENGAJA TIDAK update
    `_order.mitraLocation` (field itu dipakai animasi kontinu marker dari
    `MitraLocationUpdatedEvent` — dua mekanisme tidak dicampur, order
    Jastip multi-lokasi sudah berhenti kirim GPS 5-detik jadi
    `mitraLocation` tetap null/stale terakhir).
  - Method baru `_onMenujuLokasi()` — cari `PickupPoint` di `_order.pickups`
    by `id`, kalau ketemu `animateCamera` SEKALI ke bounds(snapshot mitra,
    titik pickup). Kalau tidak ketemu (race/payload aneh), skip diam-diam
    tanpa crash.
- **`features/pelanggan/order/widgets/order_matched_content.dart`** — case
  baru `MitraMenujuLokasiEvent`, cuma `_poll()` (lihat §Keputusan/asumsi
  soal kenapa tidak full camera-move di sini).
- **`features/pelanggan/order/form_order_screen.dart`** &
  **`features/pelanggan/order/widgets/order_bidding_content.dart`** —
  keduanya switch atas `OrderRealtimeEvent` (`sealed class`, exhaustive
  check compiler). Tambah `MitraMenujuLokasiEvent()` ke grup pattern yang
  sudah ada ("tidak relevan pra-sepakat, ignore") — WAJIB, kalau tidak
  ditambah kode ini tidak akan compile sama sekali (bukan opsional).

## Yang SENGAJA TIDAK diubah

- `MitraLocationUpdatedEvent`, `_maybeUpdateRoute()`, `_fitTrackingBounds()`
  (mitra↔pelanggan), animasi marker `_mitraAnim` — utuh, dipakai order
  kategori lain (live tracking beneran).
- Order Ojek/Umum — tidak subscribe/menerima event baru ini sama sekali di
  level manapun (backend sudah hard-guard, jadi event ini secara desain
  tidak pernah fire untuk mereka).

## Gap yang dicatat (di luar scope, TIDAK dikerjakan)

- `order_flow_screen.dart` / `order_flow_map.dart` (host `order_matched_content.dart`)
  belum punya camera-move untuk checkpoint — kalau user mau UX sama di
  jalur ini juga, perlu case/permintaan terpisah (nambah callback
  `onMenujuLokasi` diteruskan dari `OrderMatchedContent` ke host, mirip pola
  `onMitraLocationUpdated` yang sudah ada).
- Tombol "Menuju Lokasi N" & stop-polling sisi mitra — bagian zasha_mitra,
  file case-15 terpisah, BELUM dikerjakan.

## File yang diubah

```
lib/core/realtime/pusher_service.dart
lib/features/pelanggan/order/matched_screen.dart
lib/features/pelanggan/order/widgets/order_matched_content.dart
lib/features/pelanggan/order/form_order_screen.dart
lib/features/pelanggan/order/widgets/order_bidding_content.dart
```

Commit hash: belum di-commit — bukan git repository per konfigurasi
environment ini, tunggu instruksi user.

## Belum bisa ditest

- `flutter analyze`/`flutter build` tidak dijalankan (tool tidak tersedia
  di environment ini) — kode mengikuti pola existing persis (event class,
  switch case, bounds-fit) tapi WAJIB dicek compile di sisi user sebelum
  dianggap selesai.
- Belum bisa dites end-to-end sampai backend live + zasha_mitra kirim
  event beneran (payload asli, bukan simulasi).
