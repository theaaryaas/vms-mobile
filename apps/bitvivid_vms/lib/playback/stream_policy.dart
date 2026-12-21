import 'dart:convert';

const kQualityFirstFrame = Duration(seconds: 10);
const kQualityStallWindow = Duration(minutes: 2);
const kQualityStallsToFail = 2;
const kQualityRetryTtl = Duration(minutes: 15);
const kQualityHealthyReset = Duration(seconds: 30);
const kQualityRetryBoth = Duration(seconds: 60);
const kQualityStaggerMinMs = 150;
const kQualityStaggerMaxMs = 300;

String otherLiveQuality(String quality) => quality == 'sub' ? 'main' : 'sub';

String migrateDefaultStream(String? stored) {
  if (stored == 'sub') return 'sub';
  return 'main';
}

/// [override] wins. Else remembered quality within TTL. Else [preferred].
String resolveLiveQuality({
  required String preferred,
  String? override,
  String? remembered,
  DateTime? rememberedAt,
  DateTime? now,
}) {
  if (override == 'main' || override == 'sub') return override!;
  final t = now ?? DateTime.now();
  if ((remembered == 'main' || remembered == 'sub') &&
      rememberedAt != null &&
      t.difference(rememberedAt) < kQualityRetryTtl) {
    return remembered!;
  }
  return preferred == 'sub' ? 'sub' : 'main';
}

String streamReason({
  required String active,
  String? override,
  String? remembered,
  DateTime? rememberedAt,
  DateTime? now,
}) {
  if (override == 'main' || override == 'sub') return 'override';
  final t = now ?? DateTime.now();
  if ((remembered == 'main' || remembered == 'sub') &&
      rememberedAt != null &&
      t.difference(rememberedAt) < kQualityRetryTtl &&
      remembered == active) {
    return remembered == override ? 'override' : 'fallback';
  }
  return 'default';
}

String streamChoiceTooltip({
  required String reason,
  required String preferred,
  required String active,
}) {
  switch (reason) {
    case 'override':
      return 'Set by you';
    case 'fallback':
    case 'remembered':
      final from = preferred == 'sub' ? 'Sub' : 'Main';
      final to = active == 'sub' ? 'Sub' : 'Main';
      return 'Auto fallback: $from didn\'t play, using $to';
    default:
      return 'Default';
  }
}

Map<int, String> parseCameraStreamOverrides(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    final out = <int, String>{};
    for (final e in decoded.entries) {
      final id = int.tryParse('${e.key}');
      final v = '${e.value}';
      if (id != null && (v == 'main' || v == 'sub')) out[id] = v;
    }
    return out;
  } catch (_) {
    return {};
  }
}

String encodeCameraStreamOverrides(Map<int, String> overrides) {
  return jsonEncode({
    for (final e in overrides.entries)
      if (e.value == 'main' || e.value == 'sub') '${e.key}': e.value,
  });
}

class StreamMemory {
  String? remembered;
  DateTime? rememberedAt;
  DateTime? switchedAt;
  final List<DateTime> stalls = [];
  bool bothFailed = false;
}

class StreamPolicy {
  final Map<int, StreamMemory> _mem = {};

  StreamMemory _of(int cameraId) => _mem.putIfAbsent(cameraId, StreamMemory.new);

  String? rememberedQuality(int cameraId) => _of(cameraId).remembered;

  DateTime? rememberedAt(int cameraId) => _of(cameraId).rememberedAt;

  bool bothFailed(int cameraId) => _of(cameraId).bothFailed;

  bool canAutoSwitch(int cameraId, DateTime now) {
    final m = _of(cameraId);
    if (m.bothFailed) return false;
    final at = m.switchedAt;
    if (at == null) return true;
    return now.difference(at) >= kQualityRetryTtl;
  }

  void remember(int cameraId, String quality, DateTime now) {
    final m = _of(cameraId);
    m.remembered = quality;
    m.rememberedAt = now;
  }

  void markSwitched(int cameraId, DateTime now) {
    _of(cameraId).switchedAt = now;
  }

  void markBothFailed(int cameraId) {
    _of(cameraId).bothFailed = true;
  }

  void clearBothFailed(int cameraId) {
    _of(cameraId).bothFailed = false;
  }

  /// Returns true when this stall should fail the current quality.
  bool recordStall(int cameraId, DateTime now) {
    final m = _of(cameraId);
    m.stalls.removeWhere((t) => now.difference(t) > kQualityStallWindow);
    m.stalls.add(now);
    return m.stalls.length >= kQualityStallsToFail;
  }

  void reportSuccess(int cameraId, String quality, DateTime now) {
    final m = _of(cameraId);
    m.stalls.clear();
    m.bothFailed = false;
    m.remembered = quality;
    m.rememberedAt = now;
  }

  void resetForRetry(int cameraId) {
    final m = _of(cameraId);
    m.bothFailed = false;
    m.switchedAt = null;
    m.stalls.clear();
    m.remembered = null;
    m.rememberedAt = null;
  }

  String? nextQuality({
    required int cameraId,
    required String current,
    required bool hasOverride,
    DateTime? now,
  }) {
    if (hasOverride) return null;
    final t = now ?? DateTime.now();
    if (!canAutoSwitch(cameraId, t)) return null;
    return otherLiveQuality(current);
  }
}

/// Session-only locks: pin when every live tile of a camera used the same locked source.
Map<int, String> migrateSourceLocks(Map<int, Iterable<String>> lockedByCamera) {
  final out = <int, String>{};
  for (final e in lockedByCamera.entries) {
    final uniq = {for (final s in e.value) s == 'sub' ? 'sub' : 'main'};
    if (uniq.length == 1) out[e.key] = uniq.first;
  }
  return out;
}

int qualityStaggerMs(int index) {
  final span = kQualityStaggerMaxMs - kQualityStaggerMinMs;
  return kQualityStaggerMinMs + (index * 37) % (span + 1);
}
