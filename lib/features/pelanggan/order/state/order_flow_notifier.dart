// Iterasi 1 — state provider terpusat untuk refactor bottom-sheet order flow.
// BELUM dipakai UI manapun. Method-method di bawah masih stub (state-only,
// tanpa API call/Pusher/Timer) — diisi bertahap di iterasi berikutnya.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/bidding_order.dart';

enum OrderFlowStep {
  form,
  searching,
  offers,
  matched,
  pin,
  rating,
  closed,
}

/// Snapshot data mentah (bukan controller) satu baris item rincian —
/// dipakai baik untuk tabel manual maupun rincian per-titik pickup jastip.
class OrderFormDraftItem {
  final String nama;
  final int qty;
  final int hargaSatuan;
  const OrderFormDraftItem({
    required this.nama,
    required this.qty,
    required this.hargaSatuan,
  });
}

/// Snapshot satu titik pickup (lihat `_PickupRow` di order_form_content.dart)
/// — alamat/lat/lng + rincian item di titik itu.
class OrderFormDraftPickup {
  final String? alamat;
  final double? lat;
  final double? lng;
  final List<OrderFormDraftItem> items;
  const OrderFormDraftPickup({
    this.alamat,
    this.lat,
    this.lng,
    this.items = const [],
  });
}

/// Draft in-memory form posting order (case-27) — SATU slot, cuma field
/// data mentah (bukan TextEditingController, bukan objek Kategori) supaya
/// aman dipegang provider root-scoped tanpa risiko leak/dispose issue.
/// Dipertahankan selama pelanggan masih di alur form yang sama walau order
/// yang baru saja di-post berakhir expired (bukan salah pelanggan) — TAPI
/// direset begitu pelanggan keluar dari halaman post order (navigasi ke
/// home) atau order berhasil di-post. TIDAK PERNAH ditulis ke storage
/// permanen (SharedPreferences/DB lokal) — murni di memori, hilang saat
/// app benar-benar di-kill.
class OrderFormDraft {
  final int? kategoriId;
  final String deskripsi;
  final int budget;
  final DateTime? jadwalMulai;

  // Tabel manual (kategori tanpa template rincian).
  final List<OrderFormDraftItem> tabelRows;

  // Template rincian (kategori dengan rincian_varians/rincian_items).
  final int? selectedVarianId;
  final Set<int> templateChecked;
  final Map<int, int> templateQty;

  // Mekanisme lokasi lama (butuhAlamatPickup).
  final String? pickupAlamat;
  final double? pickupLat;
  final double? pickupLng;

  // Mekanisme lokasi dua-titik baru (tipeLokasi).
  final String? jemputAlamat;
  final double? jemputLat;
  final double? jemputLng;
  final String? tujuanAntarAlamat;
  final double? tujuanAntarLat;
  final double? tujuanAntarLng;

  // Rincian item titik pertama (jastip) + titik jemput tambahan.
  final List<OrderFormDraftItem> firstPickupItems;
  final List<OrderFormDraftPickup> extraPickups;

  const OrderFormDraft({
    this.kategoriId,
    this.deskripsi = '',
    this.budget = 0,
    this.jadwalMulai,
    this.tabelRows = const [],
    this.selectedVarianId,
    this.templateChecked = const {},
    this.templateQty = const {},
    this.pickupAlamat,
    this.pickupLat,
    this.pickupLng,
    this.jemputAlamat,
    this.jemputLat,
    this.jemputLng,
    this.tujuanAntarAlamat,
    this.tujuanAntarLat,
    this.tujuanAntarLng,
    this.firstPickupItems = const [],
    this.extraPickups = const [],
  });
}

class OrderFlowState {
  final OrderFlowStep step;
  final BiddingOrder? order;
  final List<dynamic> offers;
  final bool isLoading;
  // Draft form terakhir yang gagal/expired karena sistem — lihat
  // OrderFormDraft. Null = tidak ada draft (kondisi normal/setelah reset).
  final OrderFormDraft? draft;

  const OrderFlowState({
    this.step = OrderFlowStep.form,
    this.order,
    this.offers = const [],
    this.isLoading = false,
    this.draft,
  });

  OrderFlowState copyWith({
    OrderFlowStep? step,
    BiddingOrder? order,
    List<dynamic>? offers,
    bool? isLoading,
    // Pakai ValueGetter agar bisa eksplisit set null (clear draft) — beda
    // dari pola `?? this.draft` yang tidak bisa membedakan "tidak diubah"
    // dari "sengaja di-null-kan".
    Object? draft = _unset,
  }) {
    return OrderFlowState(
      step: step ?? this.step,
      order: order ?? this.order,
      offers: offers ?? this.offers,
      isLoading: isLoading ?? this.isLoading,
      draft: identical(draft, _unset) ? this.draft : draft as OrderFormDraft?,
    );
  }
}

