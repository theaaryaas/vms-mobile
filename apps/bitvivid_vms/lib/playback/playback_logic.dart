import 'dart:convert';
import 'dart:io';

import '../api/models.dart';
import '../api/system_metrics.dart';

enum PlaybackFilter { all, recorded, offline }

/// `'auto' | 'performance' | 'quality'`. Auto uses RDP / core-count heuristics.
const playbackProfiles = ['auto', 'performance', 'quality'];

bool playbackConstrainedFor({
  required String profile,
  required bool remote,
  required int cores,
}) {
  switch (profile) {
    case 'performance':
      return true;
    case 'quality':
      return false;
    default:
      return remote || cores <= 4;
  }
}

bool playbackConstrained(String profile) => playbackConstrainedFor(
      profile: profile,
      remote: isRemoteDesktopSession(),
      cores: Platform.numberOfProcessors,
    );

const liveStallTimeout = Duration(seconds: 2);

/// True when a live tile has had no position/fps progress for [timeout].
bool liveStallTimedOut(
  DateTime lastProgress,
  DateTime now, {
  Duration timeout = liveStallTimeout,
}) {
  return now.difference(lastProgress) >= timeout;
}

/// Live/playback stream level from decoded height: L2 ≥1080p, L1 720p, L3 below 720p.
String streamLevelLabel(int height) {
  if (height <= 0) return '';
  if (height >= 1080) return 'L2';
  if (height >= 720) return 'L1';
  return 'L3';
}

class VodBlock {
  const VodBlock({required this.startSec, required this.durationSec});
  final double startSec;
  final double durationSec;
  double get endSec => startSec + durationSec;
}

class ParsedPlaylist {
  const ParsedPlaylist({required this.blocks, required this.segments, this.usedProgramDateTime = false});
  final List<VodBlock> blocks;
  final List<(double start, double dur)> segments;
  final bool usedProgramDateTime;
}

final _ipv4 = RegExp(r'\b(\d{1,3}(?:\.\d{1,3}){3})(?::(\d{1,5}))?\b');

String _stripRtspUserinfo(String raw) => raw.replaceFirst(RegExp(r'://[^/@]+@'), '://');

/// Hosts from RTSP URLs (no user/password) so search can match a camera IP.
String rtspSearchHosts(Camera c) {
  return [_rtspHostHay(c.rtspMain), _rtspHostHay(c.rtspSub)].where((s) => s.isNotEmpty).join(' ');
}

/// Unique camera IPs (no ports, no credentials) for display.
List<String> cameraRtspIps(Camera c) {
  final seen = <String>{};
  final out = <String>[];
  final explicit = (c.hostIp ?? '').trim();
  if (explicit.isNotEmpty && seen.add(explicit.toLowerCase())) out.add(explicit);
  for (final url in [c.rtspMain, c.rtspSub]) {
    for (final token in _rtspHostHay(url).split(' ')) {
      if (token.isEmpty) continue;
      final host = token.split(':').first;
      if (host.isEmpty || !seen.add(host.toLowerCase())) continue;
      out.add(host);
    }
  }
  return out;
}

String cameraDisplayIp(Camera c) {
  final ips = cameraRtspIps(c);
  return ips.isEmpty ? '' : ips.first;
}

/// RTSP URL with user:password removed. Never includes credentials.
String sanitizeRtspForDisplay(String? url) {
  if (url == null) return '';
  final raw = url.trim();
  if (raw.isEmpty) return '';
  return _stripRtspUserinfo(raw);
}

String cameraOptionsLabel(Camera c) {
  final flags = <String>[
    if (c.analytics == true) 'Analytics',
    if (c.onvif == true) 'Onvif',
    if (c.hostnameFlag == true) 'Hostname',
    if (c.isPtz == true) 'Ptz',
    if (c.is5g == true) '5G',
    if (c.vlmAnalysis == true) 'VLM Analysis',
  ];
  return flags.join(' · ');
}

final _rtspUserinfo = RegExp(r'^[^:]+:\/\/([^/@:]+)(?::([^/@]*))?@');

String? cameraRtspUsername(String? url) {
  final raw = (url ?? '').trim();
  if (raw.isEmpty) return null;
  final m = _rtspUserinfo.firstMatch(raw);
  final user = m?.group(1)?.trim();
  return (user == null || user.isEmpty) ? null : user;
}

