# Case 32 — Prompt (bagian zasha_mobile, pasangan dari zasha-app)

> **Baca `case-32-prompt-tolak-koreksi-harga-item.md` di
> `zasha-app/solution_and_problem/zasha-app/` DULU** — file itu berisi
> revisi keputusan lama (dulu "tidak ada tolak", sekarang direvisi ada
> tolak) + detail endpoint baru yang perlu dipanggil dari sisi ini.
> Endpoint backend `PATCH .../pickup-items/{itemId}/tolak` harus SUDAH
> ADA/disepakati strukturnya sebelum case ini dieksekusi penuh.

## Latar belakang

User melihat langsung di device: area kosong di bawah tombol
Chat/Telepon pada layar order jastip (`order_matched_content.dart`)
seharusnya menampilkan **rincian item per lokasi**, dan kalau mitra
mengajukan perubahan harga, itu juga tampil di situ dengan mekanisme
terima/tolak.

Riset kode (read-only) menemukan: **fondasi data & network layer
SUDAH LENGKAP**, cuma **widget tampilannya belum pernah dibangun** di
layar yang aktif sekarang.

### SUDAH ADA (siap pakai, jangan dibangun ulang)

- Model `PickupItem` (`domain/bidding_order.dart:126-176`) — field
  `id`, `namaItem`, `qty`, `hargaSatuan`, `subtotal`, `urutan`,
  `status`, `koreksiExpiredAt` — semua sudah di-parse dari API.
- `BiddingOrder.applyKoreksiHarga(...)` (~baris 504-538) — optimistic
  update 1 item tanpa refetch penuh.
- Event realtime `RincianItemDikoreksiEvent`
  (`core/realtime/pusher_service.dart:610-631`) — payload lengkap
  (itemId, namaItem, qty, hargaSatuanLama/Baru, lokasiNama, status,
  koreksiExpiredAt).
- Repository `kunciPickupItem(uuid, itemId, {hargaSatuanOverride})`
  (`data/bidding_repository.dart:233-250`) — sudah ada, panggil PATCH
  kunci, return `BiddingOrder` baru.
- Referensi UI SEBAGIAN sudah pernah dibuat di file **legacy**
  `matched_screen.dart` (`_buildKoreksiBanner`, ~baris 1502-1580) —
  banner reaktif saat event koreksi baru masuk, dengan tombol
  kunci/dismiss. File ini **tidak dirujuk router lagi** (dikonfirmasi
  riset case-26/30) — JANGAN dijadikan target edit, tapi BOLEH dibaca
  sebagai referensi pola kode/struktur data yang sudah pernah bekerja.

### BELUM ADA (perlu dibangun di case ini)

- Widget **permanen** (bukan cuma reaktif-saat-event) yang me-render
  `order.pickups[i].items` sebagai daftar rincian tetap, di layar AKTIF
  `order_matched_content.dart`. Sekarang event
  `RincianItemDikoreksiEvent` di file ini cuma trigger `_poll()`
  (refetch), TIDAK ada UI dedicated (baris 263-271, komentar eksplisit
  soal ini).
- Repository method baru `tolakPickupItem(uuid, itemId)` (mirror
  `kunciPickupItem`, panggil endpoint baru dari case pasangan
  `zasha-app`).
- Handling status baru `ditolak` di model `PickupItem` (kalau ada
  validasi/enum ketat untuk field `status`, pastikan value baru ini
  diterima, tidak dianggap invalid/default fallback yang salah).

## Tugas

Bangun widget rincian item di `order_matched_content.dart`, tampil di
area yang sudah ditunjuk user (bawah Chat/Telepon), dengan aturan UX
berikut (dikonfirmasi eksplisit oleh user, JANGAN diubah tanpa tanya):

1. **Render semua item per pickup** — nama, qty, harga satuan,
   subtotal, dikelompokkan per lokasi (konsisten dengan urutan
   `pickups[i].urutan`).
2. **Item status `ditolak`** — tampil **dicoret** (strikethrough),
   TIDAK dihitung ke subtotal/total yang ditampilkan (harus konsisten
   dengan backend yang sudah exclude ini dari perhitungan resmi).
