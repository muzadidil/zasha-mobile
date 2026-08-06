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

**Catatan susulan (1 Agustus 2026):** asumsi `mitra_location` di status
`berjalan` di atas ternyata BENAR jadi masalah — backend memang cuma
mengekspos saat `sepakat`. Sudah diperbaiki bersamaan dengan fitur
multi-order (lihat bagian berikutnya), jadi peta pelanggan kini tetap hidup
selama kurir mengantar.

---

## SELESAI: Label "Kurir membawa N pesanan" (multi-order satu toko)

**Status:** Sudah dikerjakan. **Belum diuji di lapangan.**

**Sumber:** Bagian sisi-pelanggan dari fitur multi-order kurir — desain
lengkap + keputusannya dicatat di `zasha-mitra/dokumentasi_mitra.md`
("Multi-order satu toko"). Ringkasnya: kurir yang menunggu pesanan dibuat
di sebuah toko kini boleh menerima pesanan tambahan dari toko yang SAMA,
lalu mengantarnya satu per satu ala kurir JNT.

**Masalah yang dicegah:** pelanggan yang diantar belakangan melihat kurirnya
BERGERAK MENJAUH di peta (karena mengantar pelanggan lain dulu) dan mengira
pesanannya diabaikan atau kurirnya nyasar — komplain yang gampang dicegah
dengan satu kalimat informasi.

**Perubahan:**
- `BiddingOrder.pesananDibawa` (`../order/domain/bidding_order.dart`) —
  parse field `pesanan_dibawa` dari backend, default 1 (backend lama /
  status di luar sepakat-berjalan), di-clamp minimal 1 supaya UI tidak
  pernah menampilkan "0 pesanan". Ikut dipertahankan di `copyWith` supaya
  tidak hilang saat update parsial dari Pusher.
- `_MultiPesananNotice` di `jastip_order_screen.dart` — banner yang HANYA
  muncul kalau N > 1, ditampilkan di konten status `sepakat` dan `berjalan`.

