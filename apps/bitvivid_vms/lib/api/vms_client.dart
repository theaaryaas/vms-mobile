import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../playback/playback_logic.dart';
import 'alert_logic.dart';
import 'models.dart';

const reportDownloadTimeout = Duration(seconds: 120);

class InsecureHttp {
  static HttpClient rawClient({Duration connectionTimeout = const Duration(seconds: 15)}) {
    final inner = HttpClient();
    inner.badCertificateCallback = (X509Certificate cert, String host, int port) => true;
    inner.userAgent = 'Mozilla/5.0 BitVividVMS-Flutter/0.1';
    inner.connectionTimeout = connectionTimeout;
    return inner;
  }

  static http.Client client() {
    return IOClient(rawClient());
  }
}

class VmsClient {
  VmsClient({
    required this.apiBase,
    required this.keycloakUrl,
    required this.realm,
    required this.clientId,
    this.clientSecret,
  });

  final String apiBase;
  final String keycloakUrl;
  final String realm;
  final String clientId;
  final String? clientSecret;
  final http.Client _http = InsecureHttp.client();
  HttpClient? _fileClient;
  HttpClientRequest? _fileRequest;
  bool _fileCancelled = false;

  String? accessToken;
  String? refreshToken;
  DateTime? expiresAt;
  String username = '';
  VoidCallback? onSessionChanged;

  String get _base => apiBase.replaceAll(RegExp(r'/$'), '');
  String get _tokenUrl =>
      '${keycloakUrl.replaceAll(RegExp(r'/+$'), '')}/realms/$realm/protocol/openid-connect/token';

  Map<String, String> get _auth => {
        'Authorization': 'Bearer ${accessToken ?? ''}',
        'Accept': 'application/json, text/plain, */*',
      };

  void restoreSession({
    required String user,
    String? access,
    String? refresh,
    int expiresAtMs = 0,
  }) {
    username = user;
    accessToken = (access == null || access.isEmpty) ? null : access;
    refreshToken = (refresh == null || refresh.isEmpty) ? null : refresh;
    expiresAt = expiresAtMs > 0 ? DateTime.fromMillisecondsSinceEpoch(expiresAtMs) : null;
  }

  bool get hasRefresh => refreshToken != null && refreshToken!.isNotEmpty;

  Future<void> ensureFresh() async {
    final stillGood = accessToken != null &&
        expiresAt != null &&
        DateTime.now().add(const Duration(seconds: 45)).isBefore(expiresAt!);
    if (stillGood) return;
    if (hasRefresh) {
      await refresh();
      return;
    }
    throw Exception('session expired');
  }

  Future<void> probeConfig() async {
    final r = await _http.get(Uri.parse('$_base/api/config/'));
    if (r.statusCode >= 400) {
      throw Exception('config ${r.statusCode}: ${r.body}');
    }
  }

