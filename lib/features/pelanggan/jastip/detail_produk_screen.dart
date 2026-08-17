import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/errors/user_friendly_error.dart';
import '../../../theme/colors.dart';
import 'domain/jastip_models.dart';
import 'state/jastip_beranda_notifier.dart';
import 'state/jastip_cart_notifier.dart';
import 'widgets/cart_app_bar_action.dart';
import 'widgets/ongkir_sash_badge.dart';

/// Detail produk jastip — foto besar, nama, harga, kategori, varian,
/// deskripsi, card toko (non-aktif sementara), CTA add-to-cart/beli langsung.
class DetailProdukScreen extends ConsumerWidget {
  final int produkId;
  const DetailProdukScreen({super.key, required this.produkId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(jastipProdukDetailProvider(produkId));
    return Scaffold(
      backgroundColor: AppColors.bgWash,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/jastip'),
        ),
        title: const Text(
          'Detail Produk',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 16,
          ),
        ),
        actions: const [
          CartAppBarAction(),
          SizedBox(width: 4),
        ],
      ),
      body: async.when(
        loading: () => const _DetailSkeleton(),
        error: (e, _) => _DetailError(
          message: e is ApiException ? e.message : userFriendlyError(e),
          onRetry: () => ref.invalidate(jastipProdukDetailProvider(produkId)),
        ),
        data: (p) => _DetailBody(produk: p),
      ),
    );
  }
}

class _DetailBody extends StatefulWidget {
  final JastipProduk produk;
  const _DetailBody({required this.produk});

