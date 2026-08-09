# Case 33 — Prompt (bagian zasha_mobile, pasangan dari zasha_mitra)

> Terkait Case 32 (widget tolak koreksi harga). **Baca
> `case-32-jawaban-tolak-koreksi-harga-item.md` di
> `zasha_mobile/solution_and_problem/` DULU** — bagian "Rekomendasi
> tindak lanjut (di luar scope, TIDAK dikerjakan)" di file itu adalah
> gap yang diperbaiki di case ini.

## Latar belakang

Backend (`zasha-app`, `MitraOrderApiController::sendFcmKoreksiHarga`,
sejak Case 07) mengirim FCM ke pelanggan tiap kali mitra mengoreksi
harga item (`type: 'rincian_item_dikoreksi'`). Notifikasi ini **sudah
terkirim dengan benar**, TAPI kalau pelanggan **tap** notifikasi
tersebut, **tidak terjadi navigasi apa pun** — dikonfirmasi dari kode:

`lib/core/notif/fcm_service.dart::_routeByType()` (dan
`_navigate`/handler serupa) — HANYA punya cabang untuk `type == 'chat'`
dan `type == 'announcement'` (verifikasi ulang nama method/baris persis
saat eksekusi, ini dari eksplorasi awal case-32). **Tidak ada cabang**
untuk `rincian_item_dikoreksi` maupun `item_ditolak`. Ini **gap
pre-existing sejak Case 07/16**, BUKAN regresi dari Case 32 — tapi
sekarang widget tujuan (`order_matched_content.dart`, dibangun di
Case 32) sudah ada, jadi routing ini sudah bisa diarahkan ke tempat
yang benar.

## Tugas

Tambah cabang routing di `_routeByType()` (atau method navigasi FCM
sejenis) untuk `type == 'rincian_item_dikoreksi'`: begitu pelanggan tap
notifikasi ini, arahkan ke layar order aktif yang menampilkan widget
rincian item (dibangun Case 32 di `order_matched_content.dart`).

### Kandidat pendekatan (pilih & laporkan sebelum eksekusi)

Ditemukan saat eksplorasi awal: route `/form`
(`app_router.dart:56-64`) membangun `OrderFlowScreen` **tanpa**
`initialOrder` — komentar di route `/orders/matched`
(`app_router.dart:88-96`) menyebut mekanisme **"auto-detect order
aktif terbaru"** yang dipakai jalur `/form` ini. Kalau mekanisme ini
memang otomatis resume ke order aktif milik pelanggan (bukan
selalu mulai form kosong), ini kandidat termudah: `_navigate('/form')`
cukup untuk melempar pelanggan ke order yang sedang berjalan, termasuk
yang punya item pending koreksi.

**WAJIB diverifikasi dulu** (jangan asumsikan) sebelum dipakai:
1. Baca logic auto-detect di `OrderFlowScreen` (kemungkinan di
   `initState`/provider inisialisasi) — pastikan itu benar-benar
   fetch/resume order aktif pelanggan (bukan cuma render form kosong
   kalau tidak ada param eksplisit).
2. Pastikan tidak ada race/flicker: kalau pelanggan TIDAK
   punya order aktif (notif basi/sudah expired), `/form` harus
   fallback wajar (form kosong, bukan crash/blank).
3. Order UUID dari payload notif (`data['order_uuid']`) — TIDAK
   dipakai kalau pakai pendekatan auto-detect. Kalau ternyata
   auto-detect TIDAK ada/tidak cukup reliable, pertimbangkan alternatif:
   fetch order by uuid dulu (panggil `getStatus(uuid)` dari
   `bidding_repository.dart`) lalu push manual dengan data itu sebagai
   `initialOrder`/extra — mirror pola route `/orders/matched`
   (`state.extra` sebagai `BiddingOrder`). Laporkan pendekatan mana
   yang dipilih dan alasannya.

## ANALISA DULU (wajib sebelum ubah kode apa pun)

1. Baca `fcm_service.dart` lengkap — konfirmasi ulang struktur
   `_routeByType`/method navigasi FCM yang ada sekarang (nama method,
   baris persis, tipe-tipe yang sudah ditangani).
2. Verifikasi mekanisme auto-detect `/form` (poin di atas) — WAJIB
   sebelum memutuskan pendekatan routing.
3. Cek juga sisi `zasha_mitra` — case pasangan
   (`case-33-prompt-fcm-routing-item-ditolak.md` di
   `zasha_mitra/solution_and_problem/`) mengerjakan gap yang sama
   untuk arah sebaliknya (notif `item_ditolak` ke mitra). Tidak perlu
   dikoordinasikan API-nya (dua arah independen, sudah masing-masing
   final dari case-32), tapi baik untuk tahu konteksnya.
4. Laporkan rencana (pendekatan routing yang dipilih + alasan) SEBELUM
   eksekusi kode.

## Batasan

- Scope: **zasha_mobile SAJA**, cuma titik routing FCM ini.
- **JANGAN ubah** widget rincian item di `order_matched_content.dart`
  (Case 32, sudah benar) — case ini murni soal navigasi setelah tap
  notif, bukan isi layarnya.
- **JANGAN ubah** backend `sendFcmKoreksiHarga`/payload FCM — sudah
  benar, cukup dipakai `data['order_uuid']`/`data['type']` yang sudah
  terkirim.
- Perubahan minimal & targeted.
- **Git: JANGAN sentuh sama sekali** (add/commit/push/pull) kecuali
  user konfirmasi ulang kebijakan git untuk task ini.
- Tunjukkan diff sebelum/sesudah.
- Setelah selesai: tulis `case-33-jawaban-fcm-routing-rincian-item.md`
  di `zasha_mobile/solution_and_problem/` (format ikuti case-32:
  analisa, implementasi, verifikasi, file yang diubah, commit).
