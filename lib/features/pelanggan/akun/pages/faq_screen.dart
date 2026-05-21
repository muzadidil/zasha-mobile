import 'package:flutter/material.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';

class _FaqItem {
  final String question;
  final String answer;

  const _FaqItem({required this.question, required this.answer});
}

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  static const _faqs = [
    _FaqItem(
      question: 'Apa itu Zasha?',
      answer:
          'Zasha adalah aggregator marketplace untuk segala jenis jasa di Gresik dan sekitarnya. Kamu posting kebutuhan + budget, Zasha (penyedia jasa) yang sanggup akan ambil ordermu.',
    ),
    _FaqItem(
      question: 'Bagaimana cara bayar Zasha?',
      answer:
          'Pembayaran LANGSUNG ke Zasha, bukan lewat platform. Kamu pilih metode bayar (tunai/transfer/e-money) saat posting order — itu jadi info untuk Zasha. Setelah order selesai, bayar langsung ke Zasha sesuai metode yang kamu pilih.',
    ),
    _FaqItem(
      question: 'Apakah ada biaya untuk pelanggan?',
      answer:
          'TIDAK. Pelanggan tidak bayar fee apapun ke Zasha. Komisi 5% dipotong dari saldo Zasha saat dia ambil order — bukan tambahan biaya untuk kamu.',
    ),
    _FaqItem(
      question: 'Berapa lama Zasha biasanya ambil order?',
      answer:
          'Tergantung kategori, lokasi, dan budget. Jastip/antar makanan biasanya 1-5 menit. Servis/jasa khusus bisa lebih lama. Kalau tidak ada Zasha yang ambil sampai batas waktu, order kamu otomatis expired.',
    ),
    _FaqItem(
      question: 'Bagaimana kalau Zasha tidak sesuai harapan?',
      answer:
          'Kasih rating jujur setelah selesai. Rating buruk berulang akan bikin Zasha sulit dapat order. Untuk masalah serius (penipuan/penyalahgunaan), pakai menu "Laporkan Penyalahgunaan" di Akun.',
    ),
    _FaqItem(
      question: 'Bisa cancel order setelah Zasha ambil?',
      answer:
          'TIDAK. Setelah Zasha ambil order, kamu tidak bisa cancel. Filosofi kami: saat Zasha ambil = deal. Selebihnya urusan kamu dengan Zasha langsung via WhatsApp.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          const ScreenHeader(
            title: 'FAQ',
            subtitle: 'Pertanyaan yang sering ditanya',
            showBack: true,
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _faqs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _FaqTile(item: _faqs[i]),
            ),
          ),
        ],
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  final _FaqItem item;

  const _FaqTile({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
        ),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding:
              const EdgeInsets.fromLTRB(14, 0, 14, 14),
          iconColor: AppColors.navy,
          collapsedIconColor: AppColors.slate400,
          shape: const RoundedRectangleBorder(
            side: BorderSide.none,
          ),
          collapsedShape: const RoundedRectangleBorder(
            side: BorderSide.none,
          ),
          title: Text(
            item.question,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.slate800,
            ),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                item.answer,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.slate600,
                  height: 1.6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