  @override
  State<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends State<_DetailBody> {
  // Varian terpilih per grup — key = index grup di produk.varianGroups.
  // List kosong = belum ada pilihan di grup itu.
  final Map<int, List<JastipVarian>> _selected = {};

  JastipProduk get produk => widget.produk;

  void _toggleVarian(int groupIdx, JastipVarianGroup group, JastipVarian varian) {
    setState(() {
      final current = List<JastipVarian>.from(_selected[groupIdx] ?? const []);
      final exists = current.any((v) => v.id == varian.id);
      if (group.gantiHarga) {
        // Grup "ganti harga dasar" (mis. Ukuran) — pilih SATU, radio
        // behavior: centang varian lain otomatis mengganti pilihan.
        _selected[groupIdx] = exists ? [] : [varian];
        return;
      }
      // Grup "tambahan" (topping/bumbu dkk) — MULTI-SELECT bebas.
      // maksPilih SENGAJA diabaikan: kolom itu hardcode 1 dari app mitra
      // (tidak pernah ada UI-nya, lihat DOKUMENTASI_ZASHA.md 20 Juli) —
      // bukan batas yang pernah di-set mitra secara sadar. Dulu justru
      // bikin bug "cuma bisa pilih satu topping".
      if (exists) {
        current.removeWhere((v) => v.id == varian.id);
      } else {
        current.add(varian);
      }
      _selected[groupIdx] = current;
    });
  }

  /// Set sub-opsi terpilih untuk varian yang sudah dicentang di grup itu.
  void _setSubopsi(int groupIdx, JastipVarian varian, String? pilihan) {
    setState(() {
      final current = List<JastipVarian>.from(_selected[groupIdx] ?? const []);
      final idx = current.indexWhere((v) => v.id == varian.id);
      if (idx < 0) return;
      current[idx] = current[idx].withSubopsi(pilihan);
      _selected[groupIdx] = current;
    });
  }

  /// True kalau semua grup wajib sudah punya minimal 1 pilihan DAN semua
  /// varian tercentang yang punya sub-opsi sudah dipilih dropdown-nya.
  bool get isValid {
    for (var i = 0; i < produk.varianGroups.length; i++) {
      final group = produk.varianGroups[i];
      if (group.wajib && (_selected[i] ?? const []).isEmpty) return false;
    }
    for (final v in _selected.values.expand((l) => l)) {
      if (v.subopsi.isNotEmpty && v.subopsiTerpilih == null) return false;
    }
    return true;
  }

  /// Semua varian terpilih, flat (dipakai submit ke cart).
  List<JastipVarian> get selectedFlat =>
      _selected.values.expand((v) => v).toList(growable: false);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              OngkirSashBadge(
                label: produk.ongkirBadgeLabel,
                child: _HeroGallery(urls: produk.galeriFotos),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _KategoriBadge(kategori: produk.kategori),
                    const SizedBox(height: 10),
                    // Nama + tombol share sejajar. Share pakai share_plus →
                    // teks "{nama} — Rp {harga} di {toko}. Pesan via Zasha!".
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            produk.nama,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate800,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _ShareButton(produk: produk),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Harga: kalau ada promo → harga promo jadi utama (navy
                    // gede) + harga asli dicoret abu kecil di sampingnya.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _formatRp(produk.hargaFinal),
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: AppColors.navy,
                          ),
                        ),
                        if (produk.hasPromo) ...[
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              _formatRp(produk.harga),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppColors.slate400,
                                decoration: TextDecoration.lineThrough,
                                decorationColor: AppColors.slate400,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 8),
                        if (!produk.isTersedia)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Habis',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.danger,
                              ),
                            ),
                          ),
                        // Toko/warung asal produk sedang tutup — status
                        // EFEKTIF dari backend (warung kalau ada, fallback
                        // toko). docs/fitur/warung-per-produk.md
                        if (produk.toko?.sedangBuka == false)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.slate600.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Tutup',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.slate600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Stok tersedia (data sudah ada di model).
                    Text(
                      produk.stok > 0
                          ? 'Stok: ${produk.stok} tersedia'
                          : 'Stok habis',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: produk.stok > 0
                            ? AppColors.slate600
                            : AppColors.danger,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (produk.varianGroups.isNotEmpty) ...[
                      for (var i = 0; i < produk.varianGroups.length; i++)
                        _VarianGroupSection(
                          group: produk.varianGroups[i],
                          selected: _selected[i] ?? const [],
                          onToggle: (varian) =>
                              _toggleVarian(i, produk.varianGroups[i], varian),
                          onSubopsi: (varian, pilihan) =>
                              _setSubopsi(i, varian, pilihan),
                        ),
                      const SizedBox(height: 4),
                    ],
                    if (produk.spesifikasi.isNotEmpty) ...[
                      const Text(
                        'Spesifikasi',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate600,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final entry in produk.spesifikasi.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 130,
                                child: Text(
                                  entry.key,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.slate600,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  entry.value,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.slate800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 10),
                    ],
                    if (produk.deskripsi != null) ...[
                      const Text(
                        'Deskripsi',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate600,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        produk.deskripsi!,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: AppColors.slate800,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (produk.toko != null)
                      _TokoCard(toko: produk.toko!, warungId: produk.warungId),
                  ],
                ),
              ),
            ],
          ),
        ),
        _CtaBar(
          produk: produk,
          selectedVarians: selectedFlat,
          isValid: isValid,
        ),
      ],
    );
  }
}

/// Section 1 grup varian — RadioListTile (maksPilih=1) atau CheckboxListTile
/// (maksPilih>1, capped). Label "(wajib)" kalau group.wajib.
class _VarianGroupSection extends StatelessWidget {
  final JastipVarianGroup group;
  final List<JastipVarian> selected;
  final ValueChanged<JastipVarian> onToggle;
  // Callback pilih sub-opsi (varian, pilihan) — hanya relevan untuk varian
  // tercentang yang punya `subopsi`.
  final void Function(JastipVarian, String?) onSubopsi;

  const _VarianGroupSection({
    required this.group,
    required this.selected,
    required this.onToggle,
    required this.onSubopsi,
  });

  bool _isSelected(JastipVarian v) => selected.any((s) => s.id == v.id);