bool cameraRtspHasPassword(String? url) {
  final raw = (url ?? '').trim();
  if (raw.isEmpty) return false;
  final m = _rtspUserinfo.firstMatch(raw);
  return m != null && (m.group(2) ?? '').isNotEmpty;
}

String cameraDisplayUsername(Camera c) {
  final explicit = (c.adminUser ?? '').trim();
  if (explicit.isNotEmpty) return explicit;
  return cameraRtspUsername(c.rtspMain) ?? cameraRtspUsername(c.rtspSub) ?? '';
}

bool cameraHasPassword(Camera c) {
  if (c.hasAdminPassword == true) return true;
  return cameraRtspHasPassword(c.rtspMain) || cameraRtspHasPassword(c.rtspSub);
}

String cameraAdminPasswordLabel(Camera c) => cameraHasPassword(c) ? '*****' : '—';

String _rtspHostHay(String? url) {
  if (url == null) return '';
  final raw = url.trim();
  if (raw.isEmpty) return '';
  final stripped = _stripRtspUserinfo(raw);
  final parts = <String>{};
  var parsed = Uri.tryParse(stripped);
  if (parsed == null || parsed.host.isEmpty) {
    parsed = Uri.tryParse(stripped.contains('://') ? stripped : 'rtsp://$stripped');
  }
  if (parsed != null && parsed.host.isNotEmpty) {
    final host = parsed.host.toLowerCase();
    parts.add(host);
    if (parsed.hasPort) parts.add('$host:${parsed.port}');
  }
  for (final m in _ipv4.allMatches(stripped.toLowerCase())) {
    final ip = m.group(1)!;
    parts.add(ip);
    final port = m.group(2);
    if (port != null && port.isNotEmpty) parts.add('$ip:$port');
  }
  return parts.join(' ');
}

bool cameraMatchesSearch(Camera c, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final hay = '${c.id} ${c.name} ${c.siteName} ${c.location ?? ''} ${c.hostIp ?? ''} ${rtspSearchHosts(c)}'.toLowerCase();
  final compactHay = hay.replaceAll(RegExp(r'\s+'), '');
  final compactQ = q.replaceAll(RegExp(r'\s+'), '');
  if (compactHay.contains(compactQ)) return true;
  final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
  return tokens.every((t) => hay.contains(t) || compactHay.contains(t));
}

bool cameraMatchesFilter(Camera c, PlaybackFilter filter, {int? cachedSegments}) {
  switch (filter) {
    case PlaybackFilter.all:
      return true;
    case PlaybackFilter.offline:
      return c.isOff;
    case PlaybackFilter.recorded:
      if (cachedSegments != null && cachedSegments > 0) return true;
      return c.groupId != null;
  }
}

List<Camera> filterPlaybackCameras(
  Iterable<Camera> cameras, {
  required String query,
  required PlaybackFilter filter,
  Map<String, int> segmentCounts = const {},
}) {
  final out = [
    for (final c in cameras)
      if (cameraMatchesSearch(c, query) && cameraMatchesFilter(c, filter, cachedSegments: segmentCounts[c.playerKey])) c,
  ];
  out.sort((a, b) {
    if (a.isOff != b.isOff) return a.isOff ? 1 : -1;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return out;
}

List<VodBlock> groupVodSegments(Iterable<(double start, double dur)> segments, {double gapSec = 2}) {
  final out = <VodBlock>[];
  for (final s in segments) {
    if (s.$2 <= 0) continue;
    if (out.isEmpty) {
      out.add(VodBlock(startSec: s.$1, durationSec: s.$2));
      continue;
    }
    final last = out.last;
    if (s.$1 <= last.endSec + gapSec) {
      final end = s.$1 + s.$2;
      out[out.length - 1] = VodBlock(startSec: last.startSec, durationSec: end - last.startSec);
    } else {
      out.add(VodBlock(startSec: s.$1, durationSec: s.$2));
    }
  }
  return out;
}

ParsedPlaylist parseVodPlaylist(String body, DateTime day) {
  final dayStart = DateTime(day.year, day.month, day.day);
  final segments = <(double start, double dur)>[];
  var t = 0.0;
  var usedPdt = false;
  DateTime? pdt;
  for (final raw in body.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('#EXT-X-PROGRAM-DATE-TIME:')) {
      pdt = DateTime.tryParse(line.substring(25).trim());
      continue;
    }
    if (!line.startsWith('#EXTINF:')) continue;
    final dur = double.tryParse(line.substring(8).split(',').first) ?? 0;
    if (dur <= 0) continue;
    double start;
    if (pdt != null) {
      usedPdt = true;
      start = pdt.difference(dayStart).inMilliseconds / 1000.0;
      pdt = pdt.add(Duration(milliseconds: (dur * 1000).round()));
    } else {
      start = t;
      t += dur;
    }
    segments.add((start, dur));
  }
  return ParsedPlaylist(blocks: groupVodSegments(segments), segments: segments, usedProgramDateTime: usedPdt);
}

int rangeDurationSec(int startUnix, int endUnix) {
  final d = endUnix - startUnix;
  return d < 0 ? 0 : d;
}

String formatHms(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (h > 0) return '${h.toString().padLeft(2, '0')}:$m:$s';
  return '00:$m:$s';
}

String formatDurationShort(double seconds) {
  final d = Duration(milliseconds: (seconds * 1000).round());
  if (d.inHours > 0) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '${d.inHours}h $m m $s s';
  }
  if (d.inMinutes > 0) {
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '${d.inMinutes.toString().padLeft(2, '0')}m $s s';
  }
  return '00m ${d.inSeconds.toString().padLeft(2, '0')}s';
}

