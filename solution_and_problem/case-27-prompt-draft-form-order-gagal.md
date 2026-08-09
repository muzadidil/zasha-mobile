# Case 27 — Prompt (bagian zasha_mobile / Flutter pelanggan)

## Latar belakang (skenario nyata dari user, JANGAN disederhanakan jadi kasus lain)

Pelanggan mengisi form posting order jastip lengkap — banyak field,
termasuk rincian belanja di **banyak lokasi berbeda** (skenario
contoh: sampai 10 titik lokasi berbeda, tiap titik ada rincian item +
harga). Order berhasil di-post, tapi **tidak ada mitra yang mengambil
order tersebut** sampai akhirnya expired/timeout (habis waktu tunggu,
§7.2 spec) — ini kegagalan yang **BUKAN kesalahan pelanggan sama
sekali**, murni tidak ada mitra yang available/mau ambil.

Pelanggan lalu berpikir "order lagi saja" — dan mendapati **seluruh
form kosong lagi dari nol**, harus isi ulang semua field dan alamat
yang tadi sudah capek-capek diisi. Ini yang dikeluhkan sebagai sangat
menjengkelkan.

## Aturan bisnis yang WAJIB diikuti persis (sudah dikonfirmasi user, JANGAN diubah tanpa tanya ulang)

1. **Draft form dipertahankan SELAMA pelanggan masih berada di alur
   form order yang sama** — termasuk kalau order yang baru saja
   di-post berakhir gagal/expired/batal (karena kesalahan sistem,
   bukan salah pelanggan) dan pelanggan mau coba post ulang.
2. **Draft di-reset/dibuang begitu pelanggan keluar dari halaman post
   order** (navigasi balik ke halaman utama/home). User eksplisit:
   *"pokoknya keluar dari halaman post order itu reset"* — ini murni
   soal pelanggan sendiri yang memutuskan pindah/batal (ganti pikiran,
   mau pilih kategori lain, dll), bukan kesalahan sistem, jadi wajar
   direset.
3. **Draft di-reset begitu order berhasil di-post (sukses)** — form
   kembali kosong seperti alur normal sekarang.
4. **Draft TIDAK PERNAH persisten lintas sesi app** — bukan disimpan
   permanen (`SharedPreferences`/DB lokal jangka panjang). User
   eksplisit: *"karena ini sifatnya sementara, ya tidak permanen,
   kasian resource-nya"*. Cukup state di memori (state management app,
   mis. Provider/Riverpod/Bloc yang dipakai project — cek konvensi yang
   sudah ada) yang hidup selama widget tree form/alur order itu belum
   ter-dispose.
5. **Cuma 1 slot draft** (draft order terakhir yang gagal/dibatalkan
   sistem), BUKAN riwayat banyak draft. User eksplisit: *"draf selalu
   reset kecuali riwayat"* — draft ini adalah mekanisme TERPISAH dari
   fitur "Order Lagi" di halaman Riwayat Order (§7.3 spec, yang sudah
   ada, redirect ke form lalu diisi ulang dari data riwayat tersimpan
   di server). Jangan gabungkan atau bingungkan dua mekanisme ini.

## Tugas

Implementasikan draft form sementara (in-memory, per sesi alur form
aktif) untuk form posting order jastip di `zasha_mobile`, mengikuti 5
aturan di atas persis.

## ANALISA DULU (wajib, sebelum ubah kode apa pun)

1. Cari state management yang dipakai form posting order jastip
   sekarang (kemungkinan terkait `case-01`, `case-02`, `case-07` —
   baca `case-07-jawaban-jastip-multi-lokasi-MASTER-SPEC.md` di
   `zasha_mobile/solution_and_problem/` untuk konteks struktur form
   multi-lokasi). Tentukan provider/controller/state class yang
   memegang semua field form (kategori, deskripsi, budget, lokasi
   A/B, metode bayar, timeout, DAN rincian item per lokasi untuk
   jastip).
2. Cari titik-titik berikut secara presisi (sebutkan file:line):
   - Di mana form di-reset/dikosongkan sekarang? (kemungkinan
     `dispose()` widget, atau reset eksplisit setelah submit sukses)
   - Di mana request POST order dikirim, dan bagaimana kegagalan
     (network timeout ATAU response expired/gagal dari server)
     ditangani sekarang — apakah form ikut ke-reset saat gagal, atau
     cuma tampil snackbar error dan form tetap ada (based on laporan
     user, kemungkinan besar KESELURUHAN alur "post order → gagal →
     balik ke awal" yang mereset, bukan spesifik 1 baris reset saja)?
   - Titik navigasi keluar dari halaman form (tombol back, ke
     home) — pastikan solusi reset-nya menyasar titik ini secara
     spesifik.
3. Tentukan mekanisme paling minim risiko untuk "pertahankan slot
   draft in-memory": kemungkinan cukup naikkan lifetime state
   form/provider dari widget-scoped (mati saat form widget di-dispose)
   ke app-level/lebih tinggi scope-nya (tetap hidup meski widget form
   sempat unmount lalu mount lagi dalam alur yang sama) — TANPA
   menyentuh `SharedPreferences` atau storage lokal permanen apa pun
   (melanggar aturan #4 kalau dipakai).
4. Definisikan persis apa yang dimaksud "order gagal karena sistem"
   yang men-trigger draft dipertahankan — vs "order sukses" yang
   men-trigger reset. Kemungkinan kondisi: order berhasil di-POST
   (201/sukses) TAPI kemudian statusnya jadi `expired` (tidak ada
   mitra ambil) → saat itu pelanggan kembali ke form (entah lewat
   tombol apa yang ada sekarang di halaman order expired) → draft
   harus terisi. Cari/konfirmasi tombol/alur apa yang membawa
   pelanggan dari "order expired" balik ke "form order baru" — apakah
   sudah ada tombolnya sekarang, atau perlu dibuat.
5. Laporkan peta lengkap (state management dipakai, titik reset,
   titik submit, mekanisme in-memory yang diusulkan) SEBELUM eksekusi
   kode.

## Batasan

- Scope: **zasha_mobile saja**, murni state management sisi client.
  Tidak ada perubahan backend — order gagal/expired sudah jadi state
  yang dikirim server (asumsi; verifikasi di analisa #4).
- **JANGAN pakai storage persisten** (`SharedPreferences`, Hive, DB
  lokal) untuk draft ini — harus in-memory, mati kalau app benar-benar
  di-kill (bukan cuma di-minimize/background, tapi ini juga masih perlu
  dikonfirmasi user kalau ambigu saat eksekusi — default aman: in-memory
  state provider biasa, JANGAN overthink persistensi lintas
  app-restart).
- **JANGAN campur dengan mekanisme "Order Lagi" dari halaman Riwayat**
  (§7.3, sudah ada, berbeda sumber data) — dua mekanisme berbeda,
  jangan disatukan implementasinya kalaupun terlihat mirip.
- Perubahan minimal & targeted — jangan refactor arsitektur form di
  luar penambahan mekanisme draft ini.
- **Git: JANGAN sentuh sama sekali** (add/commit/push/pull) kecuali
  user konfirmasi ulang kebijakan git untuk task ini.
- Tunjukkan diff sebelum/sesudah tiap perubahan.
- Setelah selesai: tulis `case-27-jawaban-draft-form-order-gagal.md`
  di `zasha_mobile/solution_and_problem/` (format ikuti case-19:
  analisa, implementasi, verifikasi, file yang diubah, commit).
