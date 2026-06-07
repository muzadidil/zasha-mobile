# 🏗️ ZASHA v5 — Master Specification

> **Konsep:** "inDrive for Everything"
> **Version:** 3.0 FINAL LOCK
> **Status:** ✅ Approved for Development
> **Stack:** Laravel 12 + Filament + Web Mobile (Blade/Tailwind)

---

## 📑 Daftar Isi

1. [Overview](#1-overview)
2. [Aktor](#2-aktor)
3. [Flow Bisnis](#3-flow-bisnis)
4. [Sistem Keuangan & Komisi](#4-sistem-keuangan--komisi)
5. [Sistem Verifikasi & Anti-Fraud](#5-sistem-verifikasi--anti-fraud)
6. [Tier Verifikasi Pelanggan](#6-tier-verifikasi-pelanggan)
7. [Sistem Order](#7-sistem-order)
8. [Board & Filter](#8-board--filter)
9. [Sistem Rating](#9-sistem-rating)
10. [Moderasi Konten](#10-moderasi-konten)
11. [Database Schema](#11-database-schema)
12. [Tech Stack & Library](#12-tech-stack--library)
13. [Roadmap](#13-roadmap)
14. [Quick Reference Matrix](#14-quick-reference-matrix)

---

## 1. Overview

Zasha v5 adalah **aggregator marketplace** ala inDrive untuk segala jenis jasa di Gresik dan sekitarnya. Pelanggan posting kebutuhan + budget, Zasha (penyedia jasa) memilih order yang sanggup dikerjakan.

### 1.1 Filosofi Inti

- **Zasha hanya aggregator** — bukan penyedia layanan
- **Tidak ikut campur transaksi** — pelanggan bayar Zasha langsung
- **Pelanggan menentukan harga** — bukan sistem
- **Zasha memilih order** — bukan auto-assign
- **Komisi di depan** — skin in the game, anti-ngawur

### 1.2 Differentiator

| vs Kompetitor | Zasha v5 |
|---|---|
| **Gojek/Grab** | Bukan auto-assign, harga fleksibel, multi-kategori |
| **inDrive** | Bukan cuma ride, ANY JOB & ANY PRICE |
| **Sribulancer/Fastwork** | Lokal Gresik, simpel, no escrow |
| **WhatsApp manual** | Terorganisir, rating, riwayat tersimpan |

---

## 2. Aktor

### 2.1 Pelanggan

- Posting order bebas (kategori + deskripsi + budget)
- Pilih metode pembayaran (info untuk Zasha)
- Rating Zasha setelah order selesai
- **Tidak punya saldo internal**
- Bayar Zasha langsung di luar app

### 2.2 Zasha

- Umbrella untuk **semua penyedia jasa** (driver/kuli/koder/dll)
- Punya **saldo komisi** (untuk dipotong saat ambil order)
- Wajib verifikasi KTP + Selfie + Liveness detection
- Welcome bonus Rp 25.000 setelah verifikasi disetujui
- 1 user = 1 role (Pelanggan ATAU Zasha, tidak boleh keduanya)

### 2.3 Admin

- Verifikasi KTP Zasha
- Moderasi konten order
- Investigasi report
- Akses via Filament (Zasha Tower)

---

## 3. Flow Bisnis

```
1. PELANGGAN POSTING ORDER
   - Kategori (pilih dropdown)
   - Deskripsi bebas (cth: "Beli surya 12 + nasi padang")
   - Budget (cth: Rp 50.000)
   - Lokasi
   - Metode bayar (info untuk Zasha)
   - Timeout slider (singkat/panjang)
   ↓
2. ORDER MUNCUL DI BOARD ZASHA
   - Filter by lokasi terdekat (Haversine)
   - Tampilan tergantung saldo Zasha
   ↓
3. ZASHA "AMBIL ORDER" (FCFS)
   - Sistem cek saldo komisi cukup
   - Komisi 5% POTONG saldo Zasha (di depan)
   - Detail kontak pelanggan (WA, alamat) muncul
   - Notif ke pelanggan
   ↓
4. EKSEKUSI
   - Mereka exchange WA langsung
   - Zasha kerjakan order
   - Pelanggan bayar Zasha langsung (cash/transfer/e-money)
   ↓
5. RATING (notif kedip merah, no deadline)
   - Pelanggan kasih rating ke Zasha
   - Zasha kasih rating ke Pelanggan
   - WAJIB rating sebelum bisa ambil order baru
```

---

## 4. Sistem Keuangan & Komisi

### 4.1 Sumber Income Zasha Tower

**HANYA dari komisi 5% Zasha.** Tidak ada sumber lain.

### 4.2 Aturan Komisi

| Aturan | Detail |
|---|---|
| **Besaran** | 5% dari budget order |
| **Kapan dipotong** | Saat Zasha klik "Ambil" (di depan) |
| **Kalau order cancel/dispute** | **Komisi tetap hangus**, no refund |
| **Sumber pembayaran** | Saldo Zasha |
| **Saldo Zasha** | Hanya untuk komisi, tidak bisa di-cash out |

### 4.3 Topup Saldo Zasha

- Zasha topup via **Tokopay QRIS**
- Minimum topup: Rp 10.000
- Maximum saldo: Rp 1.000.000

### 4.4 Welcome Bonus

```
🎁 BONUS Rp 25.000 untuk Zasha baru:
   ✅ Aktif setelah verifikasi KTP DISETUJUI admin
   ✅ Hanya untuk bayar komisi order
   ✅ Tidak bisa di-cash out (no fitur withdraw)
   ✅ Expired 30 hari kalau tidak dipakai
```

### 4.5 No Withdraw, No Wallet Pelanggan

- ❌ **Tidak ada fitur withdraw** (Zasha tidak terima uang dari pelanggan)
- ❌ **Pelanggan tidak punya saldo internal**
- ✅ Saldo Zasha = **amunisi komisi saja**

---

## 5. Sistem Verifikasi & Anti-Fraud

### 5.1 Verifikasi Zasha (3 Layer)

**Anti-pendaftaran berulang (untuk hindari abuse welcome bonus):**

| Layer | Mekanisme | Tujuan |
|---|---|---|
| **1. NIK KTP** | Unique nasional | Primary identifier |
| **2. Device Fingerprint** | FingerprintJS | 1 device = 1 akun |
| **3. Selfie + Face Match** | FaceAPI.js / MediaPipe | Cek wajah yang sama tidak daftar 2x |

### 5.2 Liveness Detection

Saat verifikasi Zasha, wajib:
1. Upload foto KTP
2. Selfie pegang KTP di depan wajah
3. Liveness check: kedip mata, tengok kanan/kiri, senyum

### 5.3 Admin Review

Setelah semua data masuk, admin manual cek di Filament:
- ✅ Approve → Welcome bonus aktif
- ❌ Reject → Beri alasan + bisa upload ulang

---

## 6. Tier Verifikasi Pelanggan

Pelanggan **TIDAK wajib KTP** kecuali kondisi tertentu:

### 6.1 TIER 1 — No KTP (Order Standard)

✅ Boleh post order tanpa KTP kalau:
- Order **fisik ≤ Rp 250.000**
- Order **WFH/Digital ≤ Rp 5.000.000**
- Lokasi: tempat ramai
- Waktu: 06:00 – 22:00
- Radius: dalam kota (< 10 km)
- Bukan hotel/villa
- Bukan kategori sensitif

### 6.2 TIER 2 — Wajib Upload KTP+SIM+SKCK+Foto Rumah

⚠️ Wajib kalau salah satu kondisi ini:
- Order **fisik > Rp 250.000**
- Order **WFH > Rp 5.000.000**
- Lokasi: tempat sepi
- Waktu: malam (>22:00)
- Radius: luar kota (>10 km)
- Lokasi: hotel/villa pribadi
- Kategori sensitif

---

## 7. Sistem Order

### 7.1 Form Posting Order

```
📝 FORM POSTING:
   - Kategori (dropdown)
   - Deskripsi (text bebas)
   - Budget (number)
   - Lokasi (Google Maps API + manual)
   - Metode bayar (cash/transfer bank/e-money) — info untuk Zasha
   - Timeout (slider 2 tipe)
```

### 7.2 Timeout Slider

| Tipe | Range | Default |
|---|---|---|
| **🟢 Singkat (urgent)** | 30 detik – 1 jam | 30 detik |
| **🔵 Panjang (non-urgent)** | 1 jam – 1 bulan | 0 (wajib set sendiri) |

**Aturan:** Tidak bisa extend timeout. Kalau habis = expired = post ulang.

### 7.3 Recent Order & Booking Ulang

```
📜 Pelanggan punya halaman "Riwayat Order"
   ├── Order #001 - Ustadz Ali ⭐5
   │   [Order Lagi] [Beda Zasha]
   ↓
Klik "Order Lagi":
   ✅ Tag Ustadz Ali (eksklusif 5 menit)
   ✅ Kalau no response → masuk board terbuka
```

### 7.4 Sensor Kontak

Sebelum matching:
- ❌ Nomor WA: SEMBUNYI di board
- ❌ Alamat detail: SEMBUNYI
- ✅ Cuma area/kelurahan + deskripsi

Setelah matching:
- ✅ Nomor WA muncul (both side)
- ✅ Alamat lengkap muncul
- ✅ Auto-filter regex untuk sensor nomor/alamat yang nyelip di deskripsi

### 7.5 Aturan Cancel

❌ **TIDAK BISA CANCEL setelah matching.**

Filosofi: Saat Zasha ambil order = transaksi Zasha.online SELESAI. Sisanya urusan mereka.

---

## 8. Board & Filter

### 8.1 Tampilan Board Berdasarkan Saldo Zasha

**Saldo < Rp 25.000:**
- 🔍 Tampilkan: **Top 10 order termahal hari itu**
- 🔒 Order kecil: BLUR + tombol "Topup untuk Lihat"
- Tujuan: trigger topup

**Saldo ≥ Rp 25.000:**
- ✅ Akses penuh ke semua order

### 8.2 Filter & Sorting

- ✅ Filter by lokasi terdekat (Haversine formula)
- ✅ Filter by kategori
- ✅ Filter by budget range
- ❌ **NO komentar publik** (anti social pressure)
- ✅ Cuma 2 aksi: **Ambil** atau **Skip**

---

## 9. Sistem Rating

### 9.1 Mekanisme

- ✅ Skala 1-5 bintang
- ✅ Komentar opsional
- ✅ Dua arah: Pelanggan ↔ Zasha
- ✅ **WAJIB rating sebelum ambil/post order baru**
- ✅ Notif kedip merah untuk rating menggantung
- ❌ No deadline rating

### 9.2 Tidak Ada Auto-Suspend

Filosofi: **Biarkan natural selection bekerja.**

- Rating buruk → no orang percaya → Zasha mati alami
- Admin tidak perlu jadi "polisi"
- Hemat development time

---

## 10. Moderasi Konten

### 10.1 Lapis 1 — Auto-Filter Keywords

Sistem block posting jika deskripsi mengandung:

**Kategori terlarang:**
- "teman tidur", "open BO", "esek-esek"
- "teman ngobrol", "teman curhat", "temani saya"
- "teman jalan", "teman makan"
- "baby sitter", "jaga anak", "jaga bayi"
- "jaga lansia", "perawat lansia"
- "narkoba", "sabu", "ganja"
- "senjata", "airsoft", "pistol"
- Dst (extensible via admin)

### 10.2 Lapis 2 — Admin Review

Order dengan kriteria suspicious masuk queue admin review:
- Budget abnormal besar
- Deskripsi ambigu/aneh
- Pelanggan baru posting order Tier 2

### 10.3 Lapis 3 — Report Button

Setiap order punya tombol "Laporkan" → admin investigation.

### 10.4 Konsekuensi Pelanggar

- Order DIBLOCK + pelanggan WARNING
- Kalau berulang → akun di-SUSPEND
- KTP di-BLACKLIST (tidak bisa daftar ulang)

---

## 11. Database Schema

### 11.1 Tabel Utama (4)

```sql
pelanggans
├── id, uuid
├── nama, email (unique), hp (unique)
├── ktp_nik (nullable, unique for Tier 2)
├── ktp_foto, sim_foto, skck_foto, foto_rumah (nullable)
├── tier (1 atau 2)
├── status (active/suspended)
└── timestamps

zashas
├── id, uuid
├── nama, email (unique), hp (unique)
├── ktp_nik (unique, WAJIB)
├── ktp_foto, selfie_foto
├── device_fingerprint
├── face_embedding (untuk match)
├── saldo_komisi
├── bonus_aktif, bonus_expired_at
├── rating_avg, total_order
├── status (pending/active/suspended)
└── timestamps

orders
├── id, uuid
├── pelanggan_id
├── kategori
├── deskripsi (text)
├── budget
├── lokasi_lat, lokasi_lng, alamat
├── metode_bayar (cash/transfer/emoney + detail)
├── timeout_type (singkat/panjang)
├── timeout_at
├── tag_zasha_id (untuk booking ulang)
├── status (pending/diambil/selesai/expired)
├── zasha_id (yang ambil, nullable)
├── komisi (5% dari budget)
├── matched_at
└── timestamps

ratings
├── id
├── order_id
├── from_type (pelanggan/zasha)
├── from_id
├── to_type (pelanggan/zasha)
├── to_id
├── bintang (1-5)
├── komentar (nullable)
└── timestamps
```

### 11.2 Tabel Pendukung

```sql
admins (untuk Filament)
kategoris (master kategori order)
moderation_keywords (blacklist)
reports (laporan pelanggaran)
topup_requests (Tokopay)
```

---

## 12. Tech Stack & Library

### 12.1 Backend

- **PHP:** 8.2.12
- **Framework:** Laravel 12
- **Database:** MariaDB (Hostinger)
- **Admin Panel:** Filament 3

### 12.2 Frontend

- **Web Mobile:** Blade + Tailwind CSS
- **No Flutter** (pakai web responsive)
- **JS Library:** Alpine.js untuk reactivity

### 12.3 Library Composer (5 wajib + 3 opsional)

**Wajib:**
```bash
composer require filament/filament
composer require laravel/sanctum
composer require spatie/laravel-permission
composer require spatie/laravel-medialibrary
composer require maatwebsite/excel
```

**Opsional (sesuai kebutuhan):**
```bash
composer require bavix/laravel-wallet        # Saldo komisi Zasha
composer require spatie/laravel-activitylog  # Audit trail admin
composer require barryvdh/laravel-dompdf     # Invoice PDF
```

### 12.4 External API

- **Google Maps API** (autocomplete alamat + tampilan map)
- **Haversine formula** (jarak kalkulasi — native, gratis)
- **Tokopay** (topup QRIS untuk komisi Zasha)
- **FingerprintJS** (device fingerprint anti-fraud)
- **FaceAPI.js / MediaPipe** (liveness detection)

### 12.5 Hosting

- **Hostinger Business** (Niagahoster-branded)
- 50 GB NVMe storage
- PHP 8.2 + MariaDB
- Tidak butuh Node.js slot (no real-time)

---

## 13. Roadmap

### Fase 0 — Setup (3 hari)
- Setup Laravel 12 + Filament
- Database schema migration
- Auth (Pelanggan, Zasha, Admin)

### Fase 1 — Admin Panel (4-5 hari)
- CRUD Pelanggan, Zasha, Order
- Verifikasi KTP queue
- Moderasi keywords
- Reports management

### Fase 2 — Pelanggan Web Mobile (4-5 hari)
- Register + login
- Posting order
- Riwayat + booking ulang
- Rating

### Fase 3 — Zasha Web Mobile (4-5 hari)
- Register + verifikasi KTP + face liveness
- Board order (FCFS)
- Ambil order
- Topup Tokopay
- Rating

### Fase 4 — Testing & Launch (3-4 hari)
- End-to-end testing
- Deploy ke Hostinger
- Soft launch ke 10-20 user

**Total estimasi: 2-3 minggu (part-time dengan Claude Code)**

---

## 14. Quick Reference Matrix

| Aspek | Keputusan |
|---|---|
| **Konsep** | Aggregator murni |
| **Aktor** | Pelanggan + Zasha |
| **Komisi** | 5% di depan, hangus jika cancel |
| **Welcome bonus Zasha** | Rp 25.000, no withdraw, expire 30 hari |
| **Wallet Pelanggan** | TIDAK ADA |
| **Withdraw** | TIDAK ADA fitur |
| **Pembayaran** | Pelanggan → Zasha langsung |
| **KTP Pelanggan** | Tier 1 (no KTP) / Tier 2 (wajib KTP+SIM+SKCK+foto rumah) |
| **KTP Zasha** | WAJIB + Selfie + Liveness |
| **Anti-Fraud Zasha** | 3 layer (NIK + Device + Face) |
| **Order Matching** | FCFS |
| **Cancel after matching** | TIDAK BISA |
| **Booking ulang** | Eksklusif 5 menit ke Zasha lama |
| **Timeout** | Slider singkat (30s-1h) / panjang (1h-1bln) |
| **Rating** | Wajib sebelum ambil order baru |
| **Notif rating** | Lonceng kedip merah, no deadline |
| **Komentar publik di board** | TIDAK ADA |
| **Tip feature** | TIDAK ADA |
| **Chat in-app** | TIDAK ADA (pakai WA) |
| **Live tracking** | TIDAK ADA |
| **Auto-suspend** | TIDAK (natural selection) |
| **Moderasi konten** | 3 lapis (filter + admin + report) |
| **Saldo board filter** | <25rb: top 10 termahal, ≥25rb: full akses |
| **Map API** | Google Maps (autocomplete) + Haversine (jarak) |
| **Mobile** | Web mobile (no Flutter) |
| **Hosting** | Hostinger Business |

---

## 15. Kategori Blocked

```
🚫 BLACKLIST KATEGORI (auto-block):

Layanan Sensitif Sosial:
   - Teman tidur / open BO / prostitusi terselubung
   - Teman ngobrol / curhat / temani jalan
   - Layanan asmara/dating

Layanan Sensitif Anak/Lansia (skip untuk MVP):
   - Baby sitter
   - Jaga anak / bayi
   - Jaga lansia
   - Home care medis

Ilegal:
   - Narkoba (sabu, ganja, dll)
   - Senjata (airsoft, pistol, dll)
   - Barang ilegal lainnya
```

---

## 16. Approval

Dokumen ini adalah **versi FINAL** Zasha v5. Telah melewati **23 skenario stress test** dan disetujui untuk eksekusi.

**Perubahan setelah dev dimulai HARUS:**
1. Didiskusikan terlebih dahulu
2. Tidak nambah scope di tengah jalan (komitmen kamu sendiri)
3. Tercatat sebagai changelog

---

<div align="center">

**— END OF DOCUMENT —**

🏗️ *Zasha v5 — Built with Laravel 12 + Filament*

</div>