String formatDayClock(DateTime day, double timelineT) {
  final clock = Duration(milliseconds: (timelineT.clamp(0, 1) * 86400 * 1000).round());
  return formatHms(clock);
}

const int exportMaxHours = 6;
const int exportMaxSec = exportMaxHours * 3600;

class HlsMediaFiles {
  const HlsMediaFiles({required this.playlistUrl, required this.urls});
  final String playlistUrl;
  final List<String> urls;
}

/// Resolves `#EXT-X-MAP` plus media segment URIs against the playlist URL.
HlsMediaFiles parseHlsMediaFiles(String body, String playlistUrl) {
  final base = Uri.parse(playlistUrl);
  String abs(String raw) {
    final trimmed = raw.trim().replaceAll('"', '');
    final uri = Uri.parse(trimmed);
    if (uri.hasScheme) return uri.toString();
    return base.resolve(trimmed).toString();
  }

  final urls = <String>[];
  for (final raw in body.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXT-X-MAP:')) {
      final m = RegExp(r'URI="([^"]+)"').firstMatch(line);
      if (m != null) urls.add(abs(m.group(1)!));
      continue;
    }
    if (line.startsWith('#')) continue;
    urls.add(abs(line));
  }
  return HlsMediaFiles(playlistUrl: playlistUrl, urls: urls);
}

int runningExportCount(Iterable<String> statuses) => statuses.where((s) => s == 'running').length;

bool canStartAnotherExport(int running, int maxJobs) => running < maxJobs.clamp(1, 8);

bool applyPause(ExportJob job) {
  if (job.status != 'running') return false;
  job.pause = true;
  return true;
}

bool applyResume(ExportJob job) {
  if (job.status != 'paused') return false;
  job.pause = false;
  job.cancel = false;
  job.status = 'queued';
  job.speedBps = 0;
  job.resetSpeedMark();
  return true;
}

bool exportMatchesSearch(ExportJob job, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final hay = '${job.name} ${job.fileName} ${job.cameraName} ${job.siteName} ${job.siteId}'.toLowerCase();
  return hay.contains(q);
}

bool exportMatchesSite(ExportJob job, {required bool allSites, required Set<String> siteIds, required bool sitesEmpty}) {
  if (allSites || sitesEmpty) return true;
  return siteIds.contains(job.siteId);
}

String formatExportBytes(int bytes) {
  var n = bytes;
  if (n < 0) n = 0;
  const kb = 1024;
  const mb = 1024 * 1024;
  const gb = 1024 * 1024 * 1024;
  if (n >= gb) return '${(n / gb).toStringAsFixed(1)} GB';
  if (n >= mb) return '${(n / mb).toStringAsFixed(1)} MB';
  if (n >= kb) return '${(n / kb).toStringAsFixed(1)} KB';
  return '$n B';
}

String formatExportSpeed(double bps) {
  if (bps <= 0) return '—';
  return '${formatExportBytes(bps.round())}/s';
}

String formatExportEta(int remainingBytes, double bps) {
  if (bps <= 0 || remainingBytes <= 0) return '—';
  final sec = (remainingBytes / bps).ceil();
  if (sec < 60) return 'ETA ${sec}s';
  final m = sec ~/ 60;
  final s = sec % 60;
  if (m < 60) return s == 0 ? 'ETA ${m}m' : 'ETA ${m}m ${s}s';
  final h = m ~/ 60;
  final mm = m % 60;
  return mm == 0 ? 'ETA ${h}h' : 'ETA ${h}h ${mm}m';
}

