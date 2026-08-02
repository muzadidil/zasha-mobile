import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/errors/api_exception.dart';
import '../../../shared/widgets/screen_header.dart';
import '../../../theme/colors.dart';
import 'categories.dart';
import 'data/kategori_repository.dart';
import 'domain/kategori.dart';

class CategoryPickerScreen extends ConsumerStatefulWidget {
  const CategoryPickerScreen({super.key});

  @override
  ConsumerState<CategoryPickerScreen> createState() =>
      _CategoryPickerScreenState();
}

class _CategoryPickerScreenState extends ConsumerState<CategoryPickerScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Kategori> _filter(List<Kategori> all) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((c) {
      return c.nama.toLowerCase().contains(q) ||
          c.slug.toLowerCase().contains(q);
    }).toList(growable: false);
  }

  void _pick(Kategori c) {
    context.go('/form?kategori=${c.slug}');
  }

  @override
  Widget build(BuildContext context) {
    final asyncList = ref.watch(kategoriListProvider);
    final totalCount = asyncList.maybeWhen(
      data: (list) => list.length,
      orElse: () => 0,
    );
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      body: Column(
        children: [
          ScreenHeader(
            title: 'Pilih Kategori',
            subtitle: totalCount > 0
                ? '$totalCount kategori jasa tersedia'
                : 'Memuat daftar kategori…',
            showBack: true,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.slate800,
                ),
                decoration: InputDecoration(
                  hintText: 'Cari kategori (mis. pindahan, tukang)',
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    color: AppColors.slate400,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: AppColors.slate400,
                    size: 20,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(
                            Icons.close,
                            color: AppColors.slate400,
                            size: 18,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        ),
                  border: InputBorder.none,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                ),
              ),
            ),
          ),
          Expanded(
            child: asyncList.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.navy),
              ),
              error: (e, _) => _ApiError(
                message: e is ApiException
                    ? e.message
                    : 'Gagal memuat daftar kategori.',
                onRetry: () => ref.invalidate(kategoriListProvider),
              ),
              data: (all) {
                final list = _filter(all);
                if (list.isEmpty) {
                  return _EmptyState(query: _query);
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(left: 6, top: 6, bottom: 10),
                      child: Text(
                        'POPULER',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate600,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: 3,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.92,
                      children: [
                        for (int i = 0; i < list.length; i++)
                          _CategoryTile(
                            category: list[i],
                            tintNavy: i.isEven,
                            onTap: () => _pick(list[i]),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.tips_and_updates_outlined,
                            color: AppColors.goldDark,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Tidak ketemu kategori yang pas? Pilih "Lainnya" — tulis kebutuhanmu di deskripsi, Zasha tetap bisa ambil.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.slate800,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final Kategori category;
  final bool tintNavy;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.category,
    required this.tintNavy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tint = tintNavy ? AppColors.navy : AppColors.gold;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tint.withValues(alpha: 0.18)),
            color: tint.withValues(alpha: 0.04),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              KategoriIconWidget(kategori: category, size: 30, color: AppColors.navy),
              const SizedBox(height: 6),
              Text(
                category.nama,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate800,
                  height: 1.2,
                ),
              ),
              // Counter mitra+order — selaras dgn _CategoryTile beranda.
              // Hide kalau dua-duanya 0 (kategori baru tanpa data).
              if (category.mitraCount > 0 || category.orderCount > 0) ...[
                const SizedBox(height: 2),
                Text(
                  '${_formatCompact(category.mitraCount)} mitra · ${_formatCompact(category.orderCount)} order',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: AppColors.slate800.withValues(alpha: 0.45),
                    height: 1.2,
                  ),
                ),
              ],
              // Harga minimum — hide kalau 0/null (sama pattern dgn beranda).
              if (category.hargaMinimum > 0) ...[
                const SizedBox(height: 2),
                Text(
                  'Mulai ${_formatRp(category.hargaMinimum)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.slate600,
                    height: 1.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _formatRp(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return 'Rp ${buf.toString()}';
}

/// Compact counter (mitra/order) — selaras dgn home_screen._formatCompact.
/// Spec sama: <1k literal, <10k "X,Yk" (1 desimal kalau perlu), >=10k "XXk".
String _formatCompact(int n) {
  if (n < 1000) return n.toString();
  if (n < 10000) {
    final whole = n ~/ 1000;
    final tenths = (n % 1000) ~/ 100;
    return tenths == 0 ? '${whole}k' : '$whole,${tenths}k';
  }
  return '${n ~/ 1000}k';
}

class _ApiError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ApiError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded,
                color: AppColors.danger, size: 48),
            const SizedBox(height: 14),
            const Text(
              'Gagal memuat',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Coba lagi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String query;

  const _EmptyState({required this.query});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🔍', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 14),
            const Text(
              'Tidak ada kategori cocok',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Kata kunci "$query" tidak ketemu. Coba pilih kategori "Lainnya" — tulis detail di deskripsi.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.slate600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: () => context.go('/form?kategori=lainnya'),
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: const Text('Posting "Lainnya"'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
