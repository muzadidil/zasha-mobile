# Case 31 — Prompt (bagian zasha_mobile SAJA)

> Terkait Case 26 (progress bar dinamis Jastip). **Baca
> `case-26-jawaban-progress-bar-dinamis-jastip-pelanggan.md` DAN
> `case-30-jawaban-progress-bar-masih-statis-1-2.md` (kalau sudah ada)
> di `zasha_mobile/solution_and_problem/` DULU.** Case-30 sudah
> membuktikan logic dinamis `OrderStepper` case-26 SUDAH BENAR — case
> ini BUKAN memperbaiki bug, murni **restyle visual**.

## Latar belakang

User sudah lihat 2 progress bar berbeda yang ada sekarang:

1. **`OrderStepper`** (`order_stepper.dart`, dipakai layar order jastip
   FORM BIASA setelah sepakat/berjalan) — style **garis horizontal +
   lingkaran kecil bernomor**, TOTAL TAHAP DINAMIS mengikuti jumlah
   `pickups` (case-26, sudah benar & terverifikasi).
2. **`_JastipTimeline`** (`jastip_order_screen.dart:1484-1543`, dipakai
   layar **Jastip Katalog/Toko**) — style **node bulat besar (26px)
   dengan ikon centang + label di bawah**, mirip Shopee. TOTAL TAHAP
   **FIXED 5** (Hubungi Toko/Nego Ongkir/Diambil/Diproses/Selesai),
   berdasarkan `status` order, BUKAN jumlah lokasi.

User eksplisit: `_JastipTimeline` (poin 2) **visualnya sudah bagus,
JANGAN DIUBAH SAMA SEKALI** — murni jadi REFERENSI gaya. Yang perlu
diubah adalah **`OrderStepper`** (poin 1): **ganti visualnya total**
supaya tampil dengan gaya yang sama seperti `_JastipTimeline`/
`_StageNode` (node bulat + centang + label di bawah + garis
penghubung) — TAPI logic jumlah tahapnya **TETAP DINAMIS** seperti
case-26 (mengikuti `pickups.length`), **BUKAN** di-hardcode jadi 5
tahap seperti punya jastip toko.

Instruksi user eksplisit: **"progres bar seperti jastip toko. tapi
dinamis tidak seperti jastip toko yg fix 5."**

## Tugas

Restyle `OrderStepper` (`order_stepper.dart`) — ganti method `build()`
supaya menggambar tiap tahap dengan gaya visual `_StageNode`
(`jastip_order_screen.dart:1545-1610`, cek lengkap sampai akhir class
untuk detail styling teks label di bawahnya) — TANPA mengubah:

- `_isMultiPickup`, `_labels`, `_activeIdx` (logic penentuan jumlah
  tahap & tahap aktif — SUDAH BENAR, case-26, JANGAN disentuh).
- Constructor/parameter publik (`status`, `kategoriNama`, `pickups`) —
  supaya kedua pemanggil (`order_matched_content.dart:558-562`,
  `matched_screen.dart:882-886`) tidak perlu diubah sama sekali.
- Mode default (non-multi-pickup, `pickups.length <= 1`) — styling baru
  ini berlaku untuk KEDUA mode (default 2-tahap MAUPUN multi-pickup
  N-tahap), cuma GANTI TAMPILAN VISUALNYA, bukan menambah cabang mode
  baru. Definisi tahap (2 vs N) tetap dari `_labels`/`_activeIdx` yang
  sudah ada.

### Detail visual yang harus ditiru dari `_StageNode` (referensi, JANGAN diubah sumbernya)

- Lingkaran 26×26, bentuk `BoxShape.circle`.
- Tahap **selesai** (`done`): navy solid + ikon `Icons.check_rounded`
  putih di tengah.
- Tahap **aktif** (`active`): navy solid + border emas (`AppColors.gold`)
  tebal 2.5 + `boxShadow` navy alpha 0.25 (efek glow tipis) + dot emas
  kecil (8×8) di tengah lingkaran.
