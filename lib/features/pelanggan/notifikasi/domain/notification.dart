/// Notifikasi pelanggan dari backend.
///
/// Shape item per spec backend Layer 1:
///   { id, type, title, body, icon, data, read, read_at, created_at }
///
/// - `id`: UUID String (Laravel Notification default PK pakai UUID, BUKAN
///   integer). Empty string = parser gak nemu field — UI guard di handler.
/// - `type`: tag kategori (string) — UI map ke ikon visual.
/// - `data`: payload arbitrary (mis. order_uuid, deep link hint).
class NotifItem {
  final String id;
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
      // ID = UUID String (Laravel Notification PK). Fallback ke
      // beberapa nama field umum. Empty kalau backend gak kirim sama
      // sekali — UI guard di handler skip DELETE.
      id: _toStr(
              json['id'] ?? json['notification_id'] ?? json['_id']) ??
          '',
      type: _toStr(json['type']) ?? 'sistem',
      title: _toStr(json['title']),
      body: _toStr(json['body']),
      icon: _toStr(json['icon']),
      // Backend kadang kirim `data` sebagai JSON String (Laravel cast-array
      // gak konsisten kalau lewat queue). Tolerant ke Map atau abaikan.
      data: json['data'] is Map<String, dynamic>
          ? json['data'] as Map<String, dynamic>
          : null,
      read: _toBool(json['read'] ?? json['is_read']),
      readAt: _parseDate(json['read_at']),
      createdAt: _parseDate(json['created_at']) ?? DateTime.now(),
    );
  }

  // ── Tolerant casts ──────────────────────────────────────────────────
  // Backend Laravel sering kirim shape tidak konsisten:
  //   - id: UUID String (default Laravel Notifications)
  //   - read: bool, int (0/1 dari MySQL tinyint), atau String ('1'/'true')
  //   - title/body: kadang null, kadang non-String (mis. int casting bug)
  // Tanpa tolerant casts, satu item nyeleneh bikin SELURUH list throw
  // TypeError → UI tampil "Gagal memuat notifikasi" generic.

  static String? _toStr(dynamic v) {
    if (v == null) return null;
    if (v is String) return v;
    return v.toString();
  }

  static bool _toBool(dynamic v) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.toLowerCase();
      return s == '1' || s == 'true' || s == 'yes';
    }
    return false;
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }
}
