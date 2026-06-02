import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/api_exception.dart';
import '../../../../core/errors/user_friendly_error.dart';
import '../../../../shared/widgets/screen_header.dart';
import '../../../../theme/colors.dart';
import '../data/ratings_repository.dart';

/// Layar "Rating Saya" — daftar rating yang DITERIMA pelanggan dari mitra
/// (mirip rider rating di Uber/Grab). Wire ke GET /v1/pelanggan/ratings.
///
/// Catatan: backend saat ini belum kirim nama mitra di payload (cuma
/// from_type='zasha'). UI tampilkan generic "Mitra Zasha" — kalau backend
/// nanti tambah `from_nama`, mapping di [ReceivedRating] tinggal di-update.
class RatingSayaScreen extends ConsumerStatefulWidget {
  const RatingSayaScreen({super.key});

  @override
  ConsumerState<RatingSayaScreen> createState() => _RatingSayaScreenState();
}

class _RatingSayaScreenState extends ConsumerState<RatingSayaScreen> {
  Future<void> _onRefresh() async {
    ref.invalidate(pelangganRatingsProvider);
    await ref.read(pelangganRatingsProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final asyncPage = ref.watch(pelangganRatingsProvider);

    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          const ScreenHeader(
            title: 'Rating Saya',
            subtitle: 'Penilaian mitra terhadap kamu',
            showBack: true,
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.navy,
              onRefresh: _onRefresh,
              child: asyncPage.when(
                loading: () => const _LoadingState(),
                error: (e, _) => _ErrorState(
                  message: e is ApiException
                      ? e.message
                      : userFriendlyError(e),
                  onRetry: () => ref.invalidate(pelangganRatingsProvider),
                ),
                data: (page) => _RatingList(page: page),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingList extends StatelessWidget {
  final ReceivedRatingsPage page;
  const _RatingList({required this.page});

  @override
  Widget build(BuildContext context) {
    final ratings = page.ratings;
    if (ratings.isEmpty) {
      // Empty state tetap di dalam ListView supaya RefreshIndicator bisa di-pull.
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _StatsHeader(stats: page.stats),
          const SizedBox(height: 32),
          const _EmptyRating(),
        ],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      itemCount: ratings.length + 1,
      separatorBuilder: (_, i) => i == 0
          ? const SizedBox(height: 12)
          : const SizedBox(height: 8),
      itemBuilder: (_, i) {
        if (i == 0) return _StatsHeader(stats: page.stats);
        return _RatingTile(rating: ratings[i - 1]);
      },
    );
  }
}

/// Kartu di atas list: rata-rata bintang + total review.
class _StatsHeader extends StatelessWidget {
  final RatingStats stats;
  const _StatsHeader({required this.stats});

  @override
  Widget build(BuildContext context) {
    final hasData = stats.total > 0;
    final avgLabel = hasData ? stats.avg.toStringAsFixed(1) : '–';
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Rata-rata bintang besar di kiri.
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  avgLabel,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: AppColors.goldDark,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 4),
                const Icon(Icons.star_rounded,
                    size: 14, color: AppColors.goldDark),
              ],
            ),
          ),
          const SizedBox(width: 14),
          // Bintang + count.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StarRow(value: stats.avg, size: 18),
                const SizedBox(height: 4),
                Text(
                  hasData
                      ? '${stats.total} penilaian dari mitra'
                      : 'Belum ada penilaian',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.slate600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu tile rating individu.
class _RatingTile extends StatelessWidget {
  final ReceivedRating rating;
  const _RatingTile({required this.rating});

  @override
  Widget build(BuildContext context) {
    final komen = rating.komentar?.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.navy.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.person_rounded,
                    color: AppColors.navy, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Backend belum kirim nama mitra → generic. Kalau ada
                    // kategori order, tampilkan sebagai konteks.
                    const Text(
                      'Mitra Zasha',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                    if (rating.kategori != null && rating.kategori!.isNotEmpty)
                      Text(
                        rating.kategori!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.slate600,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              _StarRow(value: rating.bintang.toDouble(), size: 14),
            ],
          ),
          if (komen != null && komen.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              komen,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.slate800,
                height: 1.5,
              ),
            ),
          ],
          if (rating.createdAt != null) ...[
            const SizedBox(height: 8),
            Text(
              _formatRelative(rating.createdAt!),
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.slate400,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 5 bintang dengan partial fill (kalau .5 isi setengah).
class _StarRow extends StatelessWidget {
  final double value;
  final double size;
  const _StarRow({required this.value, required this.size});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final pos = i + 1;
        final IconData icon;
        if (value >= pos) {
          icon = Icons.star_rounded;
        } else if (value >= pos - 0.5) {
          icon = Icons.star_half_rounded;
        } else {
          icon = Icons.star_border_rounded;
        }
        return Icon(icon, size: size, color: AppColors.gold);
      }),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const [
        SizedBox(height: 80),
        Center(
          child: Column(
            children: [
              CircularProgressIndicator(color: AppColors.navy),
              SizedBox(height: 14),
              Text(
                'Memuat rating…',
                style: TextStyle(fontSize: 13, color: AppColors.slate600),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.danger.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border:
                Border.all(color: AppColors.danger.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline,
                  color: AppColors.danger, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.slate800,
                    height: 1.4,
                  ),
                ),
              ),
              TextButton(
                onPressed: onRetry,
                child: const Text(
                  'Coba lagi',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyRating extends StatelessWidget {
  const _EmptyRating();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.star_outline_rounded,
                size: 40,
                color: AppColors.gold,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Belum ada rating',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Penilaian mitra terhadap kamu akan muncul di sini '
              'setelah order pertama selesai.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatRelative(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.isNegative || diff.inSeconds < 60) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays == 1) return 'Kemarin';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  final dd = dt.day.toString().padLeft(2, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  return '$dd/$mm/${dt.year}';
}
