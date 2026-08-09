# Case 35 — Jawaban (rincian item hilang untuk jastip 1-lokasi)

**Repo**: zasha_mobile. **Dikerjakan langsung** atas laporan user (bukan
lewat prompt case terpisah) — bug ditemukan lewat perbandingan 2
screenshot Filament (order jastip 1-lokasi vs multi-lokasi).

## Masalah

Mitra tidak melihat rincian item (nama barang, qty, harga) sama sekali
untuk order jastip **1 lokasi**, padahal pelanggan sudah mengisinya di
form. Dikonfirmasi via Filament: tabel "Titik Pickup Jastip
Multi-Lokasi" untuk order 1-lokasi **kosong total** (0 baris), sementara
order 2-lokasi normal menampilkan baris lengkap dengan rincian item.

## Root Cause

`lib/features/pelanggan/order/data/bidding_repository.dart:167`
(sebelum fix):

```dart
'pickups': ?((pickups != null && pickups.length > 1) ? pickups : null),
```

Guard ini ditulis SEBELUM fitur rincian-item-per-lokasi (case-03) ada —
niatnya: untuk kategori lama (Kurir/Ojek `butuh_alamat_pickup` tanpa
rincian item), 1 titik cukup lewat field `alamat_pickup*`, tidak perlu
kirim `pickups[]` sama sekali.

Tapi `order_form_content.dart` (`_buildPickupsPayload()`,
baris 981-1006) SUDAH BENAR menyisipkan `items` ke `pickups[0]` untuk
SEMUA order jastip, termasuk 1 lokasi — form-nya (`_buildLokasiItemTable`)
juga sudah tampil dan bisa diisi tanpa syarat jumlah lokasi. Jadi
pelanggan mengisi rincian dengan benar, data sudah dibentuk dengan
benar di `_buildPickupsPayload()` — TAPI repository membuang seluruh
array `pickups` (termasuk `items` di dalamnya) sebelum dikirim ke
server, karena `length > 1` gagal untuk array 1 elemen.

`pickups[].items` adalah **satu-satunya jalur** rincian barang jastip
sampai ke backend (tidak ada field global pengganti) — begitu dibuang
di sini, data hilang tanpa jejak, tidak pernah tersimpan di
`order_jastip_pickups`/`order_jastip_pickup_items` sama sekali.

## Kenapa tidak ketemu lebih awal

Case-29 (polyline mitra) dan case-30 (progress bar) sempat menyentuh
`order.pickups` di sisi mitra, tapi keduanya cuma diverifikasi dengan
order **multi-lokasi** (>1 titik) — jalur yang justru TIDAK kena bug
ini (guard `length > 1` lolos). Order 1-lokasi baru dites user hari
ini secara terpisah.

## Implementasi

`lib/features/pelanggan/order/data/bidding_repository.dart` — 1 file,
method `createOrder()`:

Guard diperluas: `pickups` tetap dikirim kalau `length > 1` (perilaku
lama, tidak berubah) **ATAU** ada entry manapun yang punya `items`
tidak kosong (sinyal bahwa payload ini benar-benar jastip dengan
rincian, bukan pickup legacy tanpa rincian):

```dart
'pickups': ?((pickups != null &&
        (pickups.length > 1 ||
            pickups.any((p) =>
                (p['items'] as List?)?.isNotEmpty ?? false)))
    ? pickups
    : null),
```

**Kenapa tidak sekadar hapus guard `length > 1` total**: kategori lama
(`butuh_alamat_pickup=true` tanpa `tipe_lokasi`, mis. Kurir versi lama)
juga memanggil `_buildPickupsPayload()` untuk 1 titik, tapi TANPA
`items` (kategori itu tidak punya rincian barang). Kalau guard dihapus
total, order kategori itu akan mulai mengirim `pickups: [{alamat, lat,
lng}]` (tanpa items) yang sebelumnya tidak pernah dikirim — backend
akan membuat baris `order_jastip_pickups` kosong untuk mereka, dan
mitra tiba-tiba melihat card "Rincian per lokasi (1 titik)" kosong
("Tidak ada rincian item untuk lokasi ini") yang sebelumnya tidak ada.
Guard baru ini sengaja SPESIFIK ke kehadiran `items`, supaya kategori
non-jastip 100% tidak berubah perilakunya.

`estimasiHarga()` (baris ~218, guard `pickups.length > 1` yang sama) —
**TIDAK disentuh**. Endpoint itu murni untuk estimasi ongkir jarak
(tidak membawa `items`), guard `length > 1` di situ memang benar
(fallback ke kalkulasi 2-titik sederhana untuk 1 lokasi sudah tepat).

## Dampak pada data lama

Order test yang sudah dibuat SEBELUM fix ini (mis. order Rp 49.200,
Rp 10.000, Rp 14.764 yang dites user) **tidak bisa dipulihkan** —
rincian itemnya tidak pernah sampai ke server sama sekali, jadi tidak
ada data untuk direstore. Order BARU yang dibuat setelah fix ini
ter-deploy akan tersimpan dengan benar.

## Verifikasi

- `flutter analyze lib/features/pelanggan/order/data/bidding_repository.dart`
  → **No issues found!**
- **BELUM ditest end-to-end** (butuh buat order jastip 1-lokasi baru
  dari APK yang sudah di-build ulang, lalu cek di Filament apakah
  baris `order_jastip_pickups` + items muncul, dan mitra melihat
  rincian item). Rekomendasi: build+deploy `pelanggan.apk`, test order
  jastip 1-lokasi baru, verifikasi via Filament sebelum dianggap
  benar-benar tuntas.

## Tambahan — validasi minimal 1 rincian item (permintaan susulan)

Setelah fix di atas, user minta pencegahan di sisi lain: pelanggan
seharusnya TIDAK BISA menekan "Cari Mitra" untuk order jastip kalau
belum isi rincian item sama sekali — supaya mitra tidak menerima order
kosong ("di-PHP").

`lib/features/pelanggan/order/widgets/order_form_content.dart` —
getter `_isFormValid()`: ditambah cek khusus `cat.tipeLokasi ==
'jastip'` — minimal 1 baris di `_firstPickupItems` ATAU di salah satu
`_extraPickups[].items` harus punya nama item terisi (kriteria sama
persis dengan `_buildPickupItemsPayload()`: `namaCtrl.text.trim()
.isNotEmpty`), baru tombol "Cari Mitra" aktif.

Reaktivitas dikonfirmasi: input nama item (`JastipItemAutocompleteField`)
sudah punya `onNamaChanged: () => setState(() {})` (baris ~2683) —
tombol otomatis re-evaluasi begitu pelanggan mengetik, tidak perlu
listener baru.

### Verifikasi

- `flutter analyze lib/features/pelanggan/order/widgets/order_form_content.dart`
  → **No issues found!**
- Belum ditest di device — perlu dicek manual: buka form jastip, isi
  lokasi tapi kosongkan rincian item → tombol "Cari Mitra" harus
  disabled; ketik 1 nama item → tombol aktif.

## File yang diubah

- `lib/features/pelanggan/order/data/bidding_repository.dart`
- `lib/features/pelanggan/order/widgets/order_form_content.dart`
