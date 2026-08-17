import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/api_exception.dart';
import '../../../../core/errors/user_friendly_error.dart';
import '../data/jastip_repository.dart';
import '../domain/jastip_models.dart';

@immutable
class JastipBerandaState {
  final List<JastipProduk> promo;
  final List<JastipProduk> produk;
  /// `null` = "Semua" (no filter kategori).
  final JastipKategoriItem? kategori;
  /// Parent id kategori yang SEDANG ditampilkan di baris chip (drill-down,
  /// sub-tugas 5.2). `null` = baris chip di level ROOT. Diisi id kategori
  /// begitu tap kategori berAnak (chip row berganti ke anak-anaknya) —
  /// TERPISAH dari [kategori] (filter produk aktif), karena keduanya bisa
  /// beda: tap kategori berAnak set filter KE kategori itu sendiri, TAPI
  /// baris chip berikutnya menampilkan anak-anaknya, bukan dirinya lagi.
  final int? drillParentId;
  final JastipSortHarga sort;
  final int currentPage;
  final int lastPage;
  final bool loadingInitial;
  final bool loadingMore;
  final String? error;

  /// Query pencarian client-side. Trim'd + case-insensitive di `filteredProduk`.
  /// Kosong = no filter (semua produk tampil). Diketik user via TextField di
  /// beranda. TIDAK trigger refetch — purely UI-side filter atas `produk`
  /// yang sudah ke-load (pagination tetap jalan pakai filter kategori+sort).
  final String searchQuery;

  const JastipBerandaState({
    this.promo = const [],
    this.produk = const [],
    this.kategori,
    this.drillParentId,
    this.sort = JastipSortHarga.hargaAsc,
    this.currentPage = 1,
    this.lastPage = 1,
    this.loadingInitial = false,
    this.loadingMore = false,
    this.error,
    this.searchQuery = '',
  });

  bool get hasMore => currentPage < lastPage;

  /// Produk yang ditampilkan = `produk` server-filtered (kategori+sort) DAN
  /// match `searchQuery`. Empty searchQuery → return semua produk apa adanya.
  ///
  /// Note: pagination tetap pakai `produk.length` (request page berikut),
  /// bukan filteredProduk — search cuma narrow tampilan, gak ngubah cursor.
  List<JastipProduk> get filteredProduk {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return produk;
    return produk
        .where((p) => p.nama.toLowerCase().contains(q))
        .toList(growable: false);
  }

