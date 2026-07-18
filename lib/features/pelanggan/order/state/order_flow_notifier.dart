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

class OrderFlowState {
  final OrderFlowStep step;
  final BiddingOrder? order;
  final List<dynamic> offers;
  final bool isLoading;

  const OrderFlowState({
    this.step = OrderFlowStep.form,
    this.order,
    this.offers = const [],
    this.isLoading = false,
  });

  OrderFlowState copyWith({
    OrderFlowStep? step,
    BiddingOrder? order,
    List<dynamic>? offers,
    bool? isLoading,
  }) {
    return OrderFlowState(
      step: step ?? this.step,
      order: order ?? this.order,
      offers: offers ?? this.offers,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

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

  void reset() {
    state = const OrderFlowState();
  }
}

final orderFlowProvider =
    NotifierProvider<OrderFlowNotifier, OrderFlowState>(OrderFlowNotifier.new);
