# Dokumentasi Pelanggan

Catatan rencana & keputusan khusus sisi pelanggan (zasha-mobile). Terpisah
dari dokumentasi mitra (`zasha-mitra/dokumentasi_mitra.md`) supaya tidak
bercampur — app beda, meski beberapa keputusan saling mengacu.

---

## SELESAI: Full map + slide sheet di jastip_order_screen (pelanggan)

**Status:** Sudah dikerjakan (fitur baru dibangun, bukan refactor — layar
ini sebelumnya tidak ada peta sama sekali).

**Sumber:** Lanjutan dari komplain pelanggan yang sama dengan sisi mitra
(lihat `zasha-mitra/dokumentasi_mitra.md`) — setelah mitra dikasih full map,
sisi pelanggan pun disamakan supaya pelanggan juga bisa lihat progres
toko→mitra→lokasi antar secara visual, bukan cuma teks status.

**Kondisi sebelumnya:**
`lib/features/pelanggan/jastip/jastip_order_screen.dart` — tiap status
order (mencari/nego/sepakat/berjalan/selesai/batal) tampil sebagai
`ListView` polos, tanpa peta sama sekali. Berbeda dari
`lib/features/pelanggan/order/matched_screen.dart` (order bidding biasa,
non-jastip) yang SUDAH punya pola full-map + `DraggableScrollableSheet`
untuk status sepakat/berjalan.

**Perubahan:**
- Widget baru `_JastipCustomerMap` (private, di dalam
  `jastip_order_screen.dart`) — `GoogleMap` full-screen dengan marker toko
  (oranye, dari `order.jastipToko`), pelanggan (merah, dari
  `order.lokasiLat/lokasiLng` — selalu ada), dan mitra (kuning, dari
  `order.mitraLocation`, kalau sudah ada). Rute OSRM via
  `routeRepositoryProvider` (`../order/data/route_repository.dart`, dipakai
  ulang dari `matched_screen.dart`, tanpa ubah repository): mitra→pelanggan
  kalau mitra sudah bergerak, atau toko→pelanggan sebagai preview kalau
  belum. Throttle refetch rute (≥100m ATAU ≥20 detik) dicontek persis dari
  `matched_screen._maybeUpdateRoute`.
- `build()`/`_buildBody()` direstruktur: SEMUA status order
  (mencari/nego/sepakat/berjalan/selesai/batal) sekarang render lewat
  `_buildTrackingScaffold` (peta full-screen + sheet draggable,
  `initialChildSize 0.40/minChildSize 0.24/maxChildSize 0.86` — konsisten
  dengan `matched_screen.dart` dan kedua layar mitra yang sudah dikerjakan
  lebih dulu).
- Tiap `_buildXxxView` lama (mencari/nego/menunggu-kurir/sepakat/berjalan/
  rating/batal) diekstrak jadi fungsi `List<Widget>` (`_mencariContent`,
  `_negoContent`, `_menungguKurirContent`, `_sepakatContent`,
  `_berjalanContent`, `_ratingContent`, `_batalContent`) — isi kartu/tombol
  di dalamnya **tidak diubah sama sekali**, cuma dipindah dari wrapper
  `ListView`/`RefreshIndicator` masing-masing ke satu sheet bersama.
  `RefreshIndicator` (pull-to-refresh) tetap dipertahankan di level sheet.

**Yang TIDAK berubah (sengaja):**
- Semua network call: `_fetchStatus`, `_terimaOngkir`, `_tolakOngkir`,
  `_batalkan`, `_submitRating`, `_confirmCancel`.
- Pusher subscribe/`_onRealtimeEvent`, `PopScope` back-navigation,
  `didChangeAppLifecycleState`.
- `matched_screen.dart` dan `route_repository.dart` — dipakai ulang
  (referensi pola / provider), isinya tidak disentuh.
- 3 state yang TETAP tanpa peta (bukan bagian dari 6 status order, jadi di
  luar cakupan "full map"): loading spinner awal, `_buildErrorState()`
  (gagal load order), dan `_buildRatingDoneView()` ("Terima kasih!" —
  flag lokal transient setelah submit rating, bukan status order).
- `pubspec.yaml` — tidak ada dependency baru (`google_maps_flutter` &
  `route_repository` sudah dipakai `matched_screen.dart` di app yang sama).

**Keputusan desain yang diambil (bukan asumsi diam-diam):**
- Cakupan status: SEMUA status pakai full-map (bukan cuma sepakat/berjalan
  seperti `matched_screen.dart`) — dikonfirmasi eksplisit oleh user, demi
  konsistensi dengan keputusan yang sama di sisi mitra.
- Rute OSRM `mitra→pelanggan` (bukan 3-waypoint lewat toko) karena
  `RouteRepository.getRoute` di app ini cuma terima 2 titik (`from`, `to`)
  — beda dari versi mitra yang terima list waypoint. Konsekuensinya: rute
  yang digambar tidak eksplisit lewat toko lagi begitu mitra sudah
  bergerak (dianggap sudah lewat leg itu), sama seperti asumsi
  `matched_screen.dart` untuk order non-jastip.

**Asumsi yang perlu dicek manual (belum diverifikasi, bukan bug kalau
salah — cuma fallback-nya kurang optimal):**
- Backend diasumsikan mengirim `mitraLocation` untuk status `berjalan`
  juga, tidak cuma `sepakat` — konsisten dengan sisi mitra yang menganggap
  sepakat+berjalan sebagai jendela tracking aktif (`_isActiveTracking` di
  `pesanan_toko_detail_screen.dart`). Kalau backend ternyata cuma kirim di
  `sepakat`, tampilan `berjalan` tetap aman (fallback ke peta toko→pelanggan
  tanpa marker mitra), cuma tracking live-nya kurang.

**Verifikasi yang sudah dilakukan:** `flutter analyze` bersih (No issues
found). **Belum dicoba di emulator/HP** (tidak ada environment Flutter
runtime di sesi ini) — perlu dicek manual: buka order jastip di tiap status,
pastikan peta+marker+rute tampil benar, sheet bisa digeser, dan semua
tombol (Terima/Tolak Ongkir, Batalkan, Chat/Telepon mitra, PIN banner,
submit rating, Download Nota, "Pesan lagi") tetap berfungsi sama persis.
