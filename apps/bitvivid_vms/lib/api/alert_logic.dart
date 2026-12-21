import 'models.dart';

/// One detection row from `/api/notifications/`.
NotifItem notifFromJson(Map<String, dynamic> m) {
  final id = _id(m);
  final title = (m['title'] ?? m['message'] ?? m['event'] ?? 'Alert').toString();
  final body = (m['body'] ?? m['description'] ?? m['message'] ?? '').toString();
  final camera = _camera(m, title, body);
  final time = (m['created_at'] ??
          m['createdAt'] ??
          m['time'] ??
          m['timestamp'] ??
          '')
      .toString();
  final read = m['is_read'] == true ||
      m['isRead'] == true ||
      m['read'] == true ||
      m['unread'] == false;
  return NotifItem(
    id: id,
    title: title,
    body: body == title ? camera : body,
    time: time,
    cameraName: camera,
    eventType: eventTypeOf(title, camera),
    unread: !read,
    siteName: (m['siteName'] ?? m['site_name'] ?? '').toString(),
  );
}

String eventTypeOf(String title, String camera) {
  var t = title.trim();
  if (camera.isNotEmpty) {
    t = t.replaceAll(RegExp(RegExp.escape(camera), caseSensitive: false), '');
  }
  t = t.replaceAll('·', ' ').replaceAll('|', ' ');
  t = t.replaceAll(RegExp(r'\d{1,2}:\d{2}(:\d{2})?'), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) t = title.trim();
  return t;
}

/// Same camera + same event type (motion, video loss, …) collapse together.
String eventGroupKey(NotifItem n) {
  final cam = n.cameraName.trim().toLowerCase();
  final event = (n.eventType.isNotEmpty ? n.eventType : eventTypeOf(n.title, n.cameraName))
      .trim()
      .toLowerCase();
  final site = n.siteName.trim().toLowerCase();
  return '$site|$cam|$event';
}

List<AlertGroup> groupAlerts(Iterable<NotifItem> items) {
  final order = <String>[];
  final map = <String, AlertGroup>{};
  for (final n in items) {
    final key = eventGroupKey(n);
    final existing = map[key];
    if (existing == null) {
      order.add(key);
      map[key] = AlertGroup(
        key: key,
        title: n.eventType.isNotEmpty ? n.eventType : n.title,
        camera: n.cameraName,
        body: n.body,
        time: n.time,
        count: 1,
        unread: n.unread,
        ids: [n.id],
        siteName: n.siteName,
        category: n.category,
      );
    } else {
      existing.count++;
      if (n.unread) existing.unread = true;
      if (n.id.isNotEmpty) existing.ids.add(n.id);
      if (n.body.isNotEmpty) existing.body = n.body;
      if (n.time.isNotEmpty) existing.time = n.time;
    }
  }
  return [for (final k in order) map[k]!];
}

class AlertGroup {
  AlertGroup({
    required this.key,
    required this.title,
    required this.camera,
    required this.body,
    required this.time,
    required this.count,
    required this.unread,
    required this.ids,
    this.siteName = '',
    this.category = 'camera',
  });

  final String key;
  String title;
  String camera;
  String body;
  String time;
  int count;
  bool unread;
  final List<String> ids;
  String siteName;
  String category;

  bool get isSite => category == 'site';

  String get headline {
    final t = title.trim();
    return t.isEmpty ? 'Alert' : t;
  }

  String get subtitle {
    final parts = <String>[
      if (camera.trim().isNotEmpty) camera.trim(),
      if (siteName.trim().isNotEmpty) siteName.trim(),
    ];
    return parts.join(' · ');
  }
}

String _id(Map<String, dynamic> m) {
  final raw = m['id'] ?? m['uuid'] ?? m['pk'] ?? m['notification_id'] ?? m['notificationId'];
  if (raw is num) return raw.toInt().toString();
  if (raw is String) {
    final t = raw.trim();
    if (t.isNotEmpty && t != 'null') return t;
  }
  return '';
}

String _camera(Map<String, dynamic> m, String title, String body) {
  final direct = m['camera_name'] ??
      m['cameraName'] ??
      m['camera'] ??
      (m['payload'] is Map ? (m['payload'] as Map)['camera_name'] : null);
  if (direct is String && direct.trim().isNotEmpty) return direct.trim();
  if (direct is Map) {
    final n = direct['name'] ?? direct['cameraName'] ?? direct['camera_name'];
    if (n != null && n.toString().trim().isNotEmpty) return n.toString().trim();
  }
  final dot = title.split('·');
  if (dot.length > 1 && dot.last.trim().isNotEmpty) return dot.last.trim();
  return '';
}
