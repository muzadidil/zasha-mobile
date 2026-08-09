# Case 27 — Jawaban (bagian zasha_mobile / Flutter pelanggan)

Tanggal: 9 Agustus 2026

## Analisa (sebelum eksekusi)

- Route `/form` aktif saat ini mengarah ke `OrderFlowScreen` (bottom-sheet
  baru) — `form_order_screen.dart` (`_FormOrderScreenState`) adalah jalur
  legacy, tidak dirujuk router manapun, TIDAK disentuh.
- State field form (kategori, deskripsi, budget, lokasi A/B, metode bayar,
  timeout, rincian item per lokasi jastip) sebelumnya murni **local widget
  State** di `_OrderFormContentState` (`order_form_content.dart:144`,
  sekarang line ~151) — bukan Riverpod provider. Widget ini di-mount ulang
  setiap kali step `OrderFlowScreen` balik ke `form`, jadi `initState()`
  selalu kosong dan `dispose()` membuang semua controller — inilah
  penyebab persis keluhan user.
- Titik utama yang harus mempertahankan draft: alur "Coba Lagi dengan
  Harga Baru" pasca order **expired** (`order_bidding_content.dart` tombol
  `onCariLagi` → `order_flow_screen.dart` `_resetFlow()` →
  `orderFlowProvider.notifier.reset()` → step balik ke `form` →
  `OrderFormContent` instance baru, form lama sudah unmount/dispose).