  JastipBerandaState copyWith({
    List<JastipProduk>? promo,
    List<JastipProduk>? produk,
    JastipKategoriItem? kategori,
    /// Set true untuk pilih "Semua" (kategori jadi null) — `kategori: null`
    /// saja tidak cukup karena null berarti "tidak diubah" di pola copyWith ini.
    bool clearKategori = false,
    int? drillParentId,
    /// Set true untuk reset baris chip ke ROOT (drillParentId jadi null).
    bool clearDrillParentId = false,
    JastipSortHarga? sort,
    int? currentPage,
    int? lastPage,
    bool? loadingInitial,
    bool? loadingMore,
    String? error,
    bool clearError = false,
    String? searchQuery,
  }) {
    return JastipBerandaState(
      promo: promo ?? this.promo,
      produk: produk ?? this.produk,
      kategori: clearKategori ? null : (kategori ?? this.kategori),
      drillParentId:
          clearDrillParentId ? null : (drillParentId ?? this.drillParentId),
      sort: sort ?? this.sort,
      currentPage: currentPage ?? this.currentPage,
      lastPage: lastPage ?? this.lastPage,
      loadingInitial: loadingInitial ?? this.loadingInitial,
      loadingMore: loadingMore ?? this.loadingMore,
      error: clearError ? null : (error ?? this.error),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

/// Notifier beranda jastip. Mengelola:
/// - Promo list (sekali fetch saat init)
/// - Produk list paginated dgn filter kategori + sort harga
/// - Pagination via [loadMore]
/// - Reset list saat filter/sort ganti (refetch dari page 1)
class JastipBerandaNotifier extends StateNotifier<JastipBerandaState> {
  JastipBerandaNotifier(this._ref) : super(const JastipBerandaState()) {
    _bootstrap();
  }

  final Ref _ref;

  Future<void> _bootstrap() async {
    state = state.copyWith(loadingInitial: true, clearError: true);
    final repo = _ref.read(jastipRepositoryProvider);

    // Fetch promo + produk INDEPENDEN — Future.wait fail-fast bikin
    // salah satu fail = data lainnya hilang (mis. produk endpoint 500,
    // promo "ikut hilang" walau /promo sukses). Pakai .then().catchError()
    // per call supaya partial success tetap tampil di state.
    String? firstError;
    void recordError(Object e) {
      firstError ??= e is ApiException ? e.message : userFriendlyError(e);
    }

    final promoFuture =
        repo.produkPromo().then<List<JastipProduk>?>((v) => v).catchError((e) {
      recordError(e);
      return null;
    });
    final produkFuture = repo
        .produkList(kategori: state.kategori, sort: state.sort)
        .then<JastipProdukPage?>((v) => v)
        .catchError((e) {
      recordError(e);
      return null;
    });

    final promo = await promoFuture;
    final page = await produkFuture;

    state = state.copyWith(
      promo: promo ?? state.promo,
      produk: page?.items ?? state.produk,
      currentPage: page?.currentPage ?? state.currentPage,
      lastPage: page?.lastPage ?? state.lastPage,
      loadingInitial: false,
      error: firstError,
    );
  }

  /// Refresh promo + produk dari awal (page 1) dgn filter saat ini.
  Future<void> refresh() async {
    state = state.copyWith(
      loadingInitial: true,
      produk: const [],
      currentPage: 1,
      lastPage: 1,
      clearError: true,
    );
    await _bootstrap();
  }

  /// Ganti kategori — reset list, refetch page 1. `null` = "Semua" — reset
  /// TOTAL ke baris chip ROOT (bukan "back 1 level" dari drill saat ini).
  ///
  /// Tap kategori berAnak: filter produk langsung ke kategori itu DAN baris
  /// chip berikutnya berganti tampilkan anak-anaknya (drill + filter
  /// sekaligus, keputusan user sub-tugas 5.2). Tap kategori daun (tanpa
  /// anak): filter produk saja, baris chip tidak berubah.
  Future<void> setKategori(JastipKategoriItem? kategori) async {
    if (kategori == null) {
      if (state.kategori == null && state.drillParentId == null) return;
      state = state.copyWith(
        clearKategori: true,
        clearDrillParentId: true,
        produk: const [],
        currentPage: 1,
        lastPage: 1,
        loadingInitial: true,
        clearError: true,
      );
      await _refetchProdukOnly();
      return;
    }

    if (state.kategori?.id == kategori.id) return;
    state = state.copyWith(
      kategori: kategori,
      drillParentId: kategori.hasChildren ? kategori.id : null,
      produk: const [],
      currentPage: 1,
      lastPage: 1,
      loadingInitial: true,
      clearError: true,
    );
    await _refetchProdukOnly();
  }

  /// Toggle sort harga (asc ↔ desc) — reset list, refetch page 1.
  Future<void> toggleSort() async {
    state = state.copyWith(
      sort: state.sort.toggled,
      produk: const [],
      currentPage: 1,
      lastPage: 1,
      loadingInitial: true,
      clearError: true,
    );
    await _refetchProdukOnly();
  }

  /// Load page berikutnya (infinite scroll). No-op kalau sudah `lastPage`
  /// atau lagi loading.
  Future<void> loadMore() async {
    if (state.loadingMore || state.loadingInitial || !state.hasMore) return;
    state = state.copyWith(loadingMore: true);
    try {
      final page = await _ref.read(jastipRepositoryProvider).produkList(
            kategori: state.kategori,
            sort: state.sort,
            page: state.currentPage + 1,
          );
      state = state.copyWith(
        produk: [...state.produk, ...page.items],
        currentPage: page.currentPage,
        lastPage: page.lastPage,
        loadingMore: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(loadingMore: false, error: e.message);
    } catch (e) {
      state = state.copyWith(loadingMore: false, error: userFriendlyError(e));
    }
  }

  Future<void> _refetchProdukOnly() async {
    try {
      final page = await _ref.read(jastipRepositoryProvider).produkList(
            kategori: state.kategori,
            sort: state.sort,
          );
      state = state.copyWith(
        produk: page.items,
        currentPage: page.currentPage,
        lastPage: page.lastPage,
        loadingInitial: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(loadingInitial: false, error: e.message);
    } catch (e) {
      state = state.copyWith(
        loadingInitial: false,
        error: userFriendlyError(e),
      );
    }
  }

  void clearError() {
    if (state.error != null) {
      state = state.copyWith(clearError: true);
    }
  }

  /// Update query pencarian client-side. Murni state update — no refetch,
  /// no debounce (filter cuma jalan di-list yang udah ke-load, super murah).
  void updateSearch(String q) {
    if (state.searchQuery == q) return;
    state = state.copyWith(searchQuery: q);
  }
}

/// AutoDispose — pas user keluar layar jastip, state di-buang.
final jastipBerandaProvider =
    StateNotifierProvider.autoDispose<JastipBerandaNotifier, JastipBerandaState>(
        (ref) {
  return JastipBerandaNotifier(ref);
});

/// Detail produk per id. AutoDispose family.
final jastipProdukDetailProvider =
    FutureProvider.autoDispose.family<JastipProduk, int>((ref, id) {
  return ref.read(jastipRepositoryProvider).produkDetail(id);
});

/// Detail toko + produks per toko id. Record type supaya UI bisa pisah
/// toko info (header) vs produks (grid section).
final jastipTokoDetailProvider = FutureProvider.autoDispose
    .family<({JastipToko toko, List<JastipProduk> produks}), int>((ref, id) {
  return ref.read(jastipRepositoryProvider).tokoDetailFull(id);
});

/// Daftar toko jastip aktif — ringan (id, nama_toko, foto). Dipakai baris
/// ikon toko di beranda jastip. Gagal load → stream error, UI silent-hide.
/// LEGACY (case-6) — dipertahankan (endpoint /toko non-breaking), tapi UI
/// baru pakai [jastipWarungListProvider].
final jastipTokoListProvider =
    FutureProvider.autoDispose<List<JastipTokoRingkas>>((ref) {
  return ref.read(jastipRepositoryProvider).tokoList();
});

/// Daftar warung (lokasi fisik) aktif — case-6, GANTI baris toko di beranda.
/// Pelanggan browsing warung (lokasi fisik), bukan toko (identitas
/// reseller mitra). Gagal load → stream error, UI silent-hide.
final jastipWarungListProvider =
    FutureProvider.autoDispose<List<JastipWarungRingkas>>((ref) {
  return ref.read(jastipRepositoryProvider).warungList();
});

/// Detail warung + produks per warung id (case-6). Produk sudah GABUNGAN
/// semua toko yang gabung jualan di warung ini (backend, bukan client).
final jastipWarungDetailProvider = FutureProvider.autoDispose.family<
    ({JastipWarungRingkas warung, List<JastipProduk> produks}), int>(
  (ref, id) {
    return ref.read(jastipRepositoryProvider).warungDetailFull(id);
  },
);

/// Daftar kategori produk jastip aktif — dipakai chip filter "Explore
/// Categories" di beranda. Fetch dinamis dari backend (bukan hardcode)
/// supaya kategori baru yang admin tambah di Filament langsung muncul
/// tanpa perlu rebuild app.
///
/// Family key = parent id yang sedang di-drill (sub-tugas 5.2). `null` =
/// kategori ROOT. Diisi id kategori berAnak yang baru di-tap → refetch
/// anak-anaknya untuk baris chip berikutnya.
final jastipKategoriListProvider = FutureProvider.autoDispose
    .family<List<JastipKategoriItem>, int?>((ref, parentId) {
  return ref.read(jastipRepositoryProvider).kategoriList(parentId: parentId);
});

/// Daftar merek approved, mengikuti kategori aktif (sub-tugas 5.4). `null`
/// = "Semua" kategori aktif → semua merek approved. Family key = id
/// kategori aktif (dari `jastipBerandaProvider.state.kategori`, state yang
/// SAMA dipakai filter produk — JANGAN bikin state kategori-aktif terpisah,
/// lihat catatan case-5 sub-tugas 5.4).
final jastipMerekListProvider = FutureProvider.autoDispose
    .family<List<JastipMerekItem>, int?>((ref, kategoriId) {
  return ref.read(jastipRepositoryProvider).merekList(kategoriId: kategoriId);
});

/// Promo standalone — dipakai banner di beranda utama (home_screen).
/// Sengaja standalone (BUKAN reuse `jastipBerandaProvider`) karena:
/// - Beranda utama gak perlu state pagination + filter kategori.
/// - `jastipBerandaProvider` autoDispose: pas user di home (bukan di beranda
///   jastip), state-nya akan auto-rebuild dari nol tiap kali → boros.
/// - Promise banner = single fetch, idempoten, ringan.
///
/// Reuse di-level repository (`produkPromo()`), bukan notifier.
final jastipPromoProvider =
    FutureProvider.autoDispose<List<JastipProduk>>((ref) {
  return ref.read(jastipRepositoryProvider).produkPromo();
});
