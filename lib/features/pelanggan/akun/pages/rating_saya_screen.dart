import 'package:flutter/material.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';

class _RatingItem {
  final String zashaNama;
  final String zashaInitial;
  final int bintang;
  final String komentar;
  final String orderJudul;
  final String waktu;

  const _RatingItem({
    required this.zashaNama,
    required this.zashaInitial,
    required this.bintang,
    required this.komentar,
    required this.orderJudul,
    required this.waktu,
  });
}

class RatingSayaScreen extends StatelessWidget {
  const RatingSayaScreen({super.key});

  static const _ratings = [
    _RatingItem(
      zashaNama: 'Mas Anto',
      zashaInitial: 'A',
      bintang: 5,
      komentar: 'Cepat banget, ramah, hasil rapi. Pasti pakai lagi.',
      orderJudul: 'Servis AC bocor',
      waktu: '2 hari lalu',
    ),
    _RatingItem(
      zashaNama: 'Pak Joko',
      zashaInitial: 'J',
      bintang: 4,
      komentar: 'Sip, pesanan komplit. Cuma agak lama nyampe.',
      orderJudul: 'Beli rokok + nasi padang',
      waktu: '1 minggu lalu',
    ),
    _RatingItem(
      zashaNama: 'Mbak Sari',
      zashaInitial: 'S',
      bintang: 5,
      komentar: 'Mantap, jelas paham masalahnya. Recommended.',
      orderJudul: 'Install ulang Windows',
      waktu: '3 minggu lalu',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          ScreenHeader(
            title: 'Rating Saya Beri',
            subtitle: '${_ratings.length} rating diberikan',
            showBack: true,
          ),
          Expanded(
            child: _ratings.isEmpty
                ? const _EmptyRating()
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _ratings.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _RatingCard(item: _ratings[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RatingCard extends StatelessWidget {
  final _RatingItem item;

  const _RatingCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.navy, AppColors.navyDark],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  item.zashaInitial,
                  style: const TextStyle(
                    color: AppColors.gold,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.zashaNama,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                    Text(
                      '${item.orderJudul} · ${item.waktu}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.slate400,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: List.generate(5, (i) {
                  return Icon(
                    i < item.bintang
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 16,
                    color: i < item.bintang
                        ? AppColors.gold
                        : AppColors.slate200,
                  );
                }),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.bgWash,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              item.komentar,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.slate800,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyRating extends StatelessWidget {
  const _EmptyRating();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('⭐', style: TextStyle(fontSize: 48)),
            SizedBox(height: 14),
            Text(
              'Belum ada rating diberikan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Setelah order selesai, kasih rating buat Zasha biar yang lain tahu.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
