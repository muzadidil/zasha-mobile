# Case 28 — Jawaban (bagian zasha_mobile / Flutter pelanggan)

Tanggal: 9 Agustus 2026

## Analisa (sebelum eksekusi)

- Dikonfirmasi ulang dari Case 27 (`case-27-jawaban-draft-form-order-gagal.md`,
  bagian "Batasan/gap yang diketahui"): step `form` di `order_flow_screen.dart`
  tidak punya tombol back app-bar (`if (step != OrderFlowStep.form)
  _buildBackButton(...)`) dan tidak ada `PopScope`/`WillPopScope` untuk
  gesture back sistem. Akibatnya `OrderFormContent.dispose()` tetap
  `saveDraft()` walau pelanggan keluar via back gesture — seharusnya
  `clearDraft()` (rule #2 case-27).
- `PopScope` tersedia di project ini: SDK constraint `^3.11.4`
  (`pubspec.yaml:8`), dan sudah dipakai di
  `lib/shared/widgets/back_exit_guard.dart` serta
  `jastip_order_screen.dart` — bukan API baru untuk codebase ini.
- Route `/form` (yang me-render `OrderFlowScreen`) SELALU dibuka via
  `context.push('/form')` (`home_screen.dart`, `riwayat_screen.dart`) —
  selalu ada halaman sebelumnya di stack untuk di-pop-kan. `canPop: true`
  aman, tidak perlu memblok pop.
- Flag `_draftHandledOnExit` (dipakai untuk skip `saveDraft()` di
  `dispose()` saat submit sukses) hidup di `_OrderFormContentState`
  (child), bukan di `_OrderFlowScreenState` (parent yang memasang
  `PopScope`) — parent tidak bisa set flag itu langsung tanpa
  callback baru. Diputuskan (dikonfirmasi user) TIDAK menambah
  callback baru: `PopScope` di parent cukup memanggil
  `_cancelAndResetFlow()` (reuse dari Case 27) SETELAH pop terjadi
  (`onPopInvokedWithResult` dengan `didPop == true`). Urutannya:
  1. Pop terjadi → `OrderFormContent` unmount → `dispose()`-nya jalan,
     `_draftHandledOnExit` masih `false` (tidak tahu soal PopScope ini,
     tidak diubah) → `saveDraft()` tetap dipanggil seperti biasa.
  2. `onPopInvokedWithResult` di parent jalan setelah itu → panggil
     `_cancelAndResetFlow()` → `clearDraft()` MENIMPA balik draft yang
     baru saja disimpan step (1) jadi `null`.
  Hasil akhirnya: state provider berakhir `draft: null`, sama seperti
  jalur tombol "Kembali ke Beranda" existing. `order_form_content.dart`
  tidak disentuh sama sekali.
- Step lain (`searching`/`offers`/`matched`/dst) tetap pakai
  `_buildBackButton`/`_onBackTap` (tap eksplisit, bukan `PopScope`) —
  TIDAK diubah, `PopScope` HANYA dipasang membungkus `OrderFormContent`
  di cabang `case OrderFlowStep.form` pada `_buildSheetContent`.

## Implementasi

**`order_flow_screen.dart`** — di `_buildSheetContent`, cabang
`case OrderFlowStep.form` (sesudah guard `_checkingActive`): `child`
sekarang dibungkus `PopScope` yang membalut `OrderFormContent` yang sudah
ada (tidak ada parameter/callback baru ke `OrderFormContent`, semua
constructor argument-nya sama persis seperti sebelumnya):

```dart
child = PopScope(
  canPop: true,
  onPopInvokedWithResult: (didPop, _) {
    if (!didPop) return;
    _cancelAndResetFlow();
  },
  child: OrderFormContent(
    initialKategoriId: widget.initialKategoriId,
    scrollController: scrollController,
    onOrderCreated: (createdOrder, kategori, estimasiMinimum) { ... },
    onLocationUpdated: (coord) => ...,
    onRoutePolylineUpdated: (polylines) => ...,
  ),
);
```

`_cancelAndResetFlow()` (sudah ada dari Case 27, reused apa adanya) =
`_resetFlow()` (reset step/polyline/order provider) + `clearDraft()` —
identik dengan jalur `_exitToHome()`/cancel manual, tidak ada mekanisme
kedua yang dibuat terpisah.

## Verifikasi

- `flutter analyze lib/features/pelanggan/order/` → **No issues found!**
  (5.5s).
- Ditelusuri manual (bukan test end-to-end HP fisik, belum dilakukan):
  - Back gesture di step form, form kosong/belum pernah submit → pop →
    dispose() child saveDraft() → parent clearDraft() menimpa → draft
    akhir `null`. Sesuai rule #2 case-27.
  - Submit sukses tetap tidak terpengaruh — jalur itu tidak lewat pop
    sama sekali (`onOrderCreated` pindah step ke `searching`, provider
    `clearDraft()` dipanggil di situ seperti Case 27, `PopScope` tidak
    ikut terpicu karena widget tidak di-pop, cuma diganti kontennya).
  - Step lain (`searching`/`offers`/`matched`/dst) — `_buildBackButton`
    dan `_onBackTap` sama sekali tidak diubah, `PopScope` tidak
    membungkus konten step-step itu.
  - Pengecualian "Coba Lagi" pasca expired (draft harus tetap
    dipertahankan) TIDAK melewati jalur ini — itu balik ke form via
    `_resetFlow()` (bukan pop/back gesture), `PopScope` cuma bereaksi ke
    pop request, tidak ke perubahan step biasa.

## Batasan Case 27 — status

Gap "step form tidak punya penanganan gesture back sistem, draft
seharusnya dibuang tapi tidak" (lihat `case-27-jawaban-draft-form-order-gagal.md`,
bagian "Batasan/gap yang diketahui") — **DITUTUP** oleh case ini.

## File yang diubah

- `zasha_mobile/lib/features/pelanggan/order/order_flow_screen.dart`

## Commit

Belum di-commit — git sengaja tidak disentuh sesuai batasan case ini
("JANGAN sentuh sama sekali kecuali user konfirmasi ulang").
