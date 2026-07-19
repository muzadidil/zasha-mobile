import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:go_router/go_router.dart';

import '../../theme/colors.dart';

/// Layar generik untuk render 1 file markdown dari assets (TOS, Privacy
/// Policy, FAQ, Tentang, Hubungi Kami, dll) — dibaca langsung dari
/// `assets/legal/*.md`, TIDAK ada network call / WebView, jadi bisa dibuka
/// offline dan tidak "lempar ke website".
class MarkdownViewScreen extends StatelessWidget {
  final String title;
  final String assetPath;

  const MarkdownViewScreen({
    super.key,
    required this.title,
    required this.assetPath,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: FutureBuilder<String>(
        future: rootBundle.loadString(assetPath),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.navy),
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return const Center(
              child: Text(
                'Gagal memuat konten. Coba lagi.',
                style: TextStyle(color: AppColors.slate600),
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