String exportSizeLabel(ExportJob job) {
  switch (job.status) {
    case 'done':
      if (job.bytesTotal > 0) return '${formatExportBytes(job.bytesTotal)} (Completed)';
      return 'Completed';
    case 'queued':
      return '—';
    case 'cancelled':
    case 'failed':
      return job.bytesDone > 0 ? formatExportBytes(job.bytesDone) : '—';
    default:
      if (job.bytesDone <= 0 && job.bytesTotal <= 0) {
        return job.status == 'paused' ? 'Paused' : '—';
      }
      if (job.bytesTotal > 0) {
        final left = (job.bytesTotal - job.bytesDone).clamp(0, job.bytesTotal);
        return '${formatExportBytes(job.bytesDone)} / ${formatExportBytes(job.bytesTotal)} (${formatExportBytes(left)} left)';
      }
      return job.status == 'paused' ? '${formatExportBytes(job.bytesDone)} (Paused)' : formatExportBytes(job.bytesDone);
  }
}

String exportSpeedLabel(ExportJob job) {
  switch (job.status) {
    case 'running':
      final speed = formatExportSpeed(job.speedBps);
      if (speed == '—') return '—';
      final left = job.bytesTotal > job.bytesDone ? job.bytesTotal - job.bytesDone : 0;
      final eta = formatExportEta(left, job.speedBps);
      return eta == '—' ? speed : '$speed · $eta';
    case 'paused':
      return 'Paused —';
    default:
      return '—';
  }
}

enum ExportJobCol { fileName, siteCamera, size, speed, progress }

int exportStatusRank(String status) {
  switch (status) {
    case 'running':
      return 0;
    case 'paused':
      return 1;
    case 'queued':
      return 2;
    case 'done':
      return 3;
    case 'failed':
      return 4;
    case 'cancelled':
      return 5;
    default:
      return 6;
  }
}

int compareExportJobs(ExportJob a, ExportJob b, ExportJobCol col, {bool asc = true}) {
  var r = 0;
  switch (col) {
    case ExportJobCol.fileName:
      r = a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase());
    case ExportJobCol.siteCamera:
      r = a.siteCameraLabel.toLowerCase().compareTo(b.siteCameraLabel.toLowerCase());
    case ExportJobCol.size:
      r = a.bytesDone.compareTo(b.bytesDone);
    case ExportJobCol.speed:
      r = a.speedBps.compareTo(b.speedBps);
    case ExportJobCol.progress:
      r = exportStatusRank(a.status).compareTo(exportStatusRank(b.status));
      if (r == 0) r = a.progress.compareTo(b.progress);
  }
  if (r == 0) r = a.id.compareTo(b.id);
  return asc ? r : -r;
}

ExportJob normalizeLoadedExportJob(ExportJob job) {
  job.cancel = false;
  job.pause = false;
  job.speedBps = 0;
  job.resetSpeedMark();
  if (job.status == 'running') job.status = 'paused';
  return job;
}

List<ExportJob> parseStoredExportJobs(String? raw) {
  if (raw == null || raw.trim().isEmpty) return [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    return [
      for (final e in decoded)
        if (e is Map) normalizeLoadedExportJob(ExportJob.fromJson(Map<String, dynamic>.from(e))),
    ];
  } catch (_) {
    return [];
  }
}

String encodeExportJobs(Iterable<ExportJob> jobs) => jsonEncode([for (final j in jobs) j.toJson()]);

String exportJobsPhrase(int n) => n == 1 ? '1 job' : '$n jobs';

String exportChannelChip(ExportJob job) {
  final parts = job.playerKey.split('|');
  final id = parts.isEmpty ? '' : parts.last;
  final n = int.tryParse(id);
  if (n != null) return 'CH ${n.toString().padLeft(2, '0')}';
  if (id.trim().isEmpty) return 'CH';
  return 'CH $id';
}

int exportDurationSec(ExportJob job) {
  final d = job.endUnix - job.startUnix;
  return d < 0 ? 0 : d;
}

String exportDurationShort(int sec) {
  if (sec < 60) return '${sec}s';
  final m = sec ~/ 60;
  final s = sec % 60;
  if (m < 60) return s == 0 ? '${m}m' : '${m}m ${s.toString().padLeft(2, '0')}s';
  final h = m ~/ 60;
  final mm = m % 60;
  return mm == 0 ? '${h}h' : '${h}h ${mm}m';
}

