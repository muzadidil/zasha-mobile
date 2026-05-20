import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../theme/colors.dart';

enum OrderStatus { mencari, diambil, selesai }

class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  OrderStatus _status = OrderStatus.mencari;
  int _ratingValue = 0;
  Timer? _autoAcceptTimer;

  // Dummy data
  static const _orderId = 'ZS12345';
  static const _kategoriEmoji = '🛵';
  static const _judul = 'Beli rokok + nasi padang';
  static const _budget = 50000;
  static const _alamat =
      'Jl. Soekarno Hatta No. 123, Krajan, Kebomas, Gresik';
  static const _postedAgo = '2 menit lalu';
  static const _zashaNama = 'Mas Anto';
  static const _zashaInitial = 'A';
  static const _zashaRating = 4.8;
  static const _zashaTotalOrder = 67;

  @override
  void initState() {
    super.initState();
    _scheduleAutoAccept();
  }

  @override
  void dispose() {
    _autoAcceptTimer?.cancel();
    super.dispose();
  }

  void _scheduleAutoAccept() {
    _autoAcceptTimer?.cancel();
    _autoAcceptTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _status == OrderStatus.mencari) {
        setState(() => _status = OrderStatus.diambil);
      }
    });
  }

  void _setStatus(OrderStatus s) {
    setState(() {
      _status = s;
      _ratingValue = 0;
    });
    _autoAcceptTimer?.cancel();
    if (s == OrderStatus.mencari) _scheduleAutoAccept();
  }

  void _cancelOrder() {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Batalkan order?'),
        content: const Text(
          'Order yang dibatalkan tidak bisa dikembalikan. Yakin?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              context.go('/home');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Ya, batalkan'),
          ),
        ],
      ),
    );
  }

  void _kirimRating() {
    if (_ratingValue == 0) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Rating $_ratingValue bintang dikirim untuk $_zashaNama'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) context.go('/home');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeroHeader(
              status: _status,
              onBack: () => context.go('/home'),
              onChangeStatus: _setStatus,
            ),
            Transform.translate(
              offset: const Offset(0, -28),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    _OrderInfoCard(
                      orderId: _orderId,
                      emoji: _kategoriEmoji,
                      judul: _judul,
                      budget: _budget,
                      alamat: _alamat,
                      postedAgo: _postedAgo,
                      contactRevealed: _status != OrderStatus.mencari,
                    ),
                    const SizedBox(height: 14),
                    _StatusTracker(status: _status),
                    const SizedBox(height: 14),
                    if (_status == OrderStatus.mencari) ...[
                      const _MencariCard(),
                      const SizedBox(height: 14),
                      _CancelButton(onTap: _cancelOrder),
                    ],
                    if (_status == OrderStatus.diambil) ...[
                      _ZashaCard(
                        nama: _zashaNama,
                        initial: _zashaInitial,
                        rating: _zashaRating,
                        totalOrder: _zashaTotalOrder,
                      ),
                      const SizedBox(height: 14),
                      _NavigasiButton(),
                    ],
                    if (_status == OrderStatus.selesai) ...[
                      _ZashaCard(
                        nama: _zashaNama,
                        initial: _zashaInitial,
                        rating: _zashaRating,
                        totalOrder: _zashaTotalOrder,
                        compact: true,
                      ),
                      const SizedBox(height: 14),
                      _RatingCard(
                        zashaNama: _zashaNama,
                        value: _ratingValue,
                        onChanged: (v) => setState(() => _ratingValue = v),
                        onSubmit: _kirimRating,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// HERO HEADER
// ============================================================

class _HeroHeader extends StatelessWidget {
  final OrderStatus status;
  final VoidCallback onBack;
  final ValueChanged<OrderStatus> onChangeStatus;

  const _HeroHeader({
    required this.status,
    required this.onBack,
    required this.onChangeStatus,
  });

  ({Color bg, Color fg, String label, IconData icon}) get _badge {
    switch (status) {
      case OrderStatus.mencari:
        return (
          bg: AppColors.gold,
          fg: AppColors.navy,
          label: 'Mencari Zasha',
          icon: Icons.search_rounded,
        );
      case OrderStatus.diambil:
        return (
          bg: AppColors.info,
          fg: Colors.white,
          label: 'Sedang Dikerjakan',
          icon: Icons.engineering_rounded,
        );
      case OrderStatus.selesai:
        return (
          bg: AppColors.success,
          fg: Colors.white,
          label: 'Selesai',
          icon: Icons.check_circle_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final badge = _badge;
    return Container(
      padding: const EdgeInsets.only(top: 52, left: 20, right: 20, bottom: 56),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.navyDark],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.gold.withValues(alpha: 0.18),
                    AppColors.gold.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _RoundIconButton(icon: Icons.arrow_back, onTap: onBack),
                  const Spacer(),
                  const Text(
                    'Detail Order',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  _DemoStatusMenu(
                    current: status,
                    onPick: onChangeStatus,
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: badge.bg,
                  borderRadius: BorderRadius.circular(100),
                  boxShadow: [
                    BoxShadow(
                      color: badge.bg.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(badge.icon, color: badge.fg, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      badge.label,
                      style: TextStyle(
                        color: badge.fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _RoundIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _DemoStatusMenu extends StatelessWidget {
  final OrderStatus current;
  final ValueChanged<OrderStatus> onPick;

  const _DemoStatusMenu({required this.current, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<OrderStatus>(
      tooltip: 'Demo: ganti status',
      onSelected: onPick,
      icon: const Icon(Icons.more_vert, color: Colors.white),
      itemBuilder: (_) => [
        for (final s in OrderStatus.values)
          PopupMenuItem(
            value: s,
            child: Row(
              children: [
                Icon(
                  s == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 18,
                  color: s == current ? AppColors.navy : AppColors.slate400,
                ),
                const SizedBox(width: 8),
                Text('Demo: ${_label(s)}'),
              ],
            ),
          ),
      ],
    );
  }

  String _label(OrderStatus s) {
    switch (s) {
      case OrderStatus.mencari:
        return 'Mencari';
      case OrderStatus.diambil:
        return 'Diambil';
      case OrderStatus.selesai:
        return 'Selesai';
    }
  }
}

// ============================================================
// ORDER INFO CARD
// ============================================================

String _formatRp(int v) {
  final s = v.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    final fromEnd = s.length - i;
    buf.write(s[i]);
    if (fromEnd > 1 && (fromEnd - 1) % 3 == 0) buf.write('.');
  }
  return 'Rp $buf';
}

class _OrderInfoCard extends StatelessWidget {
  final String orderId;
  final String emoji;
  final String judul;
  final int budget;
  final String alamat;
  final String postedAgo;
  final bool contactRevealed;

  const _OrderInfoCard({
    required this.orderId,
    required this.emoji,
    required this.judul,
    required this.budget,
    required this.alamat,
    required this.postedAgo,
    required this.contactRevealed,
  });

  @override
  Widget build(BuildContext context) {
    return _SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.bgWash,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(emoji, style: const TextStyle(fontSize: 26)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      judul,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          'ID $orderId',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.slate400,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Text(
                          ' • ',
                          style: TextStyle(color: AppColors.slate400),
                        ),
                        Text(
                          postedAgo,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.slate400,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.navy, AppColors.navyDark],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.payments_outlined,
                  color: AppColors.gold,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'BUDGET',
                      style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      _formatRp(budget),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.location_on_outlined,
                color: AppColors.slate600,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  contactRevealed ? alamat : _maskAlamat(alamat),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.slate600,
                    height: 1.4,
                  ),
                ),
              ),
              if (!contactRevealed)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.lock_outline,
                    color: AppColors.slate400,
                    size: 14,
                  ),
                ),
            ],
          ),
          if (!contactRevealed) ...[
            const SizedBox(height: 6),
            const Text(
              'Alamat lengkap muncul setelah ada Zasha yang ambil.',
              style: TextStyle(
                fontSize: 10,
                fontStyle: FontStyle.italic,
                color: AppColors.slate400,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _maskAlamat(String s) {
    // Tampilkan hanya area/kelurahan (3 kata terakhir)
    final parts = s.split(',');
    if (parts.length <= 2) return s;
    return '${parts[parts.length - 3].trim()}, ${parts[parts.length - 2].trim()}, ${parts.last.trim()}';
  }
}

// ============================================================
// STATUS TRACKER
// ============================================================

class _StatusTracker extends StatelessWidget {
  final OrderStatus status;

  const _StatusTracker({required this.status});

  int get _activeIndex {
    switch (status) {
      case OrderStatus.mencari:
        return 0;
      case OrderStatus.diambil:
        return 1;
      case OrderStatus.selesai:
        return 2;
    }
  }

  @override
  Widget build(BuildContext context) {
    const steps = [
      ('Order Diposting', Icons.post_add_rounded),
      ('Diambil Zasha', Icons.handshake_rounded),
      ('Order Selesai', Icons.check_circle_rounded),
    ];
    return _SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'STATUS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.slate600,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < steps.length; i++)
            _TrackerStep(
              icon: steps[i].$2,
              label: steps[i].$1,
              done: i < _activeIndex,
              active: i == _activeIndex,
              isLast: i == steps.length - 1,
            ),
        ],
      ),
    );
  }
}

class _TrackerStep extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool done;
  final bool active;
  final bool isLast;

  const _TrackerStep({
    required this.icon,
    required this.label,
    required this.done,
    required this.active,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final color = done
        ? AppColors.success
        : active
            ? AppColors.navy
            : AppColors.slate200;
    final labelColor =
        done || active ? AppColors.slate800 : AppColors.slate400;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: done || active ? color : Colors.white,
                  border: Border.all(
                    color: color,
                    width: 2,
                  ),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  done ? Icons.check : icon,
                  size: 16,
                  color: done || active ? Colors.white : AppColors.slate400,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: done ? AppColors.success : AppColors.slate200,
                    margin: const EdgeInsets.symmetric(vertical: 2),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 20, top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w700,
                      color: labelColor,
                    ),
                  ),
                  if (active)
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text(
                        'Sedang berlangsung…',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.navy,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// MENCARI CARD (pulse animation while waiting)
// ============================================================

class _MencariCard extends StatefulWidget {
  const _MencariCard();

  @override
  State<_MencariCard> createState() => _MencariCardState();
}

class _MencariCardState extends State<_MencariCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SoftCard(
      child: Column(
        children: [
          SizedBox(
            width: 80,
            height: 80,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: _ctrl,
                  builder: (_, _) {
                    final t = _ctrl.value;
                    return Container(
                      width: 50 + 30 * t,
                      height: 50 + 30 * t,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.gold.withValues(alpha: (1 - t) * 0.4),
                      ),
                    );
                  },
                ),
                Container(
                  width: 50,
                  height: 50,
                  decoration: const BoxDecoration(
                    color: AppColors.gold,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.radar_rounded,
                    color: AppColors.navy,
                    size: 26,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Menunggu Zasha terdekat…',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.slate800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Order kamu sudah muncul di papan Zasha terdekat.',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.slate600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _CancelButton extends StatelessWidget {
  final VoidCallback onTap;

  const _CancelButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.close, size: 18),
        label: const Text(
          'Batalkan Order',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.danger,
          side: BorderSide(color: AppColors.danger.withValues(alpha: 0.4)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// ZASHA CARD
// ============================================================

class _ZashaCard extends StatelessWidget {
  final String nama;
  final String initial;
  final double rating;
  final int totalOrder;
  final bool compact;

  const _ZashaCard({
    required this.nama,
    required this.initial,
    required this.rating,
    required this.totalOrder,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return _SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.navy, AppColors.navyDark],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          nama,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate800,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.verified_rounded,
                          color: AppColors.info,
                          size: 16,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: AppColors.gold,
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          rating.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate800,
                          ),
                        ),
                        Text(
                          ' • $totalOrder order',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.slate600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ContactButton(
                    label: 'WhatsApp',
                    icon: Icons.chat_rounded,
                    color: const Color(0xFF25D366),
                    onTap: () => _toast(context, 'Buka WhatsApp $nama'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ContactButton(
                    label: 'Telepon',
                    icon: Icons.call_rounded,
                    color: AppColors.navy,
                    onTap: () => _toast(context, 'Telepon $nama'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _toast(BuildContext context, String msg) {
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _ContactButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ContactButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _NavigasiButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: OutlinedButton.icon(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Buka navigasi ke Zasha'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
        icon: const Icon(Icons.navigation_rounded, size: 18),
        label: const Text(
          'Lihat Navigasi',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.navy,
          side: const BorderSide(color: AppColors.navy),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// RATING CARD
// ============================================================

class _RatingCard extends StatelessWidget {
  final String zashaNama;
  final int value;
  final ValueChanged<int> onChanged;
  final VoidCallback onSubmit;

  const _RatingCard({
    required this.zashaNama,
    required this.value,
    required this.onChanged,
    required this.onSubmit,
  });

  String get _hint {
    switch (value) {
      case 1:
        return 'Sangat kecewa';
      case 2:
        return 'Kurang';
      case 3:
        return 'Cukup';
      case 4:
        return 'Bagus';
      case 5:
        return 'Mantap! Pasti pakai lagi.';
      default:
        return 'Ketuk bintang untuk beri rating';
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SoftCard(
      child: Column(
        children: [
          Text(
            'Beri rating untuk $zashaNama',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.slate800,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (int i = 1; i <= 5; i++)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChanged(i);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: AnimatedScale(
                      scale: i <= value ? 1.15 : 1.0,
                      duration: const Duration(milliseconds: 150),
                      child: Icon(
                        i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
                        size: 40,
                        color: i <= value
                            ? AppColors.gold
                            : AppColors.slate200,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _hint,
            style: TextStyle(
              fontSize: 12,
              color: value > 0 ? AppColors.navy : AppColors.slate400,
              fontWeight:
                  value > 0 ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: value == 0 ? null : onSubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.slate200,
                disabledForegroundColor: AppColors.slate400,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Kirim Rating',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// SOFT CARD WRAPPER
// ============================================================

class _SoftCard extends StatelessWidget {
  final Widget child;

  const _SoftCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}
