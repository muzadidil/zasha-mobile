# Case 28 — Prompt (bagian zasha_mobile / Flutter pelanggan)

> Kelanjutan Case 27 (draft form order gagal). **Baca
> `case-27-jawaban-draft-form-order-gagal.md` di
> `zasha_mobile/solution_and_problem/` DULU** — file itu sumber
> kebenaran mekanisme draft yang sudah ada sekarang, JANGAN dibangun
> ulang dari nol.

## Latar belakang — gap yang dilaporkan sendiri oleh eksekutor Case 27

Case 27 mengimplementasikan draft form in-memory (Riverpod
`orderFlowProvider`) dengan 3 aturan: dipertahankan saat "Coba Lagi"
pasca order expired, dibuang saat submit sukses, dibuang saat keluar
form (tombol "Kembali ke Beranda" / cancel manual explicit).

**Gap yang diketahui dan dilaporkan jujur oleh Case 27** (bagian
"Batasan/gap yang diketahui"): step `form` di `order_flow_screen.dart`
**tidak punya tombol back di app-bar** sekarang (kondisi
`if (step != OrderFlowStep.form) _buildBackButton(...)`), dan **tidak
ada `PopScope`/`WillPopScope`** untuk menangkap gesture back sistem
Android. Akibatnya: kalau pelanggan mengisi form dari nol (belum
pernah submit order sama sekali) lalu **swipe/tap back sistem** untuk
keluar — bukan lewat tombol app yang sudah ditangani — `dispose()`
tetap menyimpan draft ke provider, padahal seharusnya dibuang (aturan
#2 Case 27: "keluar dari halaman post order = reset").

Ini BUKAN bug baru yang perlu diinvestigasi — akar masalahnya sudah
diketahui persis dari Case 27. Task ini murni menutup gap tersebut.

## Tugas

Tangkap gesture back sistem (Android hardware/gesture back, dan tombol
back OS lain yang setara) khusus saat berada di step `form`
`OrderFlowScreen`, dan pastikan itu memicu jalur **buang draft**
(`clearDraft()`), sama seperti jalur `_cancelAndResetFlow()`/
`_exitToHome()` yang sudah benar di Case 27 — BUKAN membiarkan
`dispose()` default menyimpan draft.

## ANALISA DULU (wajib, sebelum ubah kode apa pun)

1. Baca `order_flow_screen.dart` — pahami struktur step (`form`,
   `searching`, `offers`, dst) dan bagaimana `_buildBackButton` dan
   navigasi antar-step bekerja sekarang, supaya perubahan `PopScope`
   tidak mengganggu step lain (yang SUDAH benar, jangan disentuh).
2. Tentukan mekanisme paling minim risiko: kemungkinan besar bungkus
   `OrderFlowScreen` (atau khusus subtree step `form`) dengan
   `PopScope` (API Flutter modern, BUKAN `WillPopScope` yang deprecated
   — cek versi Flutter/pola yang sudah dipakai project ini) yang:
   - Saat `step == OrderFlowStep.form` DAN back gesture terpicu →
     panggil `clearDraft()` (atau reuse `_cancelAndResetFlow()` yang
     sudah ada dari Case 27) SEBELUM mengizinkan pop selesai.
   - Saat step lain → biarkan behavior existing tidak berubah sama
     sekali (guard eksplisit per step, seperti pola guard yang sudah
     dipakai Case 27 untuk `pickups.length > 1` dsb).
3. Perhatikan urutan eksekusi: `clearDraft()` HARUS terjadi SEBELUM
   `dispose()` widget form sempat jalan dan menyimpan snapshot balik
   (lihat Case 27 poin `_draftHandledOnExit` — ada flag serupa yang
   dipakai untuk mencegah dispose menimpa clearDraft di jalur submit
   sukses; pertimbangkan reuse pola flag yang sama, JANGAN bikin
   mekanisme kedua yang terpisah kalau yang sudah ada bisa dipakai
   ulang).
4. Pastikan **PENGECUALIAN**: kalau pelanggan sedang di step `form`
   KARENA baru saja kembali dari expired ("Coba Lagi") dan draft
   memang seharusnya dipertahankan sampai mereka benar-benar keluar —
   pastikan guard ini tidak salah tembak menghapus draft padahal
   pelanggan cuma tidak sengaja pencet back lalu buka lagi form yang
   sama dalam sesi yang sama. (Catatan: sesuai aturan #2 Case 27 yang
   sudah dikonfirmasi user, "keluar dari halaman form = reset" itu
   MEMANG disengaja terjadi di sini juga — back gesture dianggap
   keputusan pelanggan untuk keluar, sama seperti tombol
   "Kembali ke Beranda". Ini BUKAN pengecualian yang perlu ditambah,
   cuma pastikan dipahami dan tidak diubah jadi lebih permisif dari
   itu.)
5. Laporkan rencana persis (di mana `PopScope` dipasang, bagaimana
   `clearDraft()` dipanggil, apakah reuse flag `_draftHandledOnExit`
   atau serupa) SEBELUM eksekusi kode.

## Batasan

- Scope: **zasha_mobile saja**, murni step `form` di
  `OrderFlowScreen`. Step lain (`searching`, `offers`, `matched`, dst)
  **tidak boleh berubah perilakunya sama sekali**.
- **Perubahan minimal & sangat targeted** — ini murni menutup 1 gap
  spesifik yang sudah dipetakan, BUKAN kesempatan untuk refactor
  mekanisme draft Case 27 secara keseluruhan. Kalau ternyata
  `PopScope` butuh restrukturisasi besar di `order_flow_screen.dart`
  untuk bisa dipasang dengan aman — STOP, laporkan dulu, jangan
  eksekusi perubahan besar tanpa konfirmasi user.
- Jangan gunakan `WillPopScope` (deprecated) kalau `PopScope` tersedia
  di versi Flutter project ini — cek `pubspec.yaml`/SDK constraint dulu
  kalau ragu.
- **Git: JANGAN sentuh sama sekali** (add/commit/push/pull) kecuali
  user konfirmasi ulang kebijakan git untuk task ini.
- Tunjukkan diff sebelum/sesudah tiap perubahan.
- Setelah selesai: tulis
  `case-28-jawaban-popscope-form-draft-back-gesture.md` di
  `zasha_mobile/solution_and_problem/` (format ikuti case-27: analisa,
  implementasi, verifikasi, file yang diubah, commit) dan tandai gap
  di Case 27 sebagai **ditutup** oleh case ini.
