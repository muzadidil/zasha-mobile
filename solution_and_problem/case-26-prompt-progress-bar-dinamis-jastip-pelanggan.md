# Case 26 — Prompt (bagian zasha_mobile / Flutter pelanggan)

> Terkait Case 15 (checkpoint tracking mitra jastip). Baca
> `case-15-jawaban-*.md` di `zasha_mobile/solution_and_problem/` untuk
> konteks data `pickups[]` sisi pelanggan.

## Latar belakang (sudah diinvestigasi, JANGAN diulang)

User melaporkan progress bar di layar order jastip sisi pelanggan
(`matched_screen.dart`) selalu tampil statis **"Tahap 1/2 —
Dikerjakan"**, tidak mengikuti jumlah lokasi order jastip yang
sesungguhnya (mis. order 2 titik, 5 titik, 10 titik — teksnya selalu
sama "1/2").

Riset kode (read-only, sudah dilakukan) menemukan **ada 2 widget
progress terpisah** di `matched_screen.dart`, keduanya independen satu
sama lain:

1. **`OrderStepper`** (`lib/features/pelanggan/order/widgets/order_stepper.dart`)
   — inilah sumber teks "Tahap X/2" yang dikeluhkan. `_activeIdx`
   (baris 38-40) murni derive dari `order.status`
   (`sepakat`/`berjalan` → index 0, `selesai` → index 1) — **hardcode
   2 tahap, sama sekali tidak terkait jumlah `pickups`.** Dipanggil
   dari `matched_screen.dart:882-885`.
2. **`_buildPickupChecklist`** (`matched_screen.dart:1597-1666`,
   judul "PROGRES LOKASI JEMPUT") — **ini SUDAH dinamis dan BENAR**,
   loop `for (var i = 0; i < pickups.length; i++)`
   (baris 1617), status per titik dari `pickups[i].visitedAt != null`
   (baris 1625, 1629, 1649). Dipanggil dari
   `matched_screen.dart:900-903`, HANYA render kalau
   `order.pickups != null && order.pickups!.length > 1`.

**Kesimpulan: data yang dibutuhkan SUDAH TERSEDIA di model, TIDAK ADA
dependency backend.** Model `BiddingOrder` (`lib/features/pelanggan/order/domain/bidding_order.dart`)
sudah punya field `pickups` (List<PickupPoint>, baris 278) dengan
`visitedAt` per titik (class `PickupPoint`, baris 184-223), di-parse
dari `fromJson` (baris 420-425) — response API yang sama dipakai
`_buildPickupChecklist` yang sudah jalan benar.

## Tugas

Ubah `OrderStepper` supaya labelnya mengikuti jumlah lokasi order
jastip yang sesungguhnya, BUKAN hardcode "Tahap X/2".

- Order kategori **non-jastip** atau **jastip 1 titik** (`pickups`
  null atau `length <= 1`): perilaku `OrderStepper` **TIDAK BERUBAH**
  — tetap "Tahap 1/2"/"Tahap 2/2" seperti sekarang (dua tahap generik:
  dikerjakan → selesai), supaya kategori lain (ojek dst) tidak
  terdampak.
- Order **jastip multi-lokasi** (`pickups.length > 1`): `OrderStepper`
  menampilkan total tahap = jumlah pickup (+1 kalau perlu tahap
  terakhir "selesai" terpisah — putuskan berdasarkan pola yang sudah
  ada di `_buildPickupChecklist`, JANGAN bikin definisi tahap baru yang
  beda dari situ), dan tahap aktif dihitung dari
  `pickups.where((p) => p.visitedAt != null).length` dikombinasikan
  status order (`sepakat`/`berjalan`/`selesai`).

## ANALISA DULU (wajib, sebelum ubah kode apa pun)

1. Baca `order_stepper.dart` penuh — pahami struktur `_labels` dan
   `_activeIdx` yang sekarang, dan API publik widget ini (parameter apa
   saja yang diterima) supaya perubahan signature-nya (kalau perlu
   tambah parameter `pickups`) tidak merusak pemanggil lain di luar
   `matched_screen.dart` (grep semua tempat `OrderStepper(` dipakai —
   dokumen `order_stepper.dart:5-14` disebut "sengaja generik untuk
   semua kategori order, TIDAK bergantung ke jastip_toko", jadi
   mungkin dipakai di layar/kategori lain juga).
2. Tentukan definisi "tahap" yang konsisten dengan
   `_buildPickupChecklist` — supaya kedua widget yang tampil bersamaan
   di layar yang sama tidak menampilkan angka yang kontradiktif (mis.
   checklist bilang "2 dari 5 lokasi selesai" tapi stepper bilang
   "Tahap 1/2").
3. Pertimbangkan: apakah kedua widget ini (`OrderStepper` +
   `_buildPickupChecklist`) untuk jastip multi-lokasi sebaiknya
   digabung jadi satu tampilan (menghindari duplikasi informasi tahap),
   atau tetap dipisah tapi datanya konsisten? Laporkan rekomendasi,
   JANGAN gabung widget tanpa konfirmasi user dulu (di luar scope kalau
   ternyata perlu perubahan struktur UI yang besar).
4. Laporkan temuan + rencana singkat (perubahan signature, definisi
   tahap yang dipakai) SEBELUM eksekusi kode.

## Batasan

- Scope: **zasha_mobile saja**, murni sisi pelanggan. Tidak ada
  perubahan backend (`zasha-app`) — data sudah tersedia dari API yang
  ada.
- Order non-jastip atau jastip 1-titik: **tidak boleh berubah
  perilaku/tampilannya sama sekali** — cek dengan guard eksplisit
  `pickups != null && pickups.length > 1`, sama seperti guard yang
  sudah dipakai `_buildPickupChecklist`.
- Perubahan minimal & targeted — jangan refactor `matched_screen.dart`
  di luar widget stepper ini.
- **Git: JANGAN sentuh sama sekali** (add/commit/push/pull) kecuali
  user konfirmasi ulang kebijakan git untuk task ini.
- Tunjukkan diff sebelum/sesudah tiap perubahan.
- Setelah selesai: tulis
  `case-26-jawaban-progress-bar-dinamis-jastip-pelanggan.md` di
  `zasha_mobile/solution_and_problem/` (format ikuti case-19: analisa,
  implementasi, verifikasi, file yang diubah, commit).
