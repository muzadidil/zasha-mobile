import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/jastip_models.dart';

/// Item di keranjang — produk + qty. Subtotal hitung pakai `hargaFinal`
/// (harga promo kalau ada, fallback harga normal). `biayaAdmin` di-track
/// di level produk (per unit), bukan di level toko.
@immutable
class JastipCartItem {
  final JastipProduk produk;
  final int qty;
  // Varian terpilih (snapshot dari JastipVarianGroup.varians saat add-to-cart)
  // — dipakai tampil nama varian + hitung tambahan harga. Kosong = produk
  // tanpa varian atau user tidak pilih (grup opsional).
  final List<JastipVarian> selectedVarians;

  const JastipCartItem({
    required this.produk,
    required this.qty,
    this.selectedVarians = const [],
  });

  /// Total tambah_harga semua varian terpilih (per unit produk),
  /// termasuk harga sub-opsi yang dipilih.
  double get tambahHargaVarian =>
      selectedVarians.fold<double>(0, (sum, v) => sum + v.tambahHargaTotal);

  /// Subtotal harga produk (qty * (hargaFinal + tambahHargaVarian)),
  /// TIDAK termasuk biaya admin.
  int get subtotalProduk =>
      ((produk.hargaFinal + tambahHargaVarian) * qty).round();

  /// Subtotal biaya admin (qty * biayaAdmin). 0 kalau biayaAdmin null/0.
  int get subtotalAdmin =>
      ((produk.biayaAdmin ?? 0) * qty).round();

  /// Total per item = produk (+ varian) + admin.
  int get total => subtotalProduk + subtotalAdmin;

  JastipCartItem copyWith({int? qty, List<JastipVarian>? selectedVarians}) =>
      JastipCartItem(
        produk: produk,
        qty: qty ?? this.qty,
        selectedVarians: selectedVarians ?? this.selectedVarians,
      );
}

/// Snapshot state cart. Immutable — semua mutasi return state baru.
@immutable
class JastipCartState {
  final List<JastipCartItem> items;

  const JastipCartState({this.items = const []});

  /// Toko aktif. Null = cart kosong. Diambil dari item pertama (constraint
  /// 1-toko-per-cart dijaga di notifier).
  JastipToko? get tokoAktif => items.isEmpty ? null : items.first.produk.toko;

  /// Total semua item: Σ(produk.hargaFinal*qty + produk.biayaAdmin*qty).
  int get totalHarga =>
      items.fold<int>(0, (sum, it) => sum + it.total);

  /// Total subtotal produk saja (tanpa admin).
  int get totalProduk =>
      items.fold<int>(0, (sum, it) => sum + it.subtotalProduk);

  /// Total biaya admin saja.
  int get totalAdmin =>
      items.fold<int>(0, (sum, it) => sum + it.subtotalAdmin);

  /// Jumlah item unik di cart. Bukan total qty — itu pakai `totalQty`.
  int get jumlahItem => items.length;

  /// Total qty (semua item digabung). Dipakai badge cart di AppBar.
  int get totalQty =>
      items.fold<int>(0, (sum, it) => sum + it.qty);

  bool get isEmpty => items.isEmpty;
}

/// Error untuk cross-toko constraint — caller (UI) cek via `is`, tampilkan
/// dialog "Ganti toko?" sebelum panggil `replaceWith()`.
class CrossTokoError implements Exception {
  final JastipToko tokoAktif;
  final JastipToko tokoBaru;
  CrossTokoError({required this.tokoAktif, required this.tokoBaru});

  @override
  String toString() =>
      'Keranjang berisi produk dari ${tokoAktif.namaToko}. '
      'Tambah produk dari ${tokoBaru.namaToko} akan mengganti isi keranjang.';
}

/// Cart notifier — client-side only, no backend persistence (cart hilang
/// pas app restart, sesuai spec Bagian 2 — checkout belum jalan).
///
/// Constraint utama: **1 TOKO per cart**. Kalau add item dgn toko berbeda
/// dari `tokoAktif`, throw `CrossTokoError`. UI handle dialog confirm:
///   - User pilih ganti → panggil `replaceWith(produk)` (clear + add)
///   - User batal → no-op
class JastipCartNotifier extends StateNotifier<JastipCartState> {
  JastipCartNotifier() : super(const JastipCartState());

  /// Signature varian terpilih — dipakai sebagai bagian identitas baris
  /// cart (bareng produk.id). Id varian diurutkan supaya urutan pemilihan
  /// user tidak mempengaruhi kecocokan (mis. pilih "Ya" lalu "Pedas" harus
  /// sama dengan pilih "Pedas" lalu "Ya").
  static String _varianSignature(List<JastipVarian> varians) {
    // Ikutkan sub-opsi terpilih — varian sama dgn sub-opsi beda (mis. Saos
    // 1 sendok vs 2 sendok) harus jadi baris cart terpisah.
    final keys = varians
        .map((v) => '${v.id}:${v.subopsiTerpilih ?? ''}')
        .toList()
      ..sort();
    return keys.join(',');
  }

