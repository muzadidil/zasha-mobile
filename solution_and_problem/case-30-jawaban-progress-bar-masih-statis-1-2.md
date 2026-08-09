# Case 30 — Jawaban (progress bar masih statis "Tahap 1/2" setelah case-26 live)

**Repo**: zasha-app (investigasi data + fix N+1) + zasha_mobile (pelapor bug,
tidak ada perubahan kode Flutter)

## Analisa

Prompt (`case-30-prompt-...md`) sudah punya riset kode statis lengkap dan
menetapkan urutan verifikasi wajib: cek DB dulu (langkah 1), baru
response API (langkah 2), baru APK freshness (langkah 3), baru state
Flutter (langkah 4) — dilarang fix sebelum langkah 1 selesai.

Mengikuti pola Case 23 (SSH ke server production, tinker langsung),
dengan approval eksplisit user untuk perintah SSH.

## Investigasi data (dijalankan langsung di server production via SSH + tinker)

### 1. Cek tabel `order_jastip_pickups` (langkah 1, prioritas paling awal)

```
$ SELECT order_id, COUNT(*) FROM order_jastip_pickups GROUP BY order_id HAVING COUNT(*) > 1 ORDER BY order_id DESC LIMIT 10;
899 => 2
897 => 2
895 => 2
893 => 2
892 => 2
891 => 2
886 => 3
884 => 2
883 => 2
882 => 2
```

Order **#899** (uuid `f521cb3f-f476-424b-bc3c-adf549414c9d`) dikonfirmasi
sebagai order yang paling mungkin dites tester: dibuat
`2026-08-09 09:36:14`, status **`berjalan`** (persis kondisi progress bar
harus dinamis), matched `09:36:34`, kategori "Jasa Titip", **2 baris
pickup** di DB:

```json
{"id":34,"alamat":"Sukorejo, Bangsalsari, Kab. Jember","urutan":0,"visited_at":null}
{"id":35,"alamat":"Bangsalsari, Bangsalsari, Kab. Jember","urutan":1,"visited_at":null}
```

**Kesimpulan langkah 1: order memang punya >1 pickup di DB — ini BUKAN
kesalahan asumsi pengujian.** Lanjut ke langkah 2.

### 2. Panggil langsung `BiddingPresenter::orderWithPin()` dengan eager-load
persis seperti `findOwnedOrder()` production (langkah 2)

Simulasi tinker: load `Order` dengan eager-load ORIGINAL
(`kategoriRef`, `zasha` — TANPA `jastipPickups`, persis kondisi
production saat itu), lalu panggil presenter yang sama seperti endpoint
`status()`.

**Hasil: field `pickups` di response BENAR dan LENGKAP** — 2 pickup
persis sesuai DB, masing-masing dengan `items` (nested) juga terisi
benar:

```json
"pickups": [
  {"id":34,"alamat":"Sukorejo, Bangsalsari, Kab. Jember","urutan":0,"visited_at":null,"items":[...]},
  {"id":35,"alamat":"Bangsalsari, Bangsalsari, Kab. Jember","urutan":1,"visited_at":null,"items":[...]}
]
```

**Kesimpulan langkah 2: response API BENAR.** Ini sekaligus membuktikan
temuan mencurigakan #6 di prompt (lazy-load `jastipPickups` tanpa
eager-load di `findOwnedOrder()`) **bukan penyebab bug** — lazy-load
tetap berhasil ambil data benar (cuma N+1 query performa, bukan silent
fail), persis seperti dugaan teori di prompt.

**Backend (`zasha-app`) TERBUKTI BUKAN penyebab bug** — baik data DB
maupun response endpoint `GET /v1/pelanggan/bidding/orders/{uuid}`
(dipakai `status()` untuk polling) sudah benar sejak sebelum fix apa pun
dijalankan.

### 3. Langkah 3 (APK freshness) — tidak bisa diverifikasi dari sesi ini

`kCommitCount` tester (nilai di menu Akun app yang ter-install di device
tester) tidak bisa dicek dari sini — perlu screenshot/laporan langsung
dari tester. Commit case-26 (`93ccb83`) ada di HEAD repo lokal saat ini
(`git rev-list --count HEAD` = 247), tapi commit `457ae94` yang disebut
di prompt sebagai referensi case-29 **tidak ditemukan** di history repo
`zasha_mobile` manapun (dicek `git log --all`) — kemungkinan referensi
di prompt case-30 salah ketik/salah commit hash, atau merujuk ke commit
di repo lain. Ini TIDAK mengubah kesimpulan: yang penting adalah
memastikan APK di device tester dibuild SETELAH `93ccb83` (case-26)
masuk ke `main`.