String exportHmRange(ExportJob job) {
  String hm(int unix) {
    final dt = DateTime.fromMillisecondsSinceEpoch(unix * 1000);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  return '${hm(job.startUnix)}–${hm(job.endUnix)}';
}

double exportDayFrac(int unix) {
  final dt = DateTime.fromMillisecondsSinceEpoch(unix * 1000);
  return ((dt.hour * 3600 + dt.minute * 60 + dt.second) / 86400).clamp(0.0, 1.0);
}

String exportRecordedWhen(ExportJob job) {
  final dt = DateTime.fromMillisecondsSinceEpoch(job.startUnix * 1000);
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final mon = months[(dt.month - 1).clamp(0, 11)];
  return '${dt.day} $mon ${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
}

String shortenHash(String hash) {
  final h = hash.trim();
  if (h.isEmpty) return '';
  if (h.length <= 18) return h;
  return '${h.substring(0, 10)}…${h.substring(h.length - 6)}';
}

bool exportTabMatches(ExportJob job, String tab) {
  switch (tab) {
    case 'exporting':
      return job.status == 'running' || job.status == 'paused';
    case 'queued':
      return job.status == 'queued';
    case 'completed':
      return job.status == 'done';
    case 'failed':
      return job.status == 'failed' || job.status == 'cancelled';
    default:
      return true;
  }
}

String exportFinishedClock(ExportJob job) {
  final ms = job.finishedAtMs;
  if (ms <= 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}

class ExportJob {
  ExportJob({
    required this.id,
    required this.name,
    required this.cameraName,
    required this.playerKey,
    required this.startUnix,
    required this.endUnix,
    this.siteId = '',
    this.siteName = '',
    int? createdAtMs,
  }) : createdAtMs = createdAtMs ?? DateTime.now().millisecondsSinceEpoch;
  final String id;
  final String name;
  final String cameraName;
  final String playerKey;
  final int startUnix;
  final int endUnix;
  final String siteId;
  final String siteName;
  String status = 'queued';
  double progress = 0;
  String error = '';
  String path = '';
  bool cancel = false;
  bool pause = false;
  int bytesDone = 0;
  int bytesTotal = 0;
  double speedBps = 0;
  String tmpPath = '';
  int segmentCount = 0;
  int segmentsDone = 0;
  final int createdAtMs;
  int finishedAtMs = 0;
  String sha256 = '';
  int _speedMarkBytes = 0;
  DateTime? _speedMarkAt;

  String get fileName {
    final n = name.trim().isEmpty ? 'export' : name.trim();
    return n.toLowerCase().endsWith('.mp4') ? n : '$n.mp4';
  }

  String get siteCameraLabel {
    final site = siteName.trim();
    if (site.isEmpty) return cameraName;
    return '$site - $cameraName';
  }

  void resetSpeedMark() {
    _speedMarkBytes = bytesDone;
    _speedMarkAt = null;
  }

  void noteBytes(int segmentBytes, int doneCount, int totalCount) {
    bytesDone += segmentBytes;
    segmentsDone = doneCount;
    segmentCount = totalCount;
    if (doneCount > 0 && totalCount > 0) {
      bytesTotal = ((bytesDone / doneCount) * totalCount).round();
      progress = doneCount / totalCount * 0.9;
    }
    final now = DateTime.now();
    final mark = _speedMarkAt;
    if (mark == null) {
      _speedMarkAt = now;
      _speedMarkBytes = bytesDone;
      return;
    }
    final ms = now.difference(mark).inMilliseconds;
    if (ms >= 400) {
      speedBps = (bytesDone - _speedMarkBytes) / (ms / 1000);
      _speedMarkAt = now;
      _speedMarkBytes = bytesDone;
    }
  }

  void markComplete(int fileBytes) {
    bytesDone = fileBytes;
    bytesTotal = fileBytes;
    progress = 1;
    speedBps = 0;
    status = 'done';
    tmpPath = '';
    finishedAtMs = DateTime.now().millisecondsSinceEpoch;
    resetSpeedMark();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'cameraName': cameraName,
        'playerKey': playerKey,
        'startUnix': startUnix,
        'endUnix': endUnix,
        'siteId': siteId,
        'siteName': siteName,
        'status': status,
        'progress': progress,
        'error': error,
        'path': path,
        'bytesDone': bytesDone,
        'bytesTotal': bytesTotal,
        'tmpPath': tmpPath,
        'segmentCount': segmentCount,
        'segmentsDone': segmentsDone,
        'createdAtMs': createdAtMs,
        'finishedAtMs': finishedAtMs,
        'sha256': sha256,
      };

  factory ExportJob.fromJson(Map<String, dynamic> j) {
    int asInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    double asDouble(dynamic v) {
      if (v is double) return v;
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v) ?? 0;
      return 0;
    }

    var created = asInt(j['createdAtMs']);
    if (created == 0) created = int.tryParse('${j['id'] ?? ''}') ?? DateTime.now().millisecondsSinceEpoch;
    final job = ExportJob(
      id: '${j['id'] ?? ''}',
      name: '${j['name'] ?? ''}',
      cameraName: '${j['cameraName'] ?? ''}',
      playerKey: '${j['playerKey'] ?? ''}',
      startUnix: asInt(j['startUnix']),
      endUnix: asInt(j['endUnix']),
      siteId: '${j['siteId'] ?? ''}',
      siteName: '${j['siteName'] ?? ''}',
      createdAtMs: created,
    );
    job.status = '${j['status'] ?? 'queued'}';
    job.progress = asDouble(j['progress']);
    job.error = '${j['error'] ?? ''}';
    job.path = '${j['path'] ?? ''}';
    job.bytesDone = asInt(j['bytesDone']);
    job.bytesTotal = asInt(j['bytesTotal']);
    job.tmpPath = '${j['tmpPath'] ?? ''}';
    job.segmentCount = asInt(j['segmentCount']);
    job.segmentsDone = asInt(j['segmentsDone']);
    job.finishedAtMs = asInt(j['finishedAtMs']);
    job.sha256 = '${j['sha256'] ?? ''}';
    return job;
  }
}

String formatUnixOnDay(int unix) {
  final dt = DateTime.fromMillisecondsSinceEpoch(unix * 1000);
  return formatHms(Duration(hours: dt.hour, minutes: dt.minute, seconds: dt.second));
}

String formatSelectedRange(int startUnix, int endUnix) {
  final dur = rangeDurationSec(startUnix, endUnix);
  return '${formatUnixOnDay(startUnix)} → ${formatUnixOnDay(endUnix)} (${dur}s)';
}

bool sameCalendarDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool dayHasRecording(Iterable<DateTime> days, DateTime date) {
  for (final d in days) {
    if (sameCalendarDay(d, date)) return true;
  }
  return false;
}

Set<String> recordingDayKeys(Iterable<DateTime> days) => {
      for (final d in days) '${d.year}-${d.month}-${d.day}',
    };

String formatRecordingDay(DateTime d) {
  final dd = d.day.toString().padLeft(2, '0');
  final mm = d.month.toString().padLeft(2, '0');
  return '$dd/$mm/${d.year}';
}

DateTime recordingPickerFirstDate([DateTime? now]) {
  final n = dateOnly(now ?? DateTime.now());
  return n.subtract(const Duration(days: 60));
}

DateTime recordingPickerLastDate([DateTime? now]) => dateOnly(now ?? DateTime.now());

double unixToTimelineT(DateTime day, int unix) {
  final start = dateOnly(day).millisecondsSinceEpoch ~/ 1000;
  return ((unix - start) / 86400).clamp(0.0, 1.0);
}

int timelineTToUnix(DateTime day, double t) {
  final start = dateOnly(day).millisecondsSinceEpoch ~/ 1000;
  return start + (t.clamp(0.0, 1.0) * 86400).round();
}

/// Parses notification timestamps. Returns null when the value cannot be aligned to [day].
DateTime? parseEventTime(String raw, DateTime day) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final iso = DateTime.tryParse(t);
  if (iso != null) return iso;
  final numVal = num.tryParse(t);
  if (numVal != null) {
    final n = numVal.toInt();
    if (n > 1000000000000) return DateTime.fromMillisecondsSinceEpoch(n);
    if (n > 1000000000) return DateTime.fromMillisecondsSinceEpoch(n * 1000);
  }
  final hm = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$').firstMatch(t);
  if (hm != null) {
    final h = int.parse(hm.group(1)!);
    final m = int.parse(hm.group(2)!);
    final s = int.parse(hm.group(3) ?? '0');
    if (h > 23 || m > 59 || s > 59) return null;
    return DateTime(day.year, day.month, day.day, h, m, s);
  }
  return null;
}

