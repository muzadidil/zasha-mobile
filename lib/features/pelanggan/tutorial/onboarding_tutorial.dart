// TUTORIAL INTERAKTIF ONBOARDING — TAHAP 1.
// Komponen mandiri. Tidak menyentuh alur asli (post/bidding/PIN/order),
// login, atau routing utama. Semua data palsu/lokal, tanpa network.
// Trigger sementara: route '/tutorial' (lihat app_router.dart).
// TEMP — diganti trigger di tahap 2.

import 'dart:async';
import 'package:flutter/material.dart';
import '../../../theme/colors.dart';

class OnboardingTutorial extends StatefulWidget {
  final VoidCallback onFinish;

  const OnboardingTutorial({super.key, required this.onFinish});

  @override
  State<OnboardingTutorial> createState() => _OnboardingTutorialState();
}

class _OnboardingTutorialState extends State<OnboardingTutorial> {
  static const int _totalGuidedSteps = 5; // 1..5 (langkah ke-6 = layar selesai)
  int _step = 0; // 0..5
  Timer? _autoTimer;

  @override
  void initState() {
    super.initState();
    _scheduleAutoAdvance();
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  void _next() {
    _autoTimer?.cancel();
    if (_step >= 5) {
      widget.onFinish();
      return;
    }
    setState(() => _step++);
    _scheduleAutoAdvance();
  }

  void _skip() {
    _autoTimer?.cancel();
    setState(() => _step = 5);
  }

  void _scheduleAutoAdvance() {
    if (_step == 2) {
      _autoTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) _next();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final size = c.biggest;
            if (_step == 5) {
              return _FinishLayer(onMulai: widget.onFinish);
            }
            return _buildGuidedStep(size);
          },
        ),
      ),
    );
  }

  Widget _buildGuidedStep(Size size) {
    final highlight = _highlightFor(_step, size);
    final tooltip = _tooltipFor(_step);
    return Stack(
      children: [
        _buildSim(_step, size),
        ..._dimAround(highlight, size),
        _highlightFrame(highlight),
        _tooltipBubble(tooltip, highlight, size),
        Positioned(
          top: 8,
          right: 12,
          child: _SkipButton(onTap: _skip),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 20,
          child: Center(
            child: _ProgressDots(current: _step, total: _totalGuidedSteps),
          ),
        ),
      ],
    );
  }

  Widget _buildSim(int step, Size size) {
    switch (step) {
      case 0:
        return const _Step1HomeSim();
      case 1:
        return const _Step2FormSim();
      case 2:
        return const _Step3SearchingSim();
      case 3:
        return _Step4BiddingSim(onTerima: _next);
      case 4:
        return const _Step5PinSim();
      default:
        return const SizedBox.shrink();
    }
  }

  Rect _highlightFor(int step, Size size) {
    final w = size.width;
    final h = size.height;
    switch (step) {
      case 0:
        return Rect.fromLTWH(12, h * 0.30, w - 24, h * 0.34);
      case 1:
        return Rect.fromLTWH(20, h - 100, w - 40, 56);
      case 2:
        return Rect.fromCenter(
          center: Offset(w / 2, h * 0.38),
          width: 160,
          height: 160,
        );
      case 3:
        return Rect.fromLTWH(12, h * 0.18, w - 24, h * 0.40);
      case 4:
        return Rect.fromLTWH((w - 280) / 2, h * 0.32, 280, 88);
      default:
        return Rect.zero;
    }
  }

  _TooltipSpec _tooltipFor(int step) {
    switch (step) {
      case 0:
        return _TooltipSpec(
          icon: Icons.touch_app_rounded,
          stepLabel: 'Langkah 1 dari 5',
          title: 'Pilih kategori',
          body: 'Pilih kategori sesuai bantuan yang kamu butuhkan.',
          actionLabel: 'Lanjut',
          onAction: _next,
        );
      case 1:
        return _TooltipSpec(
          icon: Icons.send_rounded,
          stepLabel: 'Langkah 2 dari 5',
          title: 'Posting order',
          body: 'Setelah isi detail, tekan tombol posting order.',
          actionLabel: 'Posting Order',
          onAction: _next,
        );
      case 2:
        return const _TooltipSpec(
          icon: Icons.search_rounded,
          stepLabel: 'Langkah 3 dari 5',
          title: 'Mencari mitra',
          body: 'Sistem akan menemukan mitra terdekat untukmu.',
          actionLabel: null,
          onAction: null,
        );
      case 3:
        return const _TooltipSpec(
          icon: Icons.group_rounded,
          stepLabel: 'Langkah 4 dari 5',
          title: 'Pilih mitra',
          body: 'Lihat mitra yang siap. Tekan Terima untuk lanjut.',
          actionLabel: null,
          onAction: null,
        );
      case 4:
        return _TooltipSpec(
          icon: Icons.pin_rounded,
          stepLabel: 'Langkah 5 dari 5',
          title: 'Kasih PIN ke mitra',
          body: 'Mitra akan minta PIN ini untuk verifikasi. Jangan kasih ke siapa pun.',
          actionLabel: 'Selesai',
          onAction: _next,
        );
      default:
        return const _TooltipSpec(
          icon: Icons.info_outline,
          stepLabel: '',
          title: '',
          body: '',
          actionLabel: null,
          onAction: null,
        );
    }
  }

  List<Widget> _dimAround(Rect h, Size size) {
    const dim = Color(0xCC0B1230);
    final clamped = Rect.fromLTRB(
      h.left.clamp(0.0, size.width),
      h.top.clamp(0.0, size.height),
      h.right.clamp(0.0, size.width),
      h.bottom.clamp(0.0, size.height),
    );
    return [
      Positioned(
        left: 0,
        top: 0,
        right: 0,
        height: clamped.top,
        child: Container(color: dim),
      ),
      Positioned(
        left: 0,
        top: clamped.bottom,
        right: 0,
        bottom: 0,
        child: Container(color: dim),
      ),
      Positioned(
        left: 0,
        top: clamped.top,
        width: clamped.left,
        height: clamped.height,
        child: Container(color: dim),
      ),
      Positioned(
        right: 0,
        top: clamped.top,
        width: size.width - clamped.right,
        height: clamped.height,
        child: Container(color: dim),
      ),
    ];
  }

  Widget _highlightFrame(Rect h) {
    return Positioned.fromRect(
      rect: h,
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.gold, width: 2),
            boxShadow: [
              BoxShadow(
                color: AppColors.gold.withValues(alpha: 0.55),
                blurRadius: 22,
                spreadRadius: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tooltipBubble(_TooltipSpec t, Rect highlight, Size size) {
    const tooltipMaxWidth = 320.0;
    const tooltipHeightEstimate = 200.0;
    final bubbleWidth =
        (size.width - 32).clamp(0, tooltipMaxWidth).toDouble();
    final spaceBelow = size.height - highlight.bottom;
    final placeBelow = spaceBelow > tooltipHeightEstimate + 32;
    final left = (size.width - bubbleWidth) / 2;
    final rawTop = placeBelow
        ? highlight.bottom + 16
        : highlight.top - tooltipHeightEstimate - 16;
    final top = rawTop.clamp(40.0, size.height - tooltipHeightEstimate - 40);
    return Positioned(
      left: left,
      top: top,
      width: bubbleWidth,
      child: _TooltipBubble(spec: t),
    );
  }
}

class _TooltipSpec {
  final IconData icon;
  final String stepLabel;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _TooltipSpec({
    required this.icon,
    required this.stepLabel,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
  });
}

class _TooltipBubble extends StatelessWidget {
  final _TooltipSpec spec;

  const _TooltipBubble({required this.spec});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(spec.icon, color: AppColors.gold, size: 20),
              ),
              const SizedBox(width: 10),
              Text(
                spec.stepLabel,
                style: const TextStyle(
                  color: AppColors.slate600,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            spec.title,
            style: const TextStyle(
              color: AppColors.navy,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            spec.body,
            style: const TextStyle(
              color: AppColors.slate600,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (spec.actionLabel != null) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: spec.onAction,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  spec.actionLabel!,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SkipButton extends StatelessWidget {
  final VoidCallback onTap;

  const _SkipButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(100),
      child: InkWell(
        borderRadius: BorderRadius.circular(100),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: const Text(
            'Lewati',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  final int current;
  final int total;

  const _ProgressDots({required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: List.generate(total, (i) {
        final active = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: active ? 18 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: active
                ? AppColors.gold
                : Colors.white.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(100),
          ),
        );
      }),
    );
  }
}

// ============================================================
// SIMULATED SCREENS (semua palsu, tidak memanggil network)
// ============================================================

class _Step1HomeSim extends StatelessWidget {
  const _Step1HomeSim();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.navy,
                ),
                child: const Text(
                  'T',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Halo,',
                    style: TextStyle(fontSize: 11, color: AppColors.slate600),
                  ),
                  Text(
                    'Tutorial 👋',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate800,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.slate200),
            ),
            child: const Row(
              children: [
                Icon(Icons.add_rounded, color: AppColors.navy),
                SizedBox(width: 10),
                Text(
                  'Posting Order Baru',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Mau bantuan apa?',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: AppColors.slate800,
            ),
          ),
          const SizedBox(height: 10),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.85,
            children: const [
              _SimCategoryTile(
                icon: Icons.local_shipping_rounded,
                label: 'Pindahan',
              ),
              _SimCategoryTile(
                icon: Icons.cleaning_services_rounded,
                label: 'Bersih Rumah',
              ),
              _SimCategoryTile(
                icon: Icons.devices_rounded,
                label: 'Servis HP',
              ),
              _SimCategoryTile(
                icon: Icons.code_rounded,
                label: 'Coding',
              ),
              _SimCategoryTile(
                icon: Icons.handyman_rounded,
                label: 'Tukang',
              ),
              _SimCategoryTile(
                icon: Icons.palette_rounded,
                label: 'Desain',
              ),
              _SimCategoryTile(
                icon: Icons.spa_rounded,
                label: 'Pijat',
              ),
              _SimCategoryTile(
                icon: Icons.more_horiz_rounded,
                label: 'Lainnya',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SimCategoryTile extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SimCategoryTile({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.15)),
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 24, color: AppColors.navy),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.slate800,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _Step2FormSim extends StatelessWidget {
  const _Step2FormSim();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          physics: const NeverScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.arrow_back, color: AppColors.navy),
                  SizedBox(width: 10),
                  Text(
                    'Posting Order',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.navy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.devices_rounded,
                      color: AppColors.navy,
                      size: 16,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Servis HP/Laptop',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const _SimFieldLabel('Judul order'),
              const _SimField(value: 'Servis layar HP'),
              const SizedBox(height: 12),
              const _SimFieldLabel('Anggaran'),
              const _SimField(value: 'Rp 50.000'),
              const SizedBox(height: 12),
              const _SimFieldLabel('Catatan'),
              const _SimField(value: 'Layar pecah, tolong diganti'),
            ],
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: 44,
          height: 56,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: const Text(
              'Posting Order',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SimFieldLabel extends StatelessWidget {
  final String text;

  const _SimFieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          color: AppColors.slate600,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SimField extends StatelessWidget {
  final String value;

  const _SimField({required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Text(
        value,
        style: const TextStyle(fontSize: 13, color: AppColors.slate800),
      ),
    );
  }
}

class _Step3SearchingSim extends StatelessWidget {
  const _Step3SearchingSim();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 88,
            height: 88,
            child: CircularProgressIndicator(
              strokeWidth: 4,
              backgroundColor: AppColors.slate200,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.gold),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Mencari mitra terbaik...',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Sebentar ya',
            style: TextStyle(color: AppColors.slate600, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Step4BiddingSim extends StatelessWidget {
  final VoidCallback onTerima;

  const _Step4BiddingSim({required this.onTerima});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Mitra yang siap',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: AppColors.slate800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '2 mitra menawarkan diri',
            style: TextStyle(fontSize: 12, color: AppColors.slate600),
          ),
          const SizedBox(height: 14),
          _SimMitraCard(
            nama: 'Andi Wijaya',
            rating: 4.8,
            harga: 'Rp 50.000',
            onTap: onTerima,
          ),
          const SizedBox(height: 10),
          _SimMitraCard(
            nama: 'Budi Santoso',
            rating: 4.6,
            harga: 'Rp 55.000',
            onTap: onTerima,
          ),
        ],
      ),
    );
  }
}

class _SimMitraCard extends StatelessWidget {
  final String nama;
  final double rating;
  final String harga;
  final VoidCallback onTap;

  const _SimMitraCard({
    required this.nama,
    required this.rating,
    required this.harga,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.navy.withValues(alpha: 0.12),
            ),
            child: Text(
              nama[0],
              style: const TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: AppColors.slate800,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 14,
                      color: AppColors.gold,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      rating.toString(),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.slate600,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      harga,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.gold,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Terima',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _Step5PinSim extends StatelessWidget {
  const _Step5PinSim();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Text(
            'PIN-mu',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              fontSize: 14,
            ),
          ),
          SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _PinBox(digit: '4'),
              SizedBox(width: 10),
              _PinBox(digit: '8'),
              SizedBox(width: 10),
              _PinBox(digit: '2'),
              SizedBox(width: 10),
              _PinBox(digit: '1'),
            ],
          ),
          SizedBox(height: 16),
          Text(
            'Tunjukkan ke mitra ya',
            style: TextStyle(fontSize: 12, color: AppColors.slate600),
          ),
        ],
      ),
    );
  }
}

class _PinBox extends StatelessWidget {
  final String digit;

  const _PinBox({required this.digit});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold, width: 2),
      ),
      child: Text(
        digit,
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          color: AppColors.navy,
        ),
      ),
    );
  }
}

// ============================================================
// LANGKAH 6 — SELESAI (tanpa overlay gelap)
// ============================================================

class _FinishLayer extends StatelessWidget {
  final VoidCallback onMulai;

  const _FinishLayer({required this.onMulai});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 110,
            height: 110,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.gold.withValues(alpha: 0.15),
            ),
            child: Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.gold,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Colors.white,
                size: 40,
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Tutorial selesai!',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Sekarang kamu siap pakai Zasha.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: AppColors.slate600),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onMulai,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Mulai pakai Zasha',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
