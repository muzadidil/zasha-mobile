/// Satu slide banner carousel beranda. Bentuk match `BannerApiController`
/// backend (GET /v1/banners): { id, gambar_url, target_route }.
///
/// [targetRoute] null = banner cuma informasi (tap tidak melakukan apa-apa).
/// Non-null = path go_router, mis. "/jastip" atau "/category-picker".
class Banner {
  final int id;
  final String gambarUrl;
  final String? targetRoute;

  const Banner({
    required this.id,
    required this.gambarUrl,
    this.targetRoute,
  });

  factory Banner.fromJson(Map<String, dynamic> json) {
    return Banner(
      id: (json['id'] as num?)?.toInt() ?? 0,
      gambarUrl: (json['gambar_url'] ?? '') as String,
      targetRoute: json['target_route'] as String?,
    );
  }
}
