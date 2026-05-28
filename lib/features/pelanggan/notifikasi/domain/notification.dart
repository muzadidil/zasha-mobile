/// Notifikasi pelanggan dari backend.
///
/// Shape item per spec backend Layer 1:
///   { id, type, title, body, icon, data, read, read_at, created_at }
///
/// - `type`: tag kategori (string) — UI map ke ikon visual.
/// - `data`: payload arbitrary (mis. order_uuid, deep link hint).
class NotifItem {
  final int id;
  final String type;
  final String? title;
  final String? body;
  final String? icon;
  final Map<String, dynamic>? data;
  final bool read;
  final DateTime? readAt;
  final DateTime createdAt;

  const NotifItem({
    required this.id,
    required this.type,
    this.title,
    this.body,
    this.icon,
    this.data,
    required this.read,
    this.readAt,
    required this.createdAt,
  });

  factory NotifItem.fromJson(Map<String, dynamic> json) {
    return NotifItem(
      id: (json['id'] as num).toInt(),
      type: (json['type'] ?? 'sistem') as String,
      title: json['title'] as String?,
      body: json['body'] as String?,
      icon: json['icon'] as String?,
      data: json['data'] is Map<String, dynamic>
          ? json['data'] as Map<String, dynamic>
          : null,
      read: (json['read'] ?? false) as bool,
      readAt: _parseDate(json['read_at']),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
    );
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }
}
