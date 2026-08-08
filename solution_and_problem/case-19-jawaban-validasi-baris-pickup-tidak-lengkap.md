# Case 19 — Jawaban: Validasi Baris Pickup Tidak Lengkap (Silent Data Loss)

**Status: ROOT CAUSE DI PROMPT TIDAK COCOK DENGAN KODE. Belum ada fix
diterapkan** — sesuai instruksi eksplisit di prompt ("jangan asumsi dugaan
investigasi ini 100% benar"), saya laporkan temuan aktual dulu sebelum
menulis kode apa pun.

## Kenapa dugaan awal tidak cocok

Prompt menduga: user ketik teks di kotak pencarian (`_searchCtrl`) tanpa
tap saran dropdown, itu jadi `row.alamat` sementara `row.lat`/`row.lng`
tetap null.

Sudah saya telusuri seluruh jalur yang bisa mengisi `_PickupRow.alamat`
(`order_form_content.dart`) dan `GooglePickupMapPickerScreen`
(`google_pickup_map_picker_screen.dart`):

1. **`_buildExtraPickupRow()`** (baris ~2685) — seluruh baris pickup di
   form adalah `GestureDetector` yang membuka
   `GooglePickupMapPickerScreen` lewat `_pickExtraPickupLocation()`. TIDAK
   ADA `TextField` langsung untuk edit `row.alamat` di form —
   `_searchCtrl` yang dimaksud prompt cuma ada DI DALAM
   `GooglePickupMapPickerScreen` (layar terpisah), bukan di baris list
   form.
2. **`GooglePickupMapPickerScreen._confirm()`** (baris ~248) — HANYA
   mengembalikan `GooglePickupMapPickerResult` (yang WAJIB berisi
   `alamat`+`lat`+`lng` sekaligus, lihat konstruktor baris 16-26) kalau
   `_addressPreview != null`. `_addressPreview` sendiri HANYA diisi lewat
   `_reverseCurrent()` (reverse-geocode dari `_center`, dipicu drag peta)
   atau `_onPickSuggestion()` (tap saran dropdown) — bukan dari
   `_searchCtrl.text` mentah. Tombol "Pilih Lokasi Ini" juga di-disable
   (`canConfirm = address != null && ...`) selama `_addressPreview`
   masih null (lihat `_GooglePickupBottomConfirmCard`, baris ~529).
   **Tidak ada jalur di mana user bisa confirm dengan alamat text
   tanpa koordinat valid** — struct hasil TIDAK MENGIZINKAN representasi
   "alamat ada, lat/lng null" sama sekali (field `lat`/`lng` non-nullable
   di `GooglePickupMapPickerResult`).
3. **`_pickExtraPickupLocation()`** (baris ~2084) — kalau
   `Navigator.pop` result `null` (user cancel/back), method langsung
   `return` SEBELUM `setState` — `row.alamat/lat/lng` sama sekali tidak
   disentuh. Task 3 di prompt ("pastikan baris tetap 'belum lengkap'
   setelah cancel") sudah otomatis benar by construction — tidak ada
   baris yang bisa jadi stale, karena tidak ada assignment parsial.
4. **`_isFormValid`** (baris ~574-620) — tombol "Cari Mitra" SUDAH
   memvalidasi setiap baris `_extraPickups` untuk `lat`/`lng` non-null,
   di KEDUA jalur (`butuhAlamatPickup` legacy baris 589-591, DAN
   `tipeLokasi=='jastip'` baris 608-611). Klaim prompt "tidak ada
   validasi sebelum tombol aktif" **tidak akurat** — validasi ini sudah
   ada sebelum Case 19 dibuat.

Kesimpulan: dengan kode saat ini, `_PickupRow.alamat != null` SELALU
berarti `lat`/`lng` juga non-null (tidak ada jalur assignment terpisah).
Task 1 dan 3 di prompt secara efektif **sudah terpenuhi oleh struktur
kode yang ada**, bukan bug yang perlu di-fix.

## Kandidat root cause LAIN yang saya temukan (belum terverifikasi ke device)

Saya cek jalur pengiriman payload (`_cariMitra()` →
`BiddingRepository.createOrder()`) dan menemukan satu titik yang
BERPOTENSI relevan ke gejala produksi (`pickups: null` walau user isi
banyak lokasi), meski saya TIDAK bisa pastikan ini match tanpa akses log
device asli:

**`bidding_repository.dart` baris 167**:
```dart
'pickups': ?((pickups != null && pickups.length > 1) ? pickups : null),
```
Array `pickups` (dari `_buildPickupsPayload()`) HANYA dikirim ke backend
kalau panjangnya **lebih dari 1**. `_buildPickupsPayload()` sendiri
menyusun array = [titik anchor pertama] + `_extraPickups` yang lengkap
(baris 793-830 `order_form_content.dart`). Kalau titik anchor pertama
(`_jemputAlamat`/`_pickupAlamat`) BELUM lengkap (null) TAPI user sudah
mengisi 1 baris `_extraPickups` via "+ Tambah Alamat Jemput" — array
hasilnya cuma berisi 1 elemen (extra row saja, anchor di-skip oleh guard
baris 809) → `length > 1` FALSE → `pickups` dikirim `null` ke backend,
padahal secara UI user merasa sudah "isi lokasi tambahan".

**TAPI**: `_isFormValid` (baris 596-604, jalur `tipeLokasi != null`)
mewajibkan `jemputOk` (titik anchor lengkap) SEBELUM tombol submit aktif
sama sekali — jadi secara teori kondisi "anchor kosong, extra terisi"
seharusnya sudah diblokir tombol CTA duluan. Untuk kasus produksi yang
dilaporkan (`harga_ajuan 648.200`, 3 lokasi), kalau order itu genuinely
tembus 3 titik lengkap, array `_buildPickupsPayload()` semestinya
panjang 3 (`>1`), jadi guard baris 167 pun semestinya TIDAK menghalangi.

**Saya tidak bisa memastikan mekanisme sebenarnya tanpa**:
- Log request body aktual dari device yang mengalami bug (device log /
  network capture), untuk lihat persis apa yang dikirim client saat itu.
- Kepastian order yang bermasalah lewat jalur `tipeLokasi=='jastip'`
  (form baru) atau `butuhAlamatPickup` legacy (kemungkinan kategori
  lama/berbeda validasi) — behavior `_isFormValid` beda code path untuk
  keduanya (baris 584-592 vs 595-613).
- Kemungkinan lain yang belum saya cek: race antara `setState` async
  (`_maybeRequestEstimasi`, GPS resolve di `_resolveLatLng()`) dan submit
  — di luar scope investigasi statis kode.

## Rekomendasi sebelum lanjut

1. Kalau ada akses ke database production untuk order dengan
   `harga_ajuan 648.200` yang dimaksud — cek `kategoris.tipe_lokasi` &
   `butuh_alamat_pickup` dari kategori order tsb, untuk pastikan jalur
   validasi mana yang seharusnya berlaku.
2. Kalau bisa reproduce manual (isi 3 lokasi via form asli, submit, cek
   payload network di proxy/devtools) — itu akan memastikan/membantah
   dugaan guard `length > 1` di atas jauh lebih cepat daripada trace kode
   lebih lanjut.
3. Task 2 di prompt (UX warning saat user ketik di search box tapi belum
   pilih saran) tetap masuk akal sebagai UX improvement independen dari
   root cause — TAPI itu bukan fix untuk silent-data-loss karena
   `_confirm()` sudah tidak bisa dipanggil dengan alamat tanpa koordinat
   (lihat poin 2 di atas). Belum saya kerjakan karena ini murni UX polish,
   nunggu konfirmasi bug utamanya dulu.

**Belum ada perubahan kode.** Menunggu arahan lanjutan (device log/repro
manual) sebelum menulis fix — supaya tidak salah sasaran.