- Titik yang harus membuang draft: order berhasil di-post (`onOrderCreated`
  callback), tombol "Batalkan pencarian"/back header di step
  searching/offers (`onCancel`, API cancel eksplisit "Dibatalkan oleh
  pelanggan" — keputusan pelanggan sendiri, BUKAN kegagalan sistem), dan
  `_exitToHome()` (tombol "Kembali ke Beranda" di error state, `onClose`
  `OrderMatchedContent`, back button non-form step).

## Implementasi

Mekanisme: **snapshot data mentah** (bukan `TextEditingController`, bukan
objek `Kategori`) dipindah ke provider Riverpod root-scoped yang sudah ada
(`orderFlowProvider`, `NotifierProvider` biasa — bukan `.autoDispose`) —
BUKAN memindah seluruh form ke Riverpod (terlalu besar/berisiko untuk form
sebesar ini, banyak `TextEditingController`+GPS+timer per field).

1. **`state/order_flow_notifier.dart`** — tambah:
   - `OrderFormDraftItem`, `OrderFormDraftPickup`: kelas data mentah untuk
     rincian item & titik pickup.
   - `OrderFormDraft`: SATU snapshot draft (kategori id, deskripsi, budget,
     jadwal, tabel manual, template varian/checked/qty, titik pickup lama
     & baru, rincian item per titik) — semua primitif, aman disimpan
     provider lintas widget lifecycle.
   - `OrderFlowState.draft` (nullable) + `copyWith` yang bisa eksplisit
     set null (pola `ValueGetter`/sentinel `_unset`, supaya `null` beda
     makna dari "tidak diubah").
   - `OrderFlowNotifier.saveDraft(draft)` / `clearDraft()`.
   - `reset()` DIUBAH: sebelumnya `state = const OrderFlowState()` (buang
     semua termasuk draft kalau ada) → sekarang
     `state = OrderFlowState(draft: state.draft)` — draft SENGAJA
     dipertahankan lintas reset, karena `reset()` dipakai juga oleh alur
     "Coba Lagi" pasca expired.

2. **`order_flow_screen.dart`**:
   - `_resetFlow()` — tidak diubah perilakunya (draft tidak disentuh),
     dipakai murni untuk `onCariLagi` (expired → draft WAJIB bertahan).
   - `_cancelAndResetFlow()` BARU — `_resetFlow()` + `clearDraft()`,
     dipakai untuk `onCancel` (batal manual, step searching/offers) dan
     `_exitToHome()` (balik ke home).
   - `onOrderCreated` callback (submit sukses) — panggil
     `notifier.clearDraft()` sebelum `notifier.submitOrder(...)`.

3. **`widgets/order_form_content.dart`**:
   - `initState()` — baca `ref.read(orderFlowProvider).draft`; kalau ada,
     panggil `_restoreFromDraft(draft)` (isi ulang
     `_descController`/`_budget`/`_jadwalMulai`/titik pickup/tabel/rincian
     item dari snapshot) alih-alih mulai kosong. `_selectedCategory`
     SENGAJA tidak langsung di-set di sini (daftar `Kategori` dimuat async
     oleh `KategoriRepository`) — id kategori draft disimpan sementara di
     `_pendingDraftKategoriId`, dikonsumsi oleh `_ensureSelectedCategory()`
     begitu list kategori tersedia (diprioritaskan di atas
     `initialKategoriId`). Varian template dari draft (`_selectedVarianIdFromDraft`)
     dipasang di titik yang sama, `_resetTemplate()` (yang akan menimpa
     checked/qty dengan default) SENGAJA di-skip untuk kategori dari draft.
   - `dispose()` — simpan snapshot (`_buildDraftSnapshot()`) ke
     `orderFlowProvider.notifier.saveDraft(...)` SEBELUM controller
     dibuang, KECUALI flag `_draftHandledOnExit` sudah true (di-set di
     `_cariMitra()` tepat sebelum `widget.onOrderCreated(...)` dipanggil —
     submit sukses sudah eksplisit `clearDraft()` di parent, dispose tidak
     boleh menimpanya balik jadi non-null).
   - Tidak ada `SharedPreferences`/Hive/storage permanen apa pun dipakai —
     murni state Riverpod in-memory, hilang total saat app di-kill.

## Verifikasi

- `flutter analyze lib/features/pelanggan/order/` → **No issues found.**
- Alur ditelusuri manual (bukan test end-to-end HP fisik, belum
  dilakukan): expired→"Coba Lagi" mempertahankan draft; submit
  sukses→`clearDraft()` sebelum unmount; cancel manual/exit ke
  home→`clearDraft()`.

## Batasan/gap yang diketahui (tidak diperbaiki, di luar scope)

- **Step `form` tidak punya tombol back di app-bar sekarang** (baris
  `if (step != OrderFlowStep.form) _buildBackButton(...)` di
  `order_flow_screen.dart`) — satu-satunya cara keluar dari form murni
  (belum pernah submit) adalah gesture back sistem Android, yang TIDAK
  ada `PopScope`/`WillPopScope` untuk di-hook. Akibatnya: kalau pelanggan
  mengisi form dari nol (belum pernah post order sama sekali) lalu swipe
  back keluar aplikasi/route, `dispose()` MASIH menyimpan draft (karena
  tidak ada sinyal "ini navigasi keluar yang disengaja" yang bisa
  ditangkap tanpa `PopScope`). Draft ini baru akan terpakai kalau
  pelanggan balik lagi ke `/form` dalam sesi app yang sama — sedikit
  menyimpang dari rule #2 case-27 ("keluar dari halaman post order =
  reset") untuk skenario spesifik ini. Rule #2 tetap terpenuhi penuh untuk
  semua jalur navigasi keluar yang SUDAH ada tombolnya (`_exitToHome`,
  cancel manual). Menambah `PopScope` di scope form adalah perubahan
  struktural di luar "perubahan minimal & targeted" yang diminta — perlu
  didiskusikan terpisah kalau mau ditutup.

## File yang diubah

- `zasha_mobile/lib/features/pelanggan/order/state/order_flow_notifier.dart`
- `zasha_mobile/lib/features/pelanggan/order/order_flow_screen.dart`
- `zasha_mobile/lib/features/pelanggan/order/widgets/order_form_content.dart`

## Commit

Belum di-commit — git sengaja tidak disentuh sesuai batasan case-27
("JANGAN sentuh sama sekali kecuali user konfirmasi ulang").