  /// Cari index baris cart untuk kombinasi produk+varian tsb. -1 kalau
  /// belum ada baris yang cocok persis.
  int _indexOf(int produkId, List<JastipVarian> selectedVarians) {
    final signature = _varianSignature(selectedVarians);
    return state.items.indexWhere((it) =>
        it.produk.id == produkId &&
        _varianSignature(it.selectedVarians) == signature);
  }

  /// Tambah produk ke cart. Kalau kombinasi produk+varian PERSIS SAMA sudah
  /// ada di cart → increment qty baris itu. Kombinasi varian BEDA (termasuk
  /// produk tanpa varian sama sekali vs dengan varian) → baris cart BARU,
  /// bukan menimpa baris lama. Item dari toko berbeda → throw `CrossTokoError`.
  ///
  /// Guard tambahan:
  ///   - Produk tanpa toko (toko=null) → throw StateError (anomali backend).
  ///   - Qty <= 0 di parameter → diabaikan, dianggap +1.
  ///   - Produk stok 0 → throw StateError (UI seharusnya disable tombol,
  ///     tapi defensive di sini supaya gak ada cart oversell.)
  ///   - Toko/warung asal produk sedang tutup → throw StateError (UI
  ///     seharusnya disable tombol juga — docs/fitur/warung-per-produk.md).
  void addItem(
    JastipProduk produk, {
    int qty = 1,
    List<JastipVarian> selectedVarians = const [],
  }) {
    if (produk.toko == null) {
      throw StateError('Produk tidak punya toko, tidak bisa di-add ke cart.');
    }
    if (produk.stok <= 0) {
      throw StateError('Produk habis, tidak bisa ditambahkan.');
    }
    if (produk.toko?.sedangBuka == false) {
      throw StateError('Toko sedang tutup, tidak bisa ditambahkan.');
    }
    final addQty = qty <= 0 ? 1 : qty;

    final tokoBaru = produk.toko!;
    final tokoLama = state.tokoAktif;
    if (tokoLama != null && tokoLama.id != tokoBaru.id) {
      throw CrossTokoError(tokoAktif: tokoLama, tokoBaru: tokoBaru);
    }

    // Cocokkan berdasar produk.id + signature varian — kombinasi identik
    // digabung (qty nambah), kombinasi beda jadi baris baru (lihat _indexOf).
    final idx = _indexOf(produk.id, selectedVarians);
    if (idx >= 0) {
      final existing = state.items[idx];
      final newQty = (existing.qty + addQty).clamp(1, produk.stok);
      final updated = [...state.items];
      updated[idx] = existing.copyWith(qty: newQty);
      state = JastipCartState(items: updated);
      return;
    }
    final initialQty = addQty.clamp(1, produk.stok);
    state = JastipCartState(
      items: [
        ...state.items,
        JastipCartItem(
          produk: produk,
          qty: initialQty,
          selectedVarians: selectedVarians,
        ),
      ],
    );
  }

  /// Ganti seluruh isi cart dgn produk baru. Dipakai UI setelah user
  /// confirm dialog "Ganti toko?".
  void replaceWith(
    JastipProduk produk, {
    int qty = 1,
    List<JastipVarian> selectedVarians = const [],
  }) {
    state = const JastipCartState();
    addItem(produk, qty: qty, selectedVarians: selectedVarians);
  }

  /// Hapus 1 baris cart spesifik — dicocokkan produk.id + kombinasi varian
  /// baris itu (BUKAN semua baris produk itu, kalau ada >1 baris dgn
  /// varian berbeda untuk produk yang sama).
  void removeItem(int produkId, List<JastipVarian> selectedVarians) {
    final signature = _varianSignature(selectedVarians);
    final filtered = state.items
        .where((it) => !(it.produk.id == produkId &&
            _varianSignature(it.selectedVarians) == signature))
        .toList();
    state = JastipCartState(items: filtered);
  }

  /// Update qty 1 baris cart spesifik (produk.id + kombinasi varian).
  /// Qty <= 0 → hapus baris itu. Qty > stok → clamp ke stok.
  void updateQty(
    int produkId,
    List<JastipVarian> selectedVarians,
    int qty,
  ) {
    final idx = _indexOf(produkId, selectedVarians);
    if (idx < 0) return;
    if (qty <= 0) {
      removeItem(produkId, selectedVarians);
      return;
    }
    final existing = state.items[idx];
    final clamped = qty.clamp(1, existing.produk.stok);
    final updated = [...state.items];
    updated[idx] = existing.copyWith(qty: clamped);
    state = JastipCartState(items: updated);
  }

  /// Kosongkan cart.
  void clear() {
    state = const JastipCartState();
  }
}

/// Provider cart — global state (BUKAN autoDispose). Cart harus survive
/// navigate antar halaman jastip (beranda → detail produk → keranjang).
/// Hilang saat app restart (client-side only).
final jastipCartProvider =
    StateNotifierProvider<JastipCartNotifier, JastipCartState>(
  (ref) => JastipCartNotifier(),
);
