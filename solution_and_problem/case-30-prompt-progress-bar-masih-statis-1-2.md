# Case 30 — Prompt (bagian zasha_mobile, investigasi + kemungkinan zasha-app)

> Terkait Case 26 (progress bar dinamis). **Baca
> `case-26-jawaban-progress-bar-dinamis-jastip-pelanggan.md` di
> `zasha_mobile/solution_and_problem/` DULU.**

## Bug dilaporkan user (setelah case-26 sudah live di production)

Setelah `pelanggan.apk` hasil build case-26 di-deploy dan dites nyata di
device oleh tester, progress bar order jastip (layar order biasa
setelah sepakat/berjalan, peta+kartu mitra — BUKAN `JastipOrderScreen`
toko/katalog yang punya timeline 5-tahap terpisah) **masih tampil
statis "Tahap 1/2"**, TIDAK berubah dinamis sesuai jumlah lokasi
walaupun order yang dites adalah **jastip dengan banyak titik lokasi**.

## Bukti visual tambahan (screenshot tester, PENTING — baca sebelum investigasi)

Screenshot terbaru dari device tester menunjukkan layar order jastip
dengan **polyline case-29 SUDAH TAMPIL BENAR** (3 marker: 2 bendera
finish checker + 1 marker toko/keranjang di tengah, rute hitam solid
menghubungkan 3 titik berurutan — bukti case-29 mitra jalan dengan
baik). TAPI progress bar di bawahnya (widget `OrderStepper`, case-26)
menampilkan **"Lokasi 1/2 — Lokasi 1"** — cuma 2 tahap, padahal secara
visual di peta ada indikasi ≥3 titik yang dilalui rute.

Ini KONFIRMASI KUAT bahwa bug ini nyata (bukan cuma kesalahan asumsi
order yang dites sebelumnya) — tapi perlu hati-hati membedakan 2
kemungkinan:
1. Order ini memang PERSIS 2 row di `order_jastip_pickups` (label
   "Lokasi 1/2" valid apa adanya untuk 2 pickup) — dan titik ketiga di
   peta ("Pasar Sukorejo") sebenarnya BUKAN row `jastip_pickups` yang
   dihitung `OrderStepper`, melainkan titik tujuan akhir/pelanggan
   (`lokasiLat/lokasiLng`, DILUAR array `pickups`, sesuai definisi di
   `order_stepper.dart` — total tahap = `pickups.length` SAJA, TIDAK
   +1 untuk tujuan akhir, per keputusan case-26 poin "Rekomendasi soal
   duplikasi info"). Kalau ini yang terjadi, **progress bar SUDAH
   BENAR** — cuma ekspektasi user yang perlu diluruskan (bukan bug).
2. ATAU order ini punya >2 pickup di DB tapi API/state Flutter cuma
   berhasil membawa 2 dari total pickup — ini BARU bug sungguhan sesuai
   dugaan awal di bawah.

**UPDATE — sudah diverifikasi via Filament admin (screenshot user):**
tabel "Titik Pickup Jastip Multi-Lokasi" untuk order ini menunjukkan
**PERSIS 2 row** ("Showing 1 to 2 of 2 results") — index #0 (Sukorejo,
Bangsalsari) dan #1 (Bangsalsari, Bangsalsari), keduanya "Belum
check-in". **Ini adalah kemungkinan #1: progress bar "Lokasi 1/2 —
Lokasi 1" SUDAH BENAR sesuai data, BUKAN BUG.** Titik ketiga di peta
("Pasar Sukorejo") bukan bagian dari array `pickups` — kemungkinan
besar itu titik tujuan akhir/lokasi pelanggan (`lokasiLat/lokasiLng`),
yang sengaja tidak dihitung sebagai tahap tambahan sesuai keputusan
case-26.

**Kesimpulan case ini: DITUTUP sebagai bukan-bug** untuk order yang
sudah diverifikasi ini. Progress bar case-26 bekerja dengan benar
untuk kasus 2-pickup. Kalau user ingin menguji ulang skenario "banyak
lokasi" (>2 titik) untuk memastikan case-26 juga bekerja benar di
angka lebih besar, itu perlu order BARU dengan >2 pickup — bukan
melanjutkan investigasi di order yang sudah diverifikasi ini.

Task ini TIDAK PERLU investigasi/fix lebih lanjut kecuali muncul
laporan baru dengan order yang TERBUKTI >2 pickup di Filament tapi
progress bar tetap menampilkan angka yang lebih kecil dari itu.

## Analisa awal (read-only, sudah dilakukan, JANGAN diulang dari nol)

Ditelusuri seluruh rantai data dari widget sampai backend, semua
titik terlihat BENAR secara kode statis:

1. `OrderStepper` (`order_stepper.dart`) — logic `_isMultiPickup`,
   `_labels`, `_activeIdx` sudah benar sesuai case-26, menerima
   parameter `pickups`.
2. Pemanggil — `order_matched_content.dart:558-562` DAN
   `matched_screen.dart:882-886` — keduanya sudah pass
   `pickups: _order.pickups`.
3. Router (`app_router.dart:59-100`) dikonfirmasi ulang: jalur AKTIF
   selalu `OrderFlowScreen` → `order_matched_content.dart`, BUKAN
   `matched_screen.dart` (legacy, tidak dirujuk). `JastipOrderScreen`
   (`app_router.dart:164`) adalah jalur TERPISAH untuk jastip
   toko/katalog dengan timeline sendiri (`_JastipTimeline`,
   `jastip_order_screen.dart:1484-1543`, 5 tahap fixed) — TIDAK
   terpengaruh case-26 sama sekali dan TIDAK relevan untuk bug ini
   (user sudah konfirmasi bug ini di layar order jastip BIASA, bukan
   toko).