- Tahap **belum** (bukan done/active): putih + border abu tipis
  (`AppColors.slate200`).
- Label teks di bawah tiap lingkaran (jarak 5px), style teks ikuti
  yang dipakai `_StageNode` lanjutan (baca sampai akhir class di file
  sumber untuk detail lengkap ukuran font/warna).
- Garis penghubung horizontal antar node — cek bagaimana
  `_JastipTimeline.build()` (baris 1506-1543) menyusun `Row` +
  `Expanded` + garis, ikuti pola margin/alignment yang sama supaya
  hasilnya benar-benar senada, bukan cuma mirip sepintas.

### Baris ringkasan teks bawah (yang sekarang ada di `OrderStepper`, format "Tahap X/2 —..." / "Lokasi X/N — ...")

Putuskan sendiri (laporkan sebelum eksekusi): apakah baris ringkasan
teks ini dipertahankan di bawah timeline baru (`_JastipTimeline`
sendiri TIDAK punya baris ringkasan seperti ini, cuma node+label), atau
dihapus karena sudah representatif lewat label per-node. Rekomendasi:
kalau dihapus, pastikan tidak kehilangan informasi penting (nama tahap
untuk kategori non-jastip, `_tahap1Label` yang beda-beda per kategori)
— label per-node sudah cukup mewakili asalkan `_labels` tetap dipakai
sebagai sumber teks.

## ANALISA DULU (wajib sebelum ubah kode apa pun)

1. Baca `_StageNode` dan `_JastipTimeline` LENGKAP (termasuk bagian
   teks label yang belum sempat terbaca di eksplorasi awal — cek dari
   baris 1545 sampai akhir class) untuk detail styling teks lengkap.
2. Pastikan tidak ada dependency `_StageNode`/`_JastipTimeline` yang
   sebenarnya private ke file `jastip_order_screen.dart` (kelas privat
   dengan underscore `_`) — kalau iya, `OrderStepper` harus bikin
   widget node SENDIRI yang meniru visualnya (duplikasi kode kecil
   yang wajar, BUKAN import lintas file widget privat), bukan
   mencoba re-use class privat itu langsung.
3. Verifikasi ulang kedua titik pemanggil `OrderStepper` — pastikan
   tidak ada asumsi ukuran/tinggi widget yang di-hardcode di
   parent (`order_matched_content.dart`/`matched_screen.dart`) yang
   bisa jadi rusak kalau tinggi widget baru berbeda dari yang lama
   (garis-tipis vs lingkaran-26px lebih tinggi).
4. Laporkan rencana (struktur widget baru, keputusan soal baris
   ringkasan teks) SEBELUM eksekusi kode.

## Batasan

- **`jastip_order_screen.dart` (`_JastipTimeline`, `_StageNode`):
  JANGAN DIUBAH SAMA SEKALI** — murni referensi visual untuk ditiru,
  bukan target edit.
- Scope: **zasha_mobile SAJA**, cuma `order_stepper.dart` (dan mungkin
  penyesuaian kecil layout di 2 file pemanggil KALAU memang perlu
  akibat perubahan tinggi widget — laporkan dulu kalau ini terjadi).
- Logic dinamis (`_isMultiPickup`/`_labels`/`_activeIdx`) — TIDAK
  BOLEH diubah, cuma tampilannya.
- Perubahan minimal & targeted — jangan refactor widget lain di luar
  `OrderStepper`.
- **Git: JANGAN sentuh sama sekali** (add/commit/push/pull) kecuali
  user konfirmasi ulang kebijakan git untuk task ini.
- Tunjukkan diff sebelum/sesudah.
- Setelah selesai: tulis `case-31-jawaban-orderstepper-gaya-shopee.md`
  di `zasha_mobile/solution_and_problem/` (format ikuti case-26:
  analisa, implementasi, verifikasi, file yang diubah, commit).