int? staleLoadGen(int started, int current) => started == current ? null : current;

/// Web HAR VOD window is 840 seconds around the playhead.
const int vodWindowSec = 840;
const int vodWindowHalfSec = 420;
const int maxWallVodCameras = 5;
const double maxPlaybackRate = 16;
const List<double> playbackSpeedChoices = [1, 2, 4, 8, 16];

double clampPlaybackRate(double rate) => rate.clamp(0.25, maxPlaybackRate);

class RecordingHour {
  const RecordingHour({required this.hour, required this.duration, this.motion = 0, this.events = 0});
  final String hour;
  final double duration;
  final double motion;
  final int events;
}

class RecordingDaySummary {
  const RecordingDaySummary({required this.day, required this.hours});
  final DateTime day;
  final List<RecordingHour> hours;
}

class MotionBucket {
  const MotionBucket({required this.startUnix, required this.motion});
  final int startUnix;
  final double motion;
}

class ReviewEvent {
  const ReviewEvent({required this.camera, required this.label, this.startUnix, this.durationSec = 10});
  final String camera;
  final String label;
  final int? startUnix;
  final double durationSec;
}

class VlmLog {
  const VlmLog({required this.camera, required this.title, this.at});
  final String camera;
  final String title;
  final DateTime? at;
}

