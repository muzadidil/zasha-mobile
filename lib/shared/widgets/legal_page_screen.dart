import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../core/api/api_client.dart';
import '../../theme/colors.dart';

/// Layar generik untuk render 1 halaman legal dari backend (TOS, Privacy
/// Policy, FAQ, Tentang, Hubungi Kami) — fetch `GET /v1/legal/{slug}`
/// (public, no-auth), dikelola admin via Filament tanpa perlu rebuild APK.
/// Menggantikan `MarkdownViewScreen` lama yang baca dari `assets/legal/*.md`
/// (konten statis, cuma bisa update via rebuild).
class LegalPageScreen extends StatefulWidget {
  final String slug;
  final String title;

  const LegalPageScreen({super.key, required this.slug, required this.title});

  @override
  State<LegalPageScreen> createState() => _LegalPageScreenState();
}

class _LegalPageScreenState extends State<LegalPageScreen> {
  late Future<String> _kontenFuture;

  @override
  void initState() {
    super.initState();
    _kontenFuture = _fetch();
  }

  Future<String> _fetch() async {
    final dio = ApiClient.createDio();
    final res = await dio.get('/v1/legal/${widget.slug}');
    final data = res.data;
    if (data is Map && data['konten'] is String) {
      return data['konten'] as String;
    }
    throw Exception('Format respons tidak dikenali.');
  }

  void _retry() {
    setState(() => _kontenFuture = _fetch());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        title: Text(widget.title, style: const TextStyle(color: Colors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: FutureBuilder<String>(
        future: _kontenFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.navy),
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, color: AppColors.slate400, size: 40),
                    const SizedBox(height: 12),
                    const Text(
                      'Gagal memuat konten. Cek koneksi internet kamu.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.slate600),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _retry,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            );
          }
          return Markdown(
            data: snapshot.data!,
            padding: const EdgeInsets.all(20),
            styleSheet: MarkdownStyleSheet(
              h1: const TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
                fontSize: 22,
              ),
              h2: const TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
              h3: const TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
              p: const TextStyle(
                color: AppColors.slate800,
                fontSize: 13.5,
                height: 1.6,
              ),
              strong: const TextStyle(fontWeight: FontWeight.w800),
              listBullet: const TextStyle(color: AppColors.navy),
              a: const TextStyle(
                color: AppColors.gold,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.underline,
              ),
              blockquoteDecoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(8),
              ),
              horizontalRuleDecoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.slate200, width: 1),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