  Future<Map<String, dynamic>> bootstrap() async {
    final r = await _http.get(Uri.parse('$_base/api/config/'));
    if (r.statusCode >= 400) throw Exception('Could not probe API: ${r.statusCode}');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  Future<void> login(String user, String password) async {
    username = user;
    final body = <String, String>{
      'grant_type': 'password',
      'client_id': clientId,
      'username': user,
      'password': password,
      'scope': 'openid',
    };
    _maybeSecret(body);
    await _token(body);
  }

  Future<void> refresh() async {
    final rt = refreshToken;
    if (rt == null || rt.isEmpty) throw Exception('missing refresh token');
    final body = <String, String>{
      'grant_type': 'refresh_token',
      'client_id': clientId,
      'refresh_token': rt,
      'scope': 'openid',
    };
    _maybeSecret(body);
    await _token(body);
  }

  void _maybeSecret(Map<String, String> body) {
    if (clientSecret != null && clientSecret!.isNotEmpty && clientId != 'vmsfe') {
      body['client_secret'] = clientSecret!;
    }
  }

  Future<void> _token(Map<String, String> body) async {
    final r = await _http.post(
      Uri.parse(_tokenUrl),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: body,
    );
    final map = jsonDecode(r.body) as Map<String, dynamic>;
    if (map['error'] != null) {
      throw Exception('${map['error']}: ${map['error_description'] ?? ''}');
    }
    if (r.statusCode >= 400) throw Exception('token endpoint ${r.statusCode}');
    accessToken = map['access_token'] as String?;
    if (map['refresh_token'] is String && (map['refresh_token'] as String).isNotEmpty) {
      refreshToken = map['refresh_token'] as String;
    }
    final exp = (map['expires_in'] as num?)?.toInt() ?? 300;
    expiresAt = DateTime.now().add(Duration(seconds: exp));
    if (accessToken == null) throw Exception('missing token');
    onSessionChanged?.call();
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final parsed = Uri.parse('$_base$path');
    if (query == null || query.isEmpty) return parsed;
    return parsed.replace(
      queryParameters: {
        ...parsed.queryParameters,
        for (final e in query.entries)
          if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
      },
    );
  }

  String _filenameOf(http.Response r, String fallback) {
    final raw = r.headers['content-disposition'] ?? '';
    final star = RegExp(r"filename\*=(?:UTF-8'')?([^;]+)", caseSensitive: false).firstMatch(raw);
    if (star != null) {
      return Uri.decodeFull(star.group(1)!.trim().replaceAll('"', ''));
    }
    final named = RegExp(r'filename="?([^";]+)"?', caseSensitive: false).firstMatch(raw);
    if (named != null) return named.group(1)!.trim();
    return fallback;
  }

  Future<dynamic> _get(String path, {Map<String, String>? query}) async {
    await ensureFresh();
    final uri = _uri(path, query);
    var r = await _http.get(uri, headers: _auth);
    if (r.statusCode == 401 && hasRefresh) {
      await refresh();
      r = await _http.get(uri, headers: _auth);
    }
    if (r.statusCode >= 400) {
      final body = r.body;
      final clip = body.substring(0, body.length.clamp(0, 180));
      throw Exception('api ${r.statusCode}: $clip');
    }
    if (r.body.isEmpty) return null;
    return jsonDecode(r.body);
  }

  Future<FileDownload> getBytes(String path, {Map<String, String>? query, String fallbackName = 'download'}) async {
    await ensureFresh();
    final uri = _uri(path, query);
    var r = await _http.get(uri, headers: {..._auth, 'Accept': '*/*'});
    if (r.statusCode == 401 && hasRefresh) {
      await refresh();
      r = await _http.get(uri, headers: {..._auth, 'Accept': '*/*'});
    }
    if (r.statusCode >= 400) {
      final clip = r.body.substring(0, r.body.length.clamp(0, 180));
      throw Exception('api ${r.statusCode}: $clip');
    }
    return FileDownload(bytes: r.bodyBytes, filename: _filenameOf(r, fallbackName));
  }

  void cancelDownloadToFile() {
    _fileCancelled = true;
    try {
      _fileRequest?.abort();
    } catch (_) {}
    try {
      _fileClient?.close(force: true);
    } catch (_) {}
    _fileRequest = null;
    _fileClient = null;
  }

  Future<int> downloadToFile(
    String path, {
    Map<String, String>? query,
    required File dest,
    Duration timeout = reportDownloadTimeout,
  }) async {
    await ensureFresh();
    _fileCancelled = false;
    final work = _downloadToFileOnce(path, query: query, dest: dest);
    try {
      return await work.timeout(timeout);
    } on TimeoutException {
      cancelDownloadToFile();
      unawaited(work.then<int>((v) => v, onError: (_) => 0));
      try {
        if (await dest.exists()) await dest.delete();
      } catch (_) {}
      throw Exception('timed out');
    } catch (e) {
      try {
        if (await dest.exists()) await dest.delete();
      } catch (_) {}
      if (_fileCancelled) throw Exception('Download cancelled.');
      rethrow;
    } finally {
      _fileRequest = null;
      try {
        _fileClient?.close(force: true);
      } catch (_) {}
      _fileClient = null;
    }
  }

  Future<int> _downloadToFileOnce(
    String path, {
    Map<String, String>? query,
    required File dest,
  }) async {
    final client = InsecureHttp.rawClient();
    _fileClient = client;
    Future<HttpClientResponse> open() async {
      final req = await client.getUrl(_uri(path, query));
      _fileRequest = req;
      _auth.forEach((k, v) => req.headers.set(k, v));
      req.headers.set(HttpHeaders.acceptHeader, '*/*');
      if (_fileCancelled) {
        req.abort();
        throw Exception('Download cancelled.');
      }
      return req.close();
    }

    var resp = await open();
    if (resp.statusCode == 401 && hasRefresh) {
      await refresh();
      resp = await open();
    }
    if (resp.statusCode >= 400) {
      final body = await resp.transform(utf8.decoder).join();
      final clip = body.substring(0, body.length.clamp(0, 180));
      throw Exception('api ${resp.statusCode}: $clip');
    }
    await dest.parent.create(recursive: true);
    final sink = dest.openWrite();
    var n = 0;
    try {
      await for (final chunk in resp) {
        if (_fileCancelled) throw Exception('Download cancelled.');
        n += chunk.length;
        sink.add(chunk);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (n == 0) throw Exception('empty report');
    return n;
  }

  Future<void> delete(String path, {Map<String, String>? query}) async {
    await ensureFresh();
    final uri = _uri(path, query);
    var r = await _http.delete(uri, headers: _auth);
    if (r.statusCode == 401 && hasRefresh) {
      await refresh();
      r = await _http.delete(uri, headers: _auth);
    }
    if (r.statusCode >= 400) {
      throw Exception('api ${r.statusCode}');
    }
  }

  Future<dynamic> _post(String path, Map<String, dynamic> body) async {
    await ensureFresh();
    var r = await _http.post(
      Uri.parse('$_base$path'),
      headers: {..._auth, 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    if (r.statusCode == 401 && hasRefresh) {
      await refresh();
      r = await _http.post(
        Uri.parse('$_base$path'),
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
    }
    if (r.statusCode >= 400) {
      throw Exception('api ${r.statusCode}');
    }
    if (r.body.isEmpty) return null;
    return jsonDecode(r.body);
  }

  Future<List<BookmarkItem>> fetchBookmarks(String username) async {
    try {
      final v = await _get('/api/bookmarks/?username=${Uri.encodeQueryComponent(username)}');
      return _extractList(v).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        DateTime at = DateTime.now();
        final raw = m['timestamp'] ?? m['time'] ?? m['created_at'] ?? m['createdAt'] ?? m['start'] ?? m['start_time'];
        if (raw is num) {
          at = DateTime.fromMillisecondsSinceEpoch(raw > 1e12 ? raw.toInt() : raw.toInt() * 1000);
        } else if (raw is String) {
          at = DateTime.tryParse(raw) ?? at;
        }
        int? id;
        final cid = m['camera'] ?? m['camera_id'] ?? m['cameraId'];
        if (cid is num) id = cid.toInt();
        if (cid is Map) id = (cid['id'] as num?)?.toInt();
        return BookmarkItem(
          cameraName: (m['cameraName'] ?? m['camera_name'] ?? m['name'] ?? '').toString(),
          at: at,
          note: (m['note'] ?? m['comment'] ?? '').toString(),
          cameraId: id,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> createBookmark({
    required String username,
    required Camera camera,
    required DateTime at,
  }) async {
    await _post('/api/bookmarks/', {
      'username': username,
      'cameraName': camera.name,
      'camera': camera.id,
      'timestamp': at.toUtc().toIso8601String(),
      'start': at.millisecondsSinceEpoch ~/ 1000,
      'end': (at.millisecondsSinceEpoch ~/ 1000) + 5,
    });
  }

  Future<int> downloadCameraActivityToFile({
    required String cameraName,
    required String date,
    required String fileType,
    required File dest,
  }) {
    return downloadToFile(
      '/api/camera/download-camera-activity/',
      query: {'camera_name': cameraName, 'date': date, 'file_type': fileType},
      dest: dest,
    );
  }

  Future<int> downloadCameraReportToFile({
    required String fileType,
    required File dest,
    String reportType = '',
    String columns = '',
  }) {
    return downloadToFile(
      '/api/camera/download-camera-report/',
      query: {
        'file_type': fileType,
        if (reportType.trim().isNotEmpty) 'report_type': reportType,
        if (columns.trim().isNotEmpty) 'columns': columns,
      },
      dest: dest,
    );
  }

  String _mapStr(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v == null) continue;
      if (v is Map) {
        final nested = _mapStr(Map<String, dynamic>.from(v), const ['name', 'filename', 'file_name', 'title', 'path', 'id']);
        if (nested.isNotEmpty) return nested;
        continue;
      }
      final s = v.toString().trim();
      if (s.isNotEmpty && s != 'null') return s;
    }
    return '';
  }

  String _kindFromName(String name) {
    final n = name.toLowerCase();
    if (n.contains('activity')) return 'activity';
    if (n.contains('report')) return 'report';
    return '';
  }

  Future<List<CameraReportExport>> listCameraReportExports({String kind = ''}) async {
    final v = await _get('/api/camera/report-exports/', query: {if (kind.trim().isNotEmpty) 'kind': kind});
    return _extractList(v).map((e) {
      if (e is! Map) {
        final name = e.toString();
        return CameraReportExport(id: name, name: name, kind: _kindFromName(name));
      }
      final m = Map<String, dynamic>.from(e);
      final id = _mapStr(m, const ['id', 'pk', 'export_id', 'uuid', 'file_id']);
      final name = _mapStr(m, const ['name', 'filename', 'file_name', 'file', 'title', 'path']);
      var k = _mapStr(m, const ['kind', 'type', 'report_type', 'export_type', 'category']);
      if (k.isEmpty) k = _kindFromName(name);
      final created = _mapStr(m, const [
        'created_at',
        'createdAt',
        'created',
        'timestamp',
        'date',
        'uploaded_at',
        'modified',
        'modified_at',
        'ctime',
      ]);
      return CameraReportExport(
        id: id.isEmpty ? name : id,
        name: name.isEmpty ? (id.isEmpty ? 'Export' : id) : name,
        kind: k,
        created: created,
      );
    }).where((e) => e.id.isNotEmpty || e.name.isNotEmpty).toList();
  }

  Future<int> downloadCameraReportExportToFile(String id, File dest) {
    return downloadToFile(
      '/api/camera/report-exports/download/',
      query: {'id': id},
      dest: dest,
    );
  }

  Future<void> deleteCameraReportExport(String id) {
    return delete('/api/camera/report-exports/delete/', query: {'id': id});
  }

  /// Per-camera online/offline from the site. Empty map if the endpoint is missing.
  Future<Map<int, String>> cameraStatusAll() async {
    try {
      final v = await _get('/api/camera/status/all/');
      final out = <int, String>{};
      for (final e in _extractList(v)) {
        if (e is! Map) continue;
        final m = Map<String, dynamic>.from(e);
        final id = (m['id'] ?? m['camera'] ?? m['camera_id'] ?? m['cameraId']);
        int? camId;
        if (id is num) camId = id.toInt();
        if (id is String) camId = int.tryParse(id);
        if (id is Map) camId = (id['id'] as num?)?.toInt();
        if (camId == null) continue;
        final status = (m['status'] ?? m['currentstatus'] ?? m['state'] ?? '').toString();
        if (status.isNotEmpty) out[camId] = status;
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<List<Camera>> cameras() async {
    final v = await _get('/api/camera/?limit=5000');
    return _extractList(v).map((e) {
      if (e is Map<String, dynamic>) return Camera.fromJson(e);
      if (e is Map) return Camera.fromJson(Map<String, dynamic>.from(e));
      return Camera(id: 0, name: '');
    }).where((c) => c.id != 0 || c.name.isNotEmpty).toList();
  }

  Future<List<GroupNode>> groups() async {
    final v = await _get('/api/group/?page=1&limit=500');
    dynamic payload = v;
    if (v is Map) {
      payload = v['results'] is Map ? (v['results'] as Map)['payload'] ?? v['results'] : v['payload'] ?? v;
    }
    return _extractList(payload).map((e) {
      if (e is Map<String, dynamic>) return GroupNode.fromJson(e);
      if (e is Map) return GroupNode.fromJson(Map<String, dynamic>.from(e));
      return GroupNode(id: 0, name: '');
    }).where((g) => g.id != 0 || g.name.isNotEmpty).toList();
  }

  Future<List<SavedView>> views() async {
    try {
      final v = await _get('/api/cameraview/?limit=1000');
      final list = v is Map && v['data'] is List ? v['data'] as List : _extractList(v);
      return list.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return SavedView(
          id: (m['id'] as num?)?.toInt() ?? 0,
          name: (m['viewName'] ?? m['view_name'] ?? 'View').toString(),
          summary: 'Saved view',
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  String? rtspFor(Camera cam, String stream) {
    if (stream == 'sub') return _nonEmpty(cam.rtspSub) ?? _nonEmpty(cam.rtspMain);
    return _nonEmpty(cam.rtspMain) ?? _nonEmpty(cam.rtspSub);
  }

  /// Main or sub URL only — no silent fallback to the other quality.
  String? rtspExact(Camera cam, String stream) {
    if (stream == 'sub') return _nonEmpty(cam.rtspSub);
    return _nonEmpty(cam.rtspMain);
  }

  /// Recording playback (HLS) — same path as the desktop VMS client.
  String? vodUrl(Camera cam, {required int start, required int end}) {
    final gid = cam.groupId;
    if (gid == null) return null;
    final name = Uri.encodeComponent(cam.name);
    return '$_base/api/group/$gid/vod/$name/start/$start/end/$end/index-v1.m3u8';
  }

  /// go2rtc fMP4 restream (same path as the Rust desktop client). HEVC in MPEG-TS HLS
  /// (`stream.m3u8` / `segment.ts`) yields FFmpeg "Invalid NAL unit 4" and never paints.
  String? restreamUrl(Camera cam, String stream) {
    final gid = cam.groupId;
    if (gid == null) return null;
    final src = '${cam.name}_$stream';
    return '$_base/api/go2rtc/$gid/api/stream.mp4?src=${Uri.encodeQueryComponent(src)}';
  }

  String? hlsUrl(Camera cam, String stream) {
    final gid = cam.groupId;
    if (gid == null) return null;
    final src = '${cam.name}_$stream';
    return '$_base/api/go2rtc/$gid/api/stream.m3u8?src=${Uri.encodeQueryComponent(src)}';
  }

  Future<int> unreadCount() async {
    try {
      final v = await _get('/api/notifications/unread-count/');
      if (v is num) return v.toInt();
      if (v is Map) {
        final n = v['count'] ?? v['unread'] ?? v['total_items'] ?? (v['payload'] is Map ? (v['payload'] as Map)['count'] : v['payload']);
        if (n is num) return n.toInt();
      }
    } catch (_) {}
    return 0;
  }

  /// Returns null on transport/API failure so callers keep the last good list.
  Future<List<NotifItem>?> fetchNotifications() async {
    try {
      final v = await _get('/api/notifications/?limit=200');
      return _extractList(v).map((e) {
        if (e is Map<String, dynamic>) return notifFromJson(e);
        if (e is Map) return notifFromJson(Map<String, dynamic>.from(e));
        return NotifItem(title: '', body: '', time: '');
      }).where((n) => n.title.isNotEmpty || n.id.isNotEmpty).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> markAllNotificationsRead() async {
    await _post('/api/notifications/mark-all-read/', {});
  }

  Future<String?> fetchVodPlaylist(Camera cam, int start, int end) async {
    final p = await probeVod(cam, start, end);
    return p.ok ? p.body : null;
  }

  Future<String?> fetchUrlText(String url) async {
    try {
      await ensureFresh();
      final r = await _http.get(Uri.parse(url), headers: {..._auth, 'Accept': '*/*'});
      if (r.statusCode >= 400) return null;
      return r.body;
    } catch (_) {
      return null;
    }
  }

  Future<List<int>?> fetchUrlBytes(String url) async {
    try {
      await ensureFresh();
      final r = await _http.get(Uri.parse(url), headers: _auth);
      if (r.statusCode >= 400) return null;
      return r.bodyBytes;
    } catch (_) {
      return null;
    }
  }

  String _camPathName(String name) {
    if (RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name)) return name;
    return Uri.encodeComponent(name);
  }

  Future<dynamic> _getOrNull(String path) async {
    try {
      return await _get(path);
    } catch (_) {
      return null;
    }
  }

  /// Frigate-style hour bars used by the web timeline (HAR: /api/group/{gid}/api/{cam}/recordings/summary).
  Future<dynamic> recordingsSummary(Camera cam) async {
    final gid = cam.groupId;
    if (gid == null) return null;
    return _getOrNull('/api/group/$gid/api/${_camPathName(cam.name)}/recordings/summary');
  }

  Future<dynamic> reviewMotion(Camera cam, {required int after, required int before, int scale = 60}) async {
    final gid = cam.groupId;
    if (gid == null) return null;
    return _getOrNull(
      '/api/group/$gid/api/review/activity/motion?cameras=${Uri.encodeQueryComponent(cam.name)}&after=$after&before=$before&scale=$scale',
    );
  }

  Future<dynamic> reviewEvents(Camera cam, {required int after, required int before}) async {
    final gid = cam.groupId;
    if (gid == null) return null;
    return _getOrNull(
      '/api/group/$gid/api/review?cameras=${Uri.encodeQueryComponent(cam.name)}&before=$before&after=$after',
    );
  }

  Future<dynamic> mqttVlmLogs(Camera cam, {required DateTime from, required DateTime to}) async {
    final fromUtc = from.toUtc().toIso8601String();
    final toUtc = to.toUtc().toIso8601String();
    return _getOrNull(
      '/api/mqttLogs/logs/?camera_name=${Uri.encodeQueryComponent(cam.name)}&analytics=vlm_detection&date_from=$fromUtc&date_to=$toUtc&limit=1500&ordering=-created_at',
    );
  }

  Future<dynamic> cameraActivity(Camera cam, DateTime day) async {
    final d = '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    return _getOrNull('/api/camera/camera-activity/?camera_name=${Uri.encodeQueryComponent(cam.name)}&date=$d');
  }

  Future<VodProbe> probeVod(Camera cam, int start, int end) async {
    if (cam.groupId == null) {
      return const VodProbe(
        ok: false,
        deny: true,
        reason: 'No recording group on this camera — recording needs a group id.',
      );
    }
    final url = vodUrl(cam, start: start, end: end);
    if (url == null) {
      return const VodProbe(ok: false, deny: true, reason: 'Could not build the recording URL.');
    }
    try {
      await ensureFresh();
      final r = await _http.get(Uri.parse(url), headers: _auth);
      if (r.statusCode == 404) {
        return const VodProbe(
          ok: false,
          deny: true,
          reason: 'No recording on the server for this day (HTTP 404).',
        );
      }
      if (r.statusCode == 401 || r.statusCode == 403) {
        return VodProbe(
          ok: false,
          deny: true,
          reason: 'Not allowed to read recording (HTTP ${r.statusCode}).',
        );
      }
      if (r.statusCode >= 400) {
        // 503 is common while the indexer builds a long playlist — still play.
        return VodProbe(ok: false, reason: 'Recording failed (HTTP ${r.statusCode}).');
      }
      final body = r.body;
      if (!body.contains('#EXTINF')) {
        return const VodProbe(
          ok: false,
          reason: 'Empty playlist — the server has no recorded segments in this window.',
        );
      }
      var segs = 0;
      var dur = 0.0;
      for (final line in body.split('\n')) {
        if (line.startsWith('#EXTINF:')) {
          segs++;
          dur += double.tryParse(line.substring(8).split(',').first) ?? 0;
        }
      }
      return VodProbe(ok: true, reason: '', body: body, segments: segs, durationSec: dur);
    } catch (e) {
      return VodProbe(ok: false, reason: 'Could not reach recording: $e');
    }
  }

  Future<List<DateTime>> recordingDays(Camera cam, {int lookback = 30}) async {
    final summary = parseRecordingsSummary(await recordingsSummary(cam));
    if (summary.isNotEmpty) return summaryDays(summary);
    final days = <DateTime>[];
    final today = DateTime.now();
    for (var i = 0; i < lookback && i < 3; i++) {
      final d = DateTime(today.year, today.month, today.day).subtract(Duration(days: i));
      final start = d.millisecondsSinceEpoch ~/ 1000;
      final p = await probeVod(cam, start, start + vodWindowSec);
      if (p.ok) days.add(d);
    }
    return days;
  }

  String? jpegUrl(Camera cam, String stream) {
    final gid = cam.groupId;
    if (gid == null) return null;
    final src = '${cam.name}_$stream';
    return '$_base/api/go2rtc/$gid/api/frame.jpeg?src=${Uri.encodeQueryComponent(src)}';
  }

  Map<String, String> get mediaHeaders => {
        if (accessToken != null && accessToken!.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      };

  String? _nonEmpty(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();

  Future<void> ptz(int cameraId, String action, double sensitivity) async {
    await ensureFresh();
    final uri = Uri.parse('$_base/api/camera/$cameraId/ptz/c/');
    var r = await _http.post(
      uri,
      headers: {..._auth, 'Content-Type': 'application/json'},
      body: jsonEncode({'action': action, 'sensitivity': sensitivity}),
    );
    if (r.statusCode == 401 && hasRefresh) {
      await refresh();
      r = await _http.post(
        uri,
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'action': action, 'sensitivity': sensitivity}),
      );
    }
    if (r.statusCode >= 400) {
      throw Exception('ptz ${r.statusCode}');
    }
  }

  List<dynamic> _extractList(dynamic v) {
    if (v is List) return v;
    if (v is Map) {
      for (final k in ['payload', 'results', 'data', 'cameras', 'groups', 'notifications', 'exports', 'items', 'files']) {
        final x = v[k];
        if (x is List) return x;
        if (x is Map && x['payload'] is List) return x['payload'] as List;
      }
    }
    return const [];
  }
}