**Keputusan penting:** **TANPA nomor antrean**, hanya jumlah ("Kurir membawa
3 pesanan sekaligus dan mengantar satu per satu. Rutenya bisa terlihat
memutar."). Alasannya: kurir bebas memilih urutan antar sesuai kondisi jalan,
jadi nomor antrean apa pun yang dijanjikan di sini pasti sering meleset dan
justru memperburuk kepercayaan pelanggan — lebih baik jujur soal jumlah
daripada berjanji urutan yang tidak bisa dijamin.

---

## SELESAI: Peta pelanggan — dark style dicoba lalu DI-REVERT (kontras buruk)

**Status:** Selesai (revert ke Google Maps normal). Kalau nanti ada yang
lihat `zasha-mitra` pakai peta gelap tapi `zasha-mobile` tidak, itu BUKAN
inkonsistensi yang perlu "diperbaiki" — ini keputusan sadar, lihat alasan
di bawah.

**Sumber:** Awalnya diminta dark map style ala Gojek/inDrive/Grab untuk
KEDUA app (pelanggan + mitra), sekalian rute polyline neon cyan dan marker
tujuan custom. Setelah dicoba jalan di app pelanggan, user menilai
kontrasnya "buruk sekali, terlihat tidak jelas" — lalu minta khusus sisi
pelanggan dikembalikan ke tampilan Google Maps biasa (terang), SEMENTARA
sisi mitra tetap gelap (alasan: mitra yang paling sering pakai peta untuk
tracking order berjam-jam, jadi worth diinvestasikan; pelanggan cuma lihat
peta sesaat).

**Perubahan (`zasha-mobile`):**
- `style: darkMapStyle` dihapus dari semua `GoogleMap` widget: `matched_screen.dart`,
  `order_matched_content.dart` (jalur aktif `OrderFlowScreen`), `order_flow_map.dart`,
  `jastip_order_screen.dart`, `form_order_screen.dart` (2 lokasi, kode lama/tidak
  dipakai tapi tetap dibersihkan), `google_pickup_map_picker_screen.dart`.
- Polyline rute dikembalikan dari 3-layer neon cyan (`buildNeonPolyline`) ke
  1 layer solid `AppColors.navy` (garis rute) / `AppColors.navy` alpha 0.45
  dash (fallback garis lurus) — sama seperti sebelum eksperimen dark map.
- `lib/shared/constants/dark_map_style.dart` dan `neon_route_style.dart`
  **dihapus total** dari `zasha-mobile` (tidak dipakai lagi di app ini).
  Versi mitra (`zasha-mitra/lib/shared/constants/`) TIDAK disentuh, tetap
  ada dan tetap dipakai.

**Yang TETAP dipertahankan (tidak ikut revert):**
- Marker tujuan custom "Zasha glow" (`zasha_marker_icon.dart` —
  `buildZashaDestinationMarker`: lingkaran navy + huruf "Z" emas + ring
  putih + efek glow bersinar, generate murni via `dart:ui` Canvas, tanpa
  aset gambar). Ini independen dari isu kontras dark map — tetap dipakai
  di kedua app untuk marker "lokasi pelanggan/tujuan", menggantikan pin
  merah default Google Maps.

**Catatan untuk sesi berikutnya:** kalau ada permintaan lain soal tampilan
peta pelanggan, JANGAN otomatis samakan dengan mitra — dua app ini sengaja
divergen sekarang.

---

## SELESAI: Radar pencarian mitra — sempat pindah ke sheet, balik ke overlay peta

**Status:** Selesai.

**Sumber:** Bagian dari refactor bottom-sheet order flow (`OrderFlowScreen`,
`order_bidding_content.dart`) yang menggantikan `form_order_screen.dart`
lama (`_BiddingScreen`/`_RadarPulse`) sebagai jalur produksi aktif
(`app_router.dart` route `/form`). Animasi pulse radar asli (3 ring
mengembang, 120x120) sempat HILANG total saat refactor sheet ("bug fix 2
layer only" — dianggap radar 120x120 terkesan melayang terpisah dari
sheet), diganti `CircularProgressIndicator` polos. User minta radar
dikembalikan; iterasi pertama ditaruh DI DALAM sheet sebagai
`_RadarPulseCompact` (64x64, 2 ring) — tapi ini salah paham, user
maksudnya radar mestinya nempel ke PETA seperti Gojek/inDrive, bukan jadi
elemen di bottom sheet.

**Perubahan final:**
- `order_bidding_content.dart`: `_RadarPulseCompact` (dan pemakaiannya di
  `_buildSearchingOverlay()`) **dihapus**, dikembalikan ke
  `CircularProgressIndicator` kecil polos + teks status — sheet tidak lagi
  punya animasi radar sama sekali.
- `order_flow_screen.dart`: widget baru `_RadarPulseOverlay` (3 ring
  mengembang, 120x120, style sama persis dengan `_RadarPulse` asli di
  `form_order_screen.dart` — instance independen, file lama TIDAK
  disentuh) dipasang sebagai `Positioned.fill` + `IgnorePointer` di dalam
  `Stack` host, `Center` di area peta yang TIDAK ketutup sheet (top 50%
  layar, sinkron dengan `mapBottomPad` yang sudah ada). Tampil hanya saat
  `step == OrderFlowStep.searching || OrderFlowStep.offers`.

**Bug lain yang ketemu & diperbaiki di file yang sama (`order_flow_screen.dart`):**
peta step form TIDAK auto-center ke lokasi GPS asli pelanggan — kamera
tetap diam di titik fallback (Jember, `-8.1845, 113.6681`) walau
`OrderFormContent` sudah berhasil resolve GPS asli lewat
`onLocationUpdated`. Penyebab: `GoogleMap.initialCameraPosition` cuma
dibaca SEKALI saat peta pertama kali dibuat, tidak pernah dipakai ulang
saat widget rebuild — kalau map sudah lebih dulu render (race condition,
timing beda-beda tiap device) sebelum GPS selesai resolve, kamera tidak
pernah pindah walau marker sudah lompat ke posisi benar. Fix: callback
`onLocationUpdated` sekarang juga panggil
`_mapController?.animateCamera(CameraUpdate.newLatLng(...))` eksplisit,
sama seperti pola `_goToMyLocation()` yang sudah ada.

---

## SELESAI: Kartu kategori dashboard — gambar admin diperbesar, statistik ke tahan-lama

**Status:** Selesai.

**Sumber:** User menilai tampilan kartu kategori (dashboard beranda +
`category_picker_screen.dart`) "jelek sekali" dibanding Gojek/inDrive.
Investigasi menemukan infrastrukturnya SUDAH lengkap dari sesi sebelumnya
(backend: `Kategori::registerMediaConversions` — upload admin via Filament
auto-dikonversi WebP 128x128; frontend: `Kategori.iconImageUrl` +
`KategoriIconWidget` yang fallback ke Material icon kalau belum diupload)
— makanya masalahnya bukan soal fitur belum ada, tapi PRESENTASI: gambar
cuma 28-30px (kecil, kalah sama 3 baris teks statistik di bawahnya:
nama + "N mitra · M order" + "Mulai RpX").

**Perubahan (`home_screen.dart` `_CategoryTile` &
`category_picker_screen.dart` `_CategoryTile`, keduanya identik polanya):**
- Ukuran `KategoriIconWidget` dinaikkan (28→40 di dashboard, 30→42 di
  picker) — gambar jadi elemen utama kartu.
- 2 baris statistik ("N mitra · M order", "Mulai RpX") **dihapus dari
  tampilan default** — default sekarang cuma gambar + nama kategori,
  persis pola Gojek/inDrive.
- Statistik dipindah ke `Tooltip` (bukan `GestureDetector` manual) —
  `Tooltip` default `triggerMode` di perangkat sentuh Flutter memang
  `longPress`, jadi otomatis muncul saat kartu **ditahan lama** tanpa kode
  gesture tambahan. Pesan tooltip cuma dirender kalau ada data (mitra/order
  &gt; 0 ATAU harga minimum &gt; 0) — kartu kategori baru tanpa data tidak
  dapat tooltip kosong.

**Yang TIDAK berubah:** sumber data (`Kategori.mitraCount`, `.orderCount`,
`.hargaMinimum`, `.iconImageUrl`), upload & kompresi gambar di backend
Filament — semua logic ini sudah ada sebelumnya, sesi ini murni ubah
presentasi.

---

## SELESAI: Konsen TOS di layar login — footer dasar layar + pemisah baris

**Status:** Selesai. Perubahan identik juga diterapkan di `zasha-mitra`
(lihat `zasha-mitra/dokumentasi_mitra.md`) — dicatat di kedua dokumentasi
karena app beda tapi keputusan & implementasinya sama persis.

**Sumber:** Teks "Dengan masuk, kamu menyetujui Syarat & Ketentuan dan
Kebijakan Privasi" isinya sudah benar, tapi penempatannya berantakan —
jadi item terakhir DI DALAM area scroll (`ListView`/`Column`), menggantung
tepat di bawah baris "Daftar" dengan ruang kosong menganga di bawahnya
(konten login lebih pendek dari tinggi layar). Selain itu semua span teks
mengalir jadi satu paragraf tanpa pemisah, jadi nama link kepotong di
tengah lebar layar ("Syarat &" / "Ketentuan").

**Perubahan (`login_screen.dart`, widget `_TosConsentText`):**
- Dipindah dari item terakhir `ListView`/`Column` ke slot
  `Scaffold.bottomNavigationBar` (footer permanen yang selalu nempel di
  dasar layar, dibungkus `SafeArea(top: false)`) — pola umum app
  profesional, bukan ikut-ikutan discroll bersama konten.
- Ditambah `\n` eksplisit setelah "menyetujui" — hasilnya terkunci 2 baris
  rapi ("Dengan masuk, kamu menyetujui" / "Syarat & Ketentuan dan
  Kebijakan Privasi") alih-alih ikut lebar layar yang bisa memotong nama
  link.
- Teks & link (`/legal/tos`, `/legal/privacy`) tidak diubah sama sekali.

---

## SELESAI: Mekanisme bidding 2-tahap + minimum dari estimasi ongkir

**Status:** Selesai (APK Aug 6 2026 23:09 UTC, 74 MB).

**Sumber:** 2 temuan dari investigasi mekanisme bidding saat screen
"Mencari mitra…":

### Temuan 1: Spam network call pada tombol "Naikkan Tawaran"

Layar bidding (status mencari mitra, menunggu respon) ada tombol "Naikkan
{step}" yang user klik untuk naik budget. Sebelumnya:
- **SETIAP klik** → langsung PATCH `/v1/bidding/orders/{uuid}/harga` ke server
  + broadcast Pusher event `HargaDinaikkan` ke channel kategori board
- Tidak ada staging lokal / tombol commit terpisah
- User pencet tombol 5x → 5 API call + 5 Pusher event, hanya untuk satu
  keputusan akhir (`pendingBid` akhir = tawaran final, server kirim 5 versi
  antaranya)

Konteks: inDrive (pembanding) pisahkan jadi 2 tahap — user ubah angka bebas
(local only), baru ada 1 tombol "Naikkan Tawaran" yang commit nilai akhir
sekali saja.

### Perubahan (`order_bidding_content.dart`)

**File:** `lib/features/pelanggan/order/widgets/order_bidding_content.dart`

- Tambah state `_pendingBid` (nilai staging lokal, dimulai = `_currentBid`
  server)
- `_onPlus()` sekarang **lokal saja** — cuma `setState(() => _pendingBid +=
  widget.step)`, TANPA network call
- Tambah method `_onCommitBid()` yang **SATU-SATUNYA** memanggil `raiseHarga`
  (network PATCH), hanya kalau `_pendingBid != _currentBid` (ada perubahan)
- UI bottom bar:
  - Tampilkan `_pendingBid` (nilai staging) di kartu utama
  - Tombol outline "Naikkan {step}" → lokal, disabled hanya saat ada request
    in-flight
  - Tombol solid baru "Naikkan Tawaran" (gold) → commit, disabled kalau tidak
    ada perubahan atau request in-flight
  - Bantu teks "Tawaran tersimpan: Rp{currentBid}" muncul saat ada staging
    belum di-commit

**Impact:** 5x klik sekarang = perubahan lokal 5x, 1 commit akhir → 1 API call
+ 1 Pusher event (ganti dari 5x semua). Mitra lihat board update 1x, bukan
20x notif/rerender untuk 5 tap user.

### Temuan 2: Minimum tawaran statis Rp 10.000, tidak terandalkan untuk kategori
antar-jemput

Minimum tawaran saat ini hardcoded `_budgetFloor = 10.000` (semua kategori,
tidak ada yang dinamis). Untuk kategori ojek/jastip/kurir (tipe_lokasi
terisi), estimasi ongkir sudah dihitung dari jarak riil — tapi minimum floor
untuk form masih Rp 10.000, bisa **jauh di bawah** estimasi ongkir (misal:
ojek 8 km = Rp 45.000 estimasi, tapi user bisa offer Rp 10.000, mitra marah).

### Perubahan (`order_form_content.dart`)

**File:** `lib/features/pelanggan/order/widgets/order_form_content.dart`

- Update getter `_budgetMin` (line 183-202):
  - Kategori dengan `estimasiHargaAktif=true` + `_estimasi` sudah dihitung →
    lantai = `_estimasi.estimasiHarga` (dari jarak × tarif/km), **menggantikan**
    `hargaMinimum` kategori
  - Fallback ke `hargaMinimum` kategori kalau estimasi belum selesai atau
    kategori tidak ada estimasi
  - Template rincian + `boleh_tawar_bawah=false` → tetap gunakan total
    template (precedence tertinggi, tidak diubah)
- Update estimasi result handling (line 1841-1854):
  - Branch "user manual adjust" sekarang juga enforce `_budget >= _budgetMin`
    (sebelum: tidak ada clamp, user bisa stuck di bawah lantai baru)
- UI label "Min. Rp{_budgetMin} · step {step}" sudah pakai getter, otomatis
  update kalau estimasi berubah

**Impact:** Pelanggan tidak bisa tawar di bawah ongkir riil (untuk kategori
tipe_lokasi). Label minimum dinamis, user lihat "Min. Rp 45.000" bukan tetap
"Min. Rp 10.000" saat jarak jauh.