3. **Item status `pending`** (baru dikoreksi mitra, menunggu respons) —
   tampilkan:
   - Harga baru dari mitra (dan idealnya harga lama untuk perbandingan
     visual, kalau data itu tersedia dari event/state terakhir).
   - **SATU tombol: "Tolak"** — TIDAK ADA tombol "Setuju"/"Kunci"
     terpisah. Diam/tidak disentuh = otomatis "setuju" lewat mekanisme
     auto-accept 60 detik backend yang SUDAH ADA (`statusEfektif()`,
     TIDAK diubah).
   - **Dua baris keterangan** (teks statis, persis kalimat yang
     diminta user):
     - *"Tolak jika perubahan harga tidak sesuai dengan kamu"*
     - *"Abaikan jika kamu setuju"*
   - Tombol "Tolak" memanggil repository method baru
     `tolakPickupItem(uuid, itemId)` → item jadi status `ditolak` (poin
     2 di atas).
4. **TIDAK ADA countdown/angka detik yang ditampilkan** di widget ini
   sama sekali. Alasan eksplisit dari user: countdown cuma berguna
   untuk MENDORONG pelanggan MEMBUKA order secepatnya (supaya adil ke
   mitra yang menunggu) — begitu pelanggan sudah membuka/melihat layar
   ini, mereka SUDAH "menyentuh"-nya, jadi tekanan visual countdown
   tidak relevan lagi. Auto-accept 60 detik backend TETAP JALAN diam-
   diam di background, TIDAK ditampilkan angkanya ke pelanggan.
5. **Item status `dikunci`** (sudah final, manual atau auto-timeout) —
   tampilkan harga final apa adanya, tanpa tombol aksi apa pun (sudah
   selesai diputuskan).

## ANALISA DULU (wajib sebelum ubah kode apa pun)

1. Baca `_buildKoreksiBanner` di `matched_screen.dart` (legacy) untuk
   pola struktur data/state yang sudah pernah dipakai — JANGAN copy
   mentah kalau ada bagian yang tidak relevan lagi (mis. tombol
   "Setuju"/dismiss yang tidak dipakai lagi di desain baru ini).
2. Konfirmasi kontrak API endpoint baru `tolak` dari case pasangan
   `zasha-app` (path, method, body, response) — SELARASKAN sebelum
   implementasi repository method, jangan asumsi struktur sendiri.
3. Tentukan bagaimana notifikasi push (FCM) yang mendorong pelanggan
   membuka app SEBELUM mereka sampai di layar ini — ini kemungkinan
   sudah ada dari mekanisme `sendFcmKoreksiHarga()` backend (case-07)
   yang sudah mengirim FCM saat mitra koreksi harga; case ini TIDAK
   perlu membangun push notification baru, cukup pastikan tap notif
   itu mengarahkan ke layar yang sekarang punya widget rincian item ini
   (cek `fcm_service.dart` routing untuk type `rincian_item_dikoreksi`
   kalau ada, verifikasi arahnya benar ke sini).
4. Cek apakah `matched_screen.dart` (legacy, tidak dirujuk router) juga
   perlu disentuh — TIDAK PERLU kecuali diminta terpisah, fokus cuma
   `order_matched_content.dart` (jalur aktif).
5. Laporkan rencana (struktur widget, state yang dipakai untuk
   render list item, titik pemasangan di layout existing) SEBELUM
   eksekusi kode.

## Batasan

- Scope: **zasha_mobile SAJA** untuk file ini — endpoint backend
  dikerjakan di case pasangan `zasha-app`.
- Style/UI: silakan sesuaikan tema app yang sudah ada (tidak ada
  spesifikasi visual detail dari user selain struktur konten di atas).
- `matched_screen.dart` (legacy) — JANGAN diubah, cuma boleh dibaca
  sebagai referensi.
- Auto-accept 60 detik backend — TIDAK diubah dari sisi ini (repo lain
  yang pegang logic itu).
- Perubahan minimal & targeted — jangan refactor `order_matched_content.dart`
  di luar area rincian item ini.
- **Git: JANGAN sentuh sama sekali** (add/commit/push/pull) kecuali
  user konfirmasi ulang kebijakan git untuk task ini.
- Tunjukkan diff sebelum/sesudah.
- Setelah selesai: tulis `case-32-jawaban-tolak-koreksi-harga-item.md`
  di `zasha_mobile/solution_and_problem/` (format ikuti case-26:
  analisa, implementasi, verifikasi, file yang diubah, commit).