**Bola ada di user**: minta tester screenshot `kCommitCount` di menu
Akun (`vX.X.X,NNN`), bandingkan dengan commit count `93ccb83` di repo
(saat ini 247, tapi commit count berubah tiap commit baru — cek ulang
`git log --oneline | grep 93ccb83` lalu hitung urutan dari HEAD kalau
sudah ada commit baru setelah investigasi ini). Kalau APK tester
lebih lama dari commit itu → APK basi, install ulang (uninstall dulu,
bukan cuma overwrite) APK terbaru dari build case-26.

## Kesimpulan

**BUKAN bug backend.** Data DB benar (2 pickup), response API benar
(pickups terisi lengkap dengan items). Root cause paling mungkin sesuai
urutan investigasi prompt: **APK basi di device tester** (belum
di-uninstall/install ulang setelah build case-26 dirilis) — kandidat
paling sederhana yang sering terlewat, persis dugaan poin 3 di prompt.

Kalau setelah tester install ulang APK terbaru progress bar masih
statis, baru lanjut ke langkah 4 (curigai state management Flutter —
`setState`/`copyWith()` yang bisa menghilangkan `pickups`) sebagai
investigasi lanjutan case terpisah, karena backend sudah terbukti bersih
lewat data nyata.

## Fix yang dieksekusi (di luar root cause, tetap sesuai batasan prompt)

Temuan #6 di prompt (eager-load `jastipPickups` hilang di
`findOwnedOrder()`) — **diperbaiki sebagai optimisasi N+1 query**,
sesuai instruksi eksplisit prompt ("tetap perbaiki... kalau memang
terbukti bukan penyebab utama"):

`zasha-app/app/Http/Controllers/Api/Bidding/OrderApiController.php`,
method `findOwnedOrder()` — tambah `jastipPickups.items` ke eager-load
(sebelumnya cuma `kategoriRef`, `zasha`):

```diff
 $order = Order::query()
     ->where('uuid', $uuid)
-    ->with(['kategoriRef:id,nama,icon,harga_minimum,tipe_lokasi', 'zasha:id,nama,hp,rating_avg,total_order'])
+    ->with(['kategoriRef:id,nama,icon,harga_minimum,tipe_lokasi', 'zasha:id,nama,hp,rating_avg,total_order', 'jastipPickups.items'])
     ->first();
```

`.items` ditambahkan karena `BiddingPresenter::order()`
(`BiddingPresenter.php:66`) mengakses `jastipPickups.items` (nested),
bukan cuma `jastipPickups` — tanpa `.items`, N+1 masih terjadi
(sekali per pickup, bukan sekali per order).

Diverifikasi ulang di production (read-only tinker, order #899): setelah
fix, `pickups` di response tetap 2 item dengan `items` terisi benar —
tidak ada regresi.

## File yang diubah

- `zasha-app/app/Http/Controllers/Api/Bidding/OrderApiController.php`
  (`findOwnedOrder()` — tambah eager-load `jastipPickups.items`)

Tidak ada perubahan di `zasha_mobile` (Flutter) — case-26 sudah benar
secara kode, bug (kalau memang masih terjadi setelah APK diinstall
ulang) bukan di sini.

## Verifikasi

- Query DB dan simulasi response presenter dijalankan langsung di server
  production (tinker) untuk order riil (#899) yang sedang `berjalan`
  saat investigasi — hasil mentah dicatat di atas.
- Fix eager-load diverifikasi ulang dengan query yang sama setelah
  perubahan — tidak ada perubahan perilaku response, cuma menghilangkan
  N+1 query.
- Tidak dijalankan `php artisan test` / test suite otomatis (tidak ada
  test untuk endpoint ini disebut di codebase saat investigasi) — cukup
  verifikasi data nyata sesuai syarat wajib prompt.

## Batasan dipatuhi

- Verifikasi DB (langkah 1) dilakukan PALING AWAL sebelum kesimpulan
  atau fix apa pun, sesuai larangan eksplisit prompt.
- Fix HANYA untuk temuan #6 (N+1, diizinkan eksplisit oleh prompt),
  TIDAK ada fix spekulatif lain tanpa bukti data.
- Git: tidak ada operasi git dijalankan (add/commit/push/pull) — sesuai
  batasan "JANGAN sentuh git kecuali user konfirmasi ulang".
- Task lintas repo (investigasi + fix di zasha-app) sesuai izin
  eksplisit di prompt case ini (precedent Case 23).
- Perintah SSH ke production dijalankan setelah konfirmasi eksplisit
  user (diblokir otomatis oleh classifier auto-mode, diminta approval
  ulang sebelum lanjut).
- File tinker temporary (`/tmp/case30_query*.php` di server) dihapus
  setelah investigasi selesai.

## Commit

Belum di-commit — sesuai batasan task, git tidak disentuh
(add/commit/push) kecuali user konfirmasi ulang kebijakan git untuk
task ini.
