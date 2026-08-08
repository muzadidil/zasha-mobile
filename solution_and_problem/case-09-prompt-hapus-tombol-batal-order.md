# Case 09 — Prompt (bagian zasha_mobile / Flutter pelanggan)

> Lihat juga file case-09 di `zasha_mitra`. TIDAK ada bagian backend
> (`zasha-app`) — endpoint `batal()` sengaja TIDAK disentuh.

## Latar belakang

Daripada desain logic rollback rumit untuk "order Jastip multi-lokasi
dibatalkan di tengah check-in" (pertanyaan terbuka di Case 07), user
memilih **sembunyikan tombol batal untuk SEMUA kategori order dulu**,
sementara. Alasan tambahan: hemat quota Google Maps API yang terbuang
gara-gara test order yang dibatalkan berulang.

## Scope

- **Global** — semua kategori order (Umum, Ojek, Jastip 1-titik,
  Jastip multi-lokasi).
- **HANYA UI** — backend `BiddingService::batal()` TETAP HIDUP (admin
  masih bisa batalkan manual lewat Filament/API).
- Sifatnya **sementara** — jangan hapus kode tombol total, cukup
  disembunyikan (feature flag), gampang dinyalakan lagi nanti.

## Titik yang perlu dicek (bagian zasha_mobile)

- `lib/features/pelanggan/order/data/bidding_repository.dart` (method
  batal — JANGAN hapus, cuma UI caller-nya)
- `lib/features/pelanggan/jastip/jastip_order_screen.dart`
- `lib/features/pelanggan/order/order_detail_screen.dart`
- `lib/features/pelanggan/riwayat/riwayat_screen.dart`

Audit dulu satu-satu — beberapa mungkin cuma kena grep, bukan tombol UI
sungguhan.