  JastipVarian? _selectedOf(JastipVarian v) {
    for (final s in selected) {
      if (s.id == v.id) return s;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                group.nama,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate600,
                  letterSpacing: 0.3,
                ),
              ),
              if (group.wajib) ...[
                const SizedBox(width: 6),
                const Text(
                  '(wajib)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
          // KESEPAKATAN UI VARIAN (final, jangan diubah tanpa perintah):
          // varian SELALU tampil sebagai CEKLIST — termasuk grup
          // single-select (radio behavior dijaga _toggleVarian: centang
          // item lain otomatis mengganti pilihan). Dropdown HANYA untuk
          // SUB-OPSI: muncul otomatis di bawah varian tercentang yang
          // punya sub-opsi. TIDAK ada dropdown per-grup varian.
          Container(
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final varian in group.varians) ...[
                    CheckboxListTile(
                      value: _isSelected(varian),
                      onChanged: (_) => onToggle(varian),
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: AppColors.navy,
                      title: _VarianLabel(varian: varian),
                    ),
                    // Dropdown sub-opsi — muncul hanya saat varian dicentang
                    // dan mitra set daftar sub-opsi (mis. "berapa sendok?").
                    if (_isSelected(varian) && varian.subopsi.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(48, 0, 16, 10),
                        child: _subopsiDropdown(varian),
                      ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Dropdown pilih sub-opsi untuk varian terpilih yang punya `subopsi`
  /// (mis. "berapa sendok?"). Dipakai DUA cabang render: grup dropdown
  /// (single-pilih) dan grup ceklist — supaya UI & behavior identik.
  Widget _subopsiDropdown(JastipVarian varian) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.bgWash,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.slate200),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButtonFormField<String>(
          // Key per varian: reset state internal field saat pindah pilihan
          // varian (tanpa ini nilai sub-opsi lama nyangkut di field baru).
          key: ValueKey('subopsi-${varian.id}'),
          initialValue: _selectedOf(varian)?.subopsiTerpilih,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded,
              size: 20, color: AppColors.slate600),
          hint: Text(
            'Pilih ${varian.nama.toLowerCase()}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.slate400,
            ),
          ),
          decoration: const InputDecoration(
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: 10),
          ),
          items: [
            for (final opsi in varian.subopsi)
              DropdownMenuItem(
                value: opsi.nama,
                child: Text(
                  // Tampilkan harga tambahan kalau ada,
                  // mis. "Extra cabe (+Rp5.000)"
                  opsi.harga > 0
                      ? '${opsi.nama} (+${_formatRp(opsi.harga.round())})'
                      : opsi.nama,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.slate800,
                  ),
                ),
              ),
          ],
          onChanged: (opsi) => onSubopsi(varian, opsi),
        ),
      ),
    );
  }
}

class _VarianLabel extends StatelessWidget {
  final JastipVarian varian;
  const _VarianLabel({required this.varian});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (varian.fotoUrl != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: CachedNetworkImage(
              imageUrl: varian.fotoUrl!,
              width: 28,
              height: 28,
              fit: BoxFit.cover,
              placeholder: (_, _) => const SizedBox(width: 28, height: 28),
              errorWidget: (_, _, _) => const SizedBox(width: 28, height: 28),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            varian.nama,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.slate800,
            ),
          ),
        ),
        if (varian.tambahHarga > 0)
          Text(
            '+${_formatRp(varian.tambahHarga.round())}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
      ],
    );
  }
}

/// Galeri hero produk. 0 foto → placeholder ikon (sama seperti dulu).
/// 1 foto → tampil statis (sama persis perilaku `_HeroImage` lama, TIDAK
/// ada PageView/indikator supaya tidak ada perubahan visual untuk produk
/// yang belum punya foto tambahan). 2+ foto → PageView slide + indikator
/// titik, gaya galeri e-commerce standar.
class _HeroGallery extends StatefulWidget {
  final List<String> urls;
  const _HeroGallery({required this.urls});

  @override
  State<_HeroGallery> createState() => _HeroGalleryState();
}

class _HeroGalleryState extends State<_HeroGallery> {
  final _pageController = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Widget _fallback() => Container(
        width: double.infinity,
        height: 260,
        color: AppColors.slate100,
        alignment: Alignment.center,
        child: const Icon(
          Icons.image_outlined,
          size: 64,
          color: AppColors.slate400,
        ),
      );

  Widget _image(BuildContext context, String url) {
    // Hero full-width: decode selebar layar × DPR, bukan full-res.
    final cacheW =
        (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context))
            .round();