4. `_order` di `order_matched_content.dart` diupdate via `_poll()`
   (baris 275-289) — `setState(() => _order = res.order)` dari
   `getStatus(uuid)`.
5. Backend `OrderApiController::status()` (baris 119-135) →
   `buildOrderPayload()` (baris 418-436): untuk status `sepakat`/
   `berjalan` (persis kondisi saat progress bar harus dinamis) pakai
   `BiddingPresenter::orderWithPin()` (`BiddingPresenter.php:398-404`)
   — yang cuma `array_merge(self::order($order, 'pelanggan'), ['pin' =>
   ...])`, JADI TETAP manggil `self::order()` yang sama, yang di baris
   144 include `pickups` dari `$order->jastipPickups`.
6. **TEMUAN MENCURIGAKAN** (belum dikonfirmasi sebagai penyebab
   pasti — butuh verifikasi data): `findOwnedOrder()`
   (`OrderApiController.php:399-412`, dipanggil oleh `status()`) cuma
   eager-load `['kategoriRef:...', 'zasha:...']` — **TIDAK eager-load
   relasi `jastipPickups`**. Saat presenter mengakses
   `$order->jastipPickups`, Eloquent akan LAZY-LOAD otomatis (tidak ada
   `preventLazyLoading()` aktif di codebase, dikonfirmasi grep kosong)
   — secara teori tetap mengembalikan data benar (cuma N+1 query,
   bukan silent-fail), TAPI ini belum 100% dibuktikan bukan penyebab.
   Perlu dicek apakah lazy-load ini benar-benar berhasil mengambil data
   di kondisi request nyata (mis. ada middleware/scope global yang
   mempengaruhi query lazy vs eager berbeda perilakunya).

## Kandidat root cause yang HARUS diverifikasi dengan DATA NYATA (bukan dugaan kode statis lagi)

Ikuti pola investigasi Case 23 (SSH ke server, tinker langsung) — WAJIB
verifikasi sebelum fix apa pun:

1. **Cek isi tabel `order_jastip_pickups` untuk order yang dites
   tester** — apakah order itu BENAR punya lebih dari 1 row di tabel
   ini? Kalau ternyata cuma 1 row (atau 0), progress bar MEMANG SEHARUSNYA
   tetap "1/2" (`_isMultiPickup` sengaja false untuk `pickups.length <=
   1`) — ini BUKAN bug, murni kesalahan asumsi soal order mana yang
   dites. **Verifikasi ini paling prioritas, lakukan PALING AWAL.**
2. Kalau order memang punya >1 pickup di DB — panggil langsung endpoint
   `GET /v1/pelanggan/bidding/orders/{uuid}` (`status()`) via
   tinker/HTTP test dengan token pelanggan asli, cek response JSON:
   apakah field `pickups` muncul dan array-nya sesuai jumlah row DB?
   Kalau field `pickups` kosong/null padahal DB punya >1 row — itu bug
   backend (lazy-load atau kondisi lain di presenter), BUKAN bug
   Flutter — perbaikan jatuh di `zasha-app`.
3. Kalau response API sudah benar (pickups terisi lengkap) — masalah
   ada di sisi Flutter: cek apakah APK yang di-install tester benar
   memuat build TERBARU (bandingkan `kCommitCount` di menu Akun app
   dengan `git rev-list --count HEAD` commit case-26/29 —
   `93ccb83`/`457ae94`). APK basi (belum di-uninstall/reinstall ulang
   Android) adalah kandidat sederhana yang sering terlewat.
4. Kalau APK sudah versi terbaru DAN response API sudah benar TAPI
   tetap statis di layar — baru curigai state management Flutter
   (kemungkinan `setState` tidak ter-trigger rebuild `OrderStepper`,
   atau `_order.pickups` ke-overwrite null oleh source lain sebelum
   render, mis. race dari `copyWith()` yang disebut di dokumen
   `bidding_order.dart:490-494` "SENGAJA tidak ada parameter pickups di
   copyWith()" — potensi call site lain yang bikin `pickups` hilang.
   Grep semua `copyWith(` yang menyentuh `_order` untuk pastikan tidak
   ada yang tidak sengaja meng-null-kan `pickups`).

## Batasan

- **JANGAN fix apa pun sebelum langkah 1 (verifikasi DB) selesai** —
  ini paling murah dan paling menentukan arah investigasi selanjutnya.
- Kalau ternyata bug di backend (`zasha-app`) — itu DIIZINKAN
  disentuh untuk case ini (sifat bug lintas sistem, sama seperti
  precedent Case 23), tapi laporkan dulu temuan pasti dari data
  sebelum eksekusi fix, jangan asumsi dari kode statis semata.
- Kalau ternyata BUKAN bug sama sekali (order yang dites memang cuma 1
  pickup) — tutup case ini sebagai "bukan bug, kesalahan asumsi
  pengujian", edukasi ke user order mana yang perlu dites ulang untuk
  verifikasi sebenarnya.
- Eager-load `jastipPickups` yang hilang di `findOwnedOrder()` (temuan
  #6) — TETAP perbaiki sebagai optimisasi N+1 query kalau memang
  terbukti bukan penyebab utama, tapi JANGAN dijadikan alasan
  menghindari verifikasi data dulu.
- **Git: JANGAN sentuh sama sekali** (add/commit/push/pull) kecuali
  user konfirmasi ulang kebijakan git untuk task ini.
- Setelah selesai: tulis
  `case-30-jawaban-progress-bar-masih-statis-1-2.md` di
  `zasha_mobile/solution_and_problem/` (format ikuti case-23: analisa,
  DATA yang diverifikasi, kesimpulan, fix kalau ada, file yang diubah,
  commit).
