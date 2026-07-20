import 'package:flutter/material.dart';

import '../../theme/colors.dart';

/// 1 rilis di daftar changelog.
class ChangelogEntry {
  final String versi;
  final String tanggal;
  final List<String> poin;

  const ChangelogEntry({required this.versi, required this.tanggal, required this.poin});
}

/// Hardcode untuk sekarang — isi manual tiap rilis. Bisa dibuat dinamis
/// (fetch dari backend) di sesi terpisah kalau perlu.
const List<ChangelogEntry> kChangelogPelanggan = [
  ChangelogEntry(
    versi: '1.0.0',
    tanggal: '20 Juli 2026',
    poin: [
      'Rilis awal Zasha untuk pelanggan.',
    ],
  ),
];

/// Layar "Riwayat Perubahan" — daftar changelog gaya update Mobile Legends
/// (versi + tanggal + list poin, teks kecil-kecil). Dibuka dari tap versi
/// app di menu Akun.
class ChangelogScreen extends StatelessWidget {
  final List<ChangelogEntry> entries;

  const ChangelogScreen({super.key, required this.entries});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        title: const Text('Riwayat Perubahan', style: TextStyle(color: Colors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: entries.isEmpty
          ? const Center(
              child: Text(
                'Belum ada riwayat perubahan.',
                style: TextStyle(color: AppColors.slate600),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(20),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const Divider(height: 28, color: AppColors.slate200),
              itemBuilder: (context, i) => _EntryTile(entry: entries[i]),
            ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  final ChangelogEntry entry;
  const _EntryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              'v${entry.versi}',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              entry.tanggal,
              style: const TextStyle(fontSize: 11, color: AppColors.slate400),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final p in entry.poin)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 5),
                  child: Icon(Icons.circle, size: 4, color: AppColors.gold),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    p,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.slate600,
                      height: 1.5,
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