(int, int) vodWindowAround(DateTime day, double timelineT, {int nowUnix = 0}) {
  final dayStart = dateOnly(day).millisecondsSinceEpoch ~/ 1000;
  final dayEnd = dayStart + 86400;
  final now = nowUnix > 0 ? nowUnix : DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final playhead = dayStart + (timelineT.clamp(0.0, 1.0) * 86400).round();
  var start = playhead - vodWindowHalfSec;
  var end = playhead + vodWindowHalfSec;
  if (start < dayStart) start = dayStart;
  if (end > dayEnd) end = dayEnd;
  if (end > now + 30) end = now + 30;
  if (start > now - 10) start = now - 10;
  if (start < dayStart) start = dayStart;
  if (end <= start) end = start + 60;
  return (start, end);
}

bool windowCoversUnix(int start, int end, int unix) => unix >= start && unix <= end - 15;

List<RecordingDaySummary> parseRecordingsSummary(dynamic raw) {
  final out = <RecordingDaySummary>[];
  if (raw is! List) return out;
  for (final item in raw) {
    if (item is! Map) continue;
    final dayStr = (item['day'] ?? '').toString();
    final parsed = DateTime.tryParse(dayStr);
    if (parsed == null) continue;
    final day = DateTime(parsed.year, parsed.month, parsed.day);
    final hours = <RecordingHour>[];
    final list = item['hours'];
    if (list is List) {
      for (final h in list) {
        if (h is! Map) continue;
        final hour = (h['hour'] ?? '').toString().padLeft(2, '0');
        final dur = (h['duration'] as num?)?.toDouble() ?? 0;
        hours.add(RecordingHour(
          hour: hour,
          duration: dur,
          motion: (h['motion'] as num?)?.toDouble() ?? 0,
          events: (h['events'] as num?)?.toInt() ?? 0,
        ));
      }
    }
    out.add(RecordingDaySummary(day: day, hours: hours));
  }
  return out;
}

List<MotionBucket> parseReviewMotion(dynamic raw) {
  final out = <MotionBucket>[];
  if (raw is! List) return out;
  for (final item in raw) {
    if (item is! Map) continue;
    final t = item['start_time'];
    if (t is! num) continue;
    out.add(MotionBucket(startUnix: t.toInt(), motion: (item['motion'] as num?)?.toDouble() ?? 0));
  }
  return out;
}

List<ReviewEvent> parseReviewEvents(dynamic raw) {
  final out = <ReviewEvent>[];
  if (raw is! List) return out;
  for (final item in raw) {
    if (item is! Map) continue;
    final start = item['start_time'] ?? item['start'] ?? item['timestamp'];
    int? unix;
    if (start is num) unix = start.toInt();
    final label = (item['label'] ?? item['plus_label'] ?? item['type'] ?? item['severity'] ?? 'Review').toString();
    final cam = (item['camera'] ?? item['cameras'] ?? '').toString();
    final dur = (item['duration'] as num?)?.toDouble() ?? 10;
    out.add(ReviewEvent(camera: cam, label: label, startUnix: unix, durationSec: dur));
  }
  return out;
}

