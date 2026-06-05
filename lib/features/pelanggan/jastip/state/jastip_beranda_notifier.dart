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
  final JastipKategori kategori;
  final JastipSortHarga sort;
  final int currentPage;
  final int lastPage;
  final bool loadingInitial;
  final bool loadingMore;
  final String? error;

  const JastipBerandaState({
    this.promo = const [],
    this.produk = const [],
    this.kategori = JastipKategori.semua,
    this.sort = JastipSortHarga.hargaAsc,
    this.currentPage = 1,
    this.lastPage = 1,
    this.loadingInitial = false,
    this.loadingMore = false,
    this.error,
  });

  bool get hasMore => currentPage < lastPage;

  JastipBerandaState copyWith({
    List<JastipProduk>? promo,
    List<JastipProduk>? produk,
    JastipKategori? kategori,
    JastipSortHarga? sort,
    int? currentPage,
    int? lastPage,
    bool? loadingInitial,
    bool? loadingMore,
    String? error,
    bool clearError = false,
  }) {
    return JastipBerandaState(
      promo: promo ?? this.promo,
      produk: produk ?? this.produk,
      kategori: kategori ?? this.kategori,
      sort: sort ?? this.sort,
      currentPage: currentPage ?? this.currentPage,
      lastPage: lastPage ?? this.lastPage,
      loadingInitial: loadingInitial ?? this.loadingInitial,
      loadingMore: loadingMore ?? this.loadingMore,
      error: clearError ? null : (error ?? this.error),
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
    // Promo + produk page 1 paralel — independen, gak saling block.
    try {
      final results = await Future.wait([
        repo.produkPromo(),
        repo.produkList(kategori: state.kategori, sort: state.sort),
      ]);
      final promo = results[0] as List<JastipProduk>;
      final page = results[1] as JastipProdukPage;
      state = state.copyWith(
        promo: promo,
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

  /// Ganti kategori — reset list, refetch page 1.
  Future<void> setKategori(JastipKategori kategori) async {
    if (state.kategori == kategori) return;
    state = state.copyWith(
      kategori: kategori,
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