    // Foto asli proporsi 4:3/1:1 dipaksa ke rasio pita hero (260px tinggi)
    // akan terpotong kalau pakai BoxFit.cover. Solusinya: layer 1 = foto
    // yang sama di-cover + blur untuk mengisi area kosong (gaya
    // Spotify/Shopee), layer 2 = foto asli utuh (contain) di atasnya.
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: CachedNetworkImage(
              imageUrl: url,
              width: double.infinity,
              height: 260,
              fit: BoxFit.cover,
              memCacheWidth: cacheW > 0 ? cacheW : null,
              placeholder: (_, _) => _fallback(),
              errorWidget: (_, _, _) => _fallback(),
            ),
          ),
          Container(color: Colors.black.withValues(alpha: 0.18)),
          Center(
            child: CachedNetworkImage(
              imageUrl: url,
              width: double.infinity,
              height: 260,
              fit: BoxFit.contain,
              memCacheWidth: cacheW > 0 ? cacheW : null,
              placeholder: (_, _) => const SizedBox.shrink(),
              errorWidget: (_, _, _) => _fallback(),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final urls = widget.urls;
    if (urls.isEmpty) return _fallback();
    if (urls.length == 1) {
      // WAJIB dibungkus tinggi eksplisit — widget ini duduk langsung di
      // dalam ListView (tinggi unbounded), sedangkan _image() isinya
      // Stack(fit: StackFit.expand) yang butuh constraint tinggi pasti.
      // Tanpa SizedBox ini, layout gagal total untuk produk 1-foto
      // (mayoritas produk) dan seluruh konten di bawah hero ikut kosong.
      return SizedBox(
        width: double.infinity,
        height: 260,
        child: _image(context, urls.first),
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 260,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: urls.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) => _image(context, urls[i]),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(urls.length, (i) {
                final active = i == _page;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _KategoriBadge extends StatelessWidget {
  final String kategori;
  const _KategoriBadge({required this.kategori});

  @override
  Widget build(BuildContext context) {
    final label = kategori.isEmpty
        ? 'Lainnya'
        : kategori[0].toUpperCase() + kategori.substring(1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: AppColors.goldDark,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _TokoCard extends StatelessWidget {
  final JastipToko toko;
  // Id warung (lokasi fisik) produk ini, kalau ada — case-6 bug lanjutan:
  // tap kartu produk harus ke DetailWarungScreen (bukan detail toko/mitra),
  // konsisten dengan baris warung di beranda. Null = produk belum
  // warung-aware, fallback ke rute toko lama.
  final int? warungId;
  const _TokoCard({required this.toko, this.warungId});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        // Push ke layar detail warung (lokasi fisik) kalau produk sudah
        // di-assign ke warung; fallback ke detail toko (mitra) lama kalau
        // belum warung-aware.
        onTap: () => context.push(
          warungId != null ? '/jastip/warung/$warungId' : '/jastip/toko/${toko.id}',
        ),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.slate200),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: toko.foto != null
                      ? CachedNetworkImage(
                          imageUrl: toko.foto!,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => _tokoIconBox(),
                          errorWidget: (_, _, _) => _tokoIconBox(),
                        )
                      : _tokoIconBox(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      toko.namaToko,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate800,
                      ),
                    ),
                    if (toko.alamat != null) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.place_outlined,
                              size: 12, color: AppColors.slate600),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              toko.alamat!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.slate600,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppColors.slate400),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tokoIconBox() => Container(
        color: AppColors.slate100,
        alignment: Alignment.center,
        child: const Icon(Icons.storefront_outlined,
            size: 22, color: AppColors.navy),
      );
}

class _CtaBar extends ConsumerStatefulWidget {
  final JastipProduk produk;
  final List<JastipVarian> selectedVarians;
  final bool isValid;
  const _CtaBar({
    required this.produk,
    required this.selectedVarians,
    required this.isValid,
  });

  @override
  ConsumerState<_CtaBar> createState() => _CtaBarState();
}

class _CtaBarState extends ConsumerState<_CtaBar> {
  // Qty dipilih di detail sebelum add. Min 1, max = stok. Flow add tetap
  // pakai cart.addItem(qty:) yg sudah ada — cuma teruskan jumlah terpilih.
  int _qty = 1;

  JastipProduk get produk => widget.produk;

  /// Coba tambah produk ke cart. Return `true` kalau berhasil masuk
  /// (langsung atau via dialog ganti toko). Return `false` kalau user
  /// batal dialog atau ada error. Caller pakai return value untuk decide
  /// apakah langsung navigate (Beli Langsung) atau cuma kasih SnackBar
  /// (Tambah ke Keranjang).
  ///
  /// `showSnack=true` → render SnackBar konfirm setelah sukses. `false` →
  /// silent (caller mau navigate, gak butuh feedback toast).
  Future<bool> _tryAddToCart(
    BuildContext context, {
    bool showSnack = true,
  }) async {
    if (!widget.isValid) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('Lengkapi dulu pilihan varian (termasuk sub-opsinya).'),
          behavior: SnackBarBehavior.floating,
        ));
      return false;
    }
    final cart = ref.read(jastipCartProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    try {
      cart.addItem(produk, qty: _qty, selectedVarians: widget.selectedVarians);
      if (showSnack) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text('"${produk.nama}" ditambahkan ke keranjang'),
            duration: const Duration(milliseconds: 1400),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return true;
    } on CrossTokoError catch (e) {
      if (!context.mounted) return false;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ganti toko?'),
          content: Text(
            'Keranjang kamu berisi produk dari "${e.tokoAktif.namaToko}". '
            'Tambah produk dari "${e.tokoBaru.namaToko}" akan mengganti '
            'isi keranjang.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              child: const Text('Ganti'),
            ),
          ],
        ),
      );
      if (ok != true) return false;
      cart.replaceWith(produk, qty: _qty, selectedVarians: widget.selectedVarians);
      if (showSnack) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text('Keranjang diganti ke ${e.tokoBaru.namaToko}'),
            duration: const Duration(milliseconds: 1400),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return true;
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Gagal: $e'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }
  }

  /// "Beli Langsung" — add ke cart (qty 1, sama logic dgn add biasa
  /// termasuk dialog cross-toko), lalu navigate ke /jastip/keranjang.
  /// Silent SnackBar — navigate ke keranjang sudah jadi feedback visual.
  Future<void> _beliLangsung(BuildContext context) async {
    final ok = await _tryAddToCart(context, showSnack: false);
    if (!ok || !context.mounted) return;
    context.push('/jastip/keranjang');
  }

  @override
  Widget build(BuildContext context) {
    // Disable kalau stok habis — backstop terhadap data refresh (badge
    // "Habis" sudah ada di header, ini guard tombolnya).
    final isHabis = produk.stok <= 0;
    // Toko/warung asal produk sedang tutup — status EFEKTIF dari backend
    // (warung kalau ada, fallback toko). docs/fitur/warung-per-produk.md
    final isTutup = produk.toko?.sedangBuka == false;
    final isUnavailable = isHabis || isTutup;
    // Disable kalau ada grup varian wajib yang belum dipilih.
    final canBuy = !isUnavailable && widget.isValid;
    // Clamp qty kalau stok berkurang via refresh (mis. dari 5 → 2).
    final maxQty = produk.stok;
    if (_qty > maxQty && maxQty > 0) _qty = maxQty;
    // Total realtime = (harga produk + tambah_harga varian terpilih) × qty.
    final tambahHargaVarian = widget.selectedVarians
        .fold<double>(0, (sum, v) => sum + v.tambahHargaTotal);
    final totalHarga =
        ((produk.hargaFinal + tambahHargaVarian) * _qty).round();
    return Container(
      padding: EdgeInsets.fromLTRB(
        16, 12, 16, 12 + MediaQuery.of(context).viewPadding.bottom,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Qty selector — hanya saat stok ada. Pola sama dgn stepper cart.
          if (!isUnavailable)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  const Text(
                    'Jumlah',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate800,
                    ),
                  ),
                  const Spacer(),
                  _QtyStepper(
                    qty: _qty,
                    maxQty: maxQty,
                    onDec: _qty > 1
                        ? () => setState(() => _qty--)
                        : null,
                    onInc: _qty < maxQty
                        ? () => setState(() => _qty++)
                        : null,
                  ),
                ],
              ),
            ),
          if (!isUnavailable)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.slate600,
                    ),
                  ),
                  Text(
                    _formatRp(totalHarga),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
          // "Tambah ke Keranjang" — secondary action (outlined navy).
          // Flex 10 vs flex 14 di primary → 10:14 ratio supaya "Beli
          // Langsung" sedikit dominan tapi keduanya readable.
          Expanded(
            flex: 10,
            child: OutlinedButton.icon(
              onPressed:
                  canBuy ? () => _tryAddToCart(context) : null,
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
              label: const Text(
                'Keranjang',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.navy,
                side: BorderSide(
                  color: canBuy ? AppColors.navy : AppColors.slate200,
                  width: 1.5,
                ),
                disabledForegroundColor: AppColors.slate400,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // "Beli Langsung" — primary action (filled gold). Flex 1.4 supaya
          // sedikit lebih lebar dari secondary — sinyal hierarki.
          Expanded(
            flex: 14,
            child: ElevatedButton.icon(
              onPressed:
                  canBuy ? () => _beliLangsung(context) : null,
              icon: const Icon(Icons.flash_on_rounded, size: 18),
              label: Text(
                isHabis
                    ? 'Stok Habis'
                    : (isTutup ? 'Toko Tutup' : 'Beli Langsung'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navyDark,
                disabledBackgroundColor: AppColors.slate200,
                disabledForegroundColor: AppColors.slate600,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tombol share di header — share_plus share teks + link produk.
///
/// Link `https://zasha.online/jastip/produk/{id}` sengaja SAMA PERSIS
/// dengan path route in-app `/jastip/produk/:id` (app_router.dart) — dipakai
/// dobel: (1) Android App Link, klik → langsung buka app (lihat intent-filter
/// autoVerify di AndroidManifest.xml + DeepLinkService); (2) OG meta tag di
/// halaman itu (backend `ProdukShareController`) bikin WhatsApp/Telegram
/// render preview gambar+judul, bukan cuma teks polos.
class _ShareButton extends StatelessWidget {
  final JastipProduk produk;
  const _ShareButton({required this.produk});

  void _share() {
    final namaToko = produk.toko?.namaToko ?? 'Zasha';
    final link = 'https://zasha.online/jastip/produk/${produk.id}';
    final teks =
        '${produk.nama} — ${_formatRp(produk.hargaFinal)} di $namaToko. '
        'Pesan via Zasha!\n$link';
    Share.share(teks);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.navy.withValues(alpha: 0.06),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: _share,
        customBorder: const CircleBorder(),
        child: const Padding(
          padding: EdgeInsets.all(8),
          child: Icon(Icons.share_outlined, size: 20, color: AppColors.navy),
        ),
      ),
    );
  }
}

/// Stepper qty [-] n [+] — pola sama dgn _QtyStepper di cart screen.
/// Tombol disable (onTap null) saat di batas min/max.
class _QtyStepper extends StatelessWidget {
  final int qty;
  final int maxQty;
  final VoidCallback? onDec;
  final VoidCallback? onInc;
  const _QtyStepper({
    required this.qty,
    required this.maxQty,
    required this.onDec,
    required this.onInc,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _QtyBtn(icon: Icons.remove_rounded, onTap: onDec),
          Container(
            constraints: const BoxConstraints(minWidth: 36),
            alignment: Alignment.center,
            child: Text(
              '$qty',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.slate800,
              ),
            ),
          ),
          _QtyBtn(icon: Icons.add_rounded, onTap: onInc),
        ],
      ),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _QtyBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: enabled ? AppColors.navy : AppColors.slate100,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            icon,
            size: 18,
            color: enabled ? Colors.white : AppColors.slate400,
          ),
        ),
      ),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(height: 260, color: AppColors.slate100),
        const SizedBox(height: 16),
        for (final h in const [14.0, 20.0, 16.0, 100.0])
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Container(
              height: h,
              decoration: BoxDecoration(
                color: AppColors.slate100,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
      ],
    );
  }
}

class _DetailError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _DetailError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                color: AppColors.danger, size: 48),
            const SizedBox(height: 14),
            const Text(
              'Gagal memuat produk',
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