const Object _unset = Object();

class OrderFlowNotifier extends Notifier<OrderFlowState> {
  @override
  OrderFlowState build() => const OrderFlowState();

  // createOrder tetap dilakukan di OrderFormContent (state form lokal di
  // sana) — method ini menerima hasilnya lalu pindah ke step searching.
  void submitOrder(dynamic data) {
    state = state.copyWith(
      order: data is BiddingOrder ? data : state.order,
      step: OrderFlowStep.searching,
    );
  }

  // TODO(iterasi-2+): dipanggil dari listener Pusher TawaranMasuk.
  void onOfferReceived(dynamic offer) {
    state = state.copyWith(offers: [...state.offers, offer]);
  }

  // TODO(iterasi-2+): panggil BiddingRepository.acceptOffer sebelum pindah step.
  void acceptOffer(dynamic offerId) {
    state = state.copyWith(step: OrderFlowStep.matched);
  }

  // TODO(iterasi-2+): hapus offer dari list (reject lokal, sama seperti
  // _onReject di _BiddingScreen sekarang — API belum ada endpoint reject).
  void rejectOffer(dynamic offerId) {}

  // TODO(iterasi-2+): panggil BiddingRepository.cancelOrder, lalu reset().
  void cancelOrder() {}

  // Mapping status backend → OrderFlowStep. Status yang tidak dikenal
  // (mis. legacy 'pending') tidak mengubah step.
  void onStatusChanged(String status) {
    final step = switch (status) {
      BiddingOrder.statusMencari || BiddingOrder.statusNego =>
        OrderFlowStep.searching,
      BiddingOrder.statusSepakat || BiddingOrder.statusBerjalan =>
        OrderFlowStep.matched,
      BiddingOrder.statusSelesai => OrderFlowStep.rating,
      BiddingOrder.statusBatal ||
      BiddingOrder.statusExpired =>
        OrderFlowStep.closed,
      _ => null,
    };
    if (step != null && step != state.step) {
      state = state.copyWith(step: step);
    }
  }

  /// Sinkronisasi order dari konten sheet (OrderMatchedContent.onOrderUpdated
  /// dst.) — update object order + derive step dari status barunya.
  void updateOrder(BiddingOrder order) {
    state = state.copyWith(order: order);
    onStatusChanged(order.status);
  }

  /// Resume flow dari order aktif yang masih jalan — dipakai OrderFlowScreen
  /// saat dibuka dan menemukan order pelanggan berstatus mencari/nego/
  /// sepakat/berjalan (kasus: pelanggan keluar aplikasi saat order belum
  /// selesai, lalu balik). Set order + derive step dari status, sehingga
  /// sheet langsung menampilkan bidding/tracking, bukan form kosong.
  void resumeFromOrder(BiddingOrder order) {
    state = state.copyWith(order: order);
    onStatusChanged(order.status);
  }

  // TODO(iterasi-2+): dipanggil saat OrderSepakat event / acceptOffer sukses.
  void onMatched(BiddingOrder order) {
    state = state.copyWith(step: OrderFlowStep.matched, order: order);
  }

  // TODO(iterasi-2+): panggil endpoint confirm PIN (kalau ada di sisi
  // pelanggan) atau sekadar transisi tampilan menunggu mitra input PIN.
  void confirmPin(String pin) {}

  // TODO(iterasi-2+): panggil endpoint rating, lalu step → closed.
  void submitRating(dynamic rating) {}

  // Balik ke step form + buang order/offers — draft SENGAJA dipertahankan
  // (lihat OrderFormDraft) karena reset() dipanggil juga dari alur "Coba
  // Lagi" pasca order expired (case-27, bukan salah pelanggan). Draft
  // hanya dibuang lewat clearDraft(), dipanggil eksplisit di titik
  // "pelanggan keluar dari form"/"order sukses" (lihat OrderFlowScreen).
  void reset() {
    state = OrderFlowState(draft: state.draft);
  }

  /// Simpan snapshot draft in-memory (case-27) — dipanggil dari
  /// OrderFormContent.dispose() saat form unmount karena order baru saja
  /// expired/gagal karena sistem (BUKAN saat pelanggan sengaja keluar/
  /// submit sukses, lihat clearDraft()).
  void saveDraft(OrderFormDraft draft) {
    state = state.copyWith(draft: draft);
  }

  /// Buang draft — dipanggil saat pelanggan keluar dari halaman post order
  /// (balik ke home) atau order berhasil di-post (form kembali kosong).
  void clearDraft() {
    state = state.copyWith(draft: null);
  }
}

final orderFlowProvider =
    NotifierProvider<OrderFlowNotifier, OrderFlowState>(OrderFlowNotifier.new);