List<VlmLog> parseVlmLogs(dynamic raw) {
  final list = raw is Map && raw['data'] is List
      ? raw['data'] as List
      : raw is List
          ? raw
          : const [];
  final out = <VlmLog>[];
  for (final item in list) {
    if (item is! Map) continue;
    final cam = (item['camera_name'] ?? item['cameraName'] ?? item['camera'] ?? '').toString();
    final title = (item['message'] ?? item['title'] ?? item['analytics'] ?? item['event'] ?? 'Detection').toString();
    DateTime? at;
    final ts = item['created_at'] ?? item['createdAt'] ?? item['timestamp'] ?? item['time'];
    if (ts is String) at = DateTime.tryParse(ts);
    if (ts is num) {
      final n = ts.toInt();
      at = DateTime.fromMillisecondsSinceEpoch(n > 1e12 ? n : n * 1000);
    }
    out.add(VlmLog(camera: cam, title: title, at: at));
  }
  return out;
}

List<DateTime> summaryDays(Iterable<RecordingDaySummary> days) {
  final out = [for (final d in days) d.day];
  out.sort((a, b) => b.compareTo(a));
  return out;
}

/// Local calendar days that have at least one recorded UTC hour after TZ mapping.
List<DateTime> unionRecordingDays(Iterable<Iterable<RecordingDaySummary>> perCamera) {
  final seen = <String>{};
  final out = <DateTime>[];
  for (final days in perCamera) {
    for (final d in summaryLocalDays(days)) {
      final k = '${d.year}-${d.month}-${d.day}';
      if (!seen.add(k)) continue;
      out.add(d);
    }
  }
  out.sort((a, b) => b.compareTo(a));
  return out;
}

List<DateTime> summaryLocalDays(Iterable<RecordingDaySummary> days) {
  final seen = <String>{};
  final out = <DateTime>[];
  for (final d in days) {
    for (final h in d.hours) {
      if (h.duration <= 0) continue;
      final hour = int.tryParse(h.hour) ?? 0;
      final local = DateTime.utc(d.day.year, d.day.month, d.day.day, hour).toLocal();
      final key = '${local.year}-${local.month}-${local.day}';
      if (!seen.add(key)) continue;
      out.add(DateTime(local.year, local.month, local.day));
    }
  }
  out.sort((a, b) => b.compareTo(a));
  return out;
}

/// Map UTC summary hours onto a local calendar day as VodBlocks.
List<VodBlock> summaryBlocksForLocalDay(Iterable<RecordingDaySummary> days, DateTime localDay) {
  final localStart = dateOnly(localDay);
  final localEnd = localStart.add(const Duration(days: 1));
  final blocks = <VodBlock>[];
  for (final d in days) {
    for (final h in d.hours) {
      if (h.duration <= 0) continue;
      final hour = int.tryParse(h.hour) ?? 0;
      final utc = DateTime.utc(d.day.year, d.day.month, d.day.day, hour);
      final local = utc.toLocal();
      if (local.isBefore(localStart.subtract(const Duration(hours: 1))) || !local.isBefore(localEnd)) {
        continue;
      }
      var startSec = local.difference(localStart).inSeconds.toDouble();
      if (startSec < 0) startSec = 0;
      if (startSec >= 86400) continue;
      var dur = h.duration;
      if (startSec + dur > 86400) dur = 86400 - startSec;
      blocks.add(VodBlock(startSec: startSec, durationSec: dur));
    }
  }
  blocks.sort((a, b) => a.startSec.compareTo(b.startSec));
  return groupVodSegments(blocks.map((b) => (b.startSec, b.durationSec)));
}

List<double> motionFractionsForLocalDay(Iterable<MotionBucket> buckets, DateTime localDay, {double minMotion = 5}) {
  return [
    for (final h in motionHeatmapForLocalDay(buckets, localDay))
      if (h.$2 * 100 >= minMotion) h.$1,
  ];
}

/// `(day fraction, 0–1 intensity)` for every 60s motion bucket on [localDay].
List<(double, double)> motionHeatmapForLocalDay(Iterable<MotionBucket> buckets, DateTime localDay) {
  final start = dateOnly(localDay).millisecondsSinceEpoch ~/ 1000;
  return [
    for (final b in buckets)
      if (b.startUnix >= start && b.startUnix < start + 86400)
        ((b.startUnix - start) / 86400.0, (b.motion.clamp(0, 100) / 100)),
  ];
}
