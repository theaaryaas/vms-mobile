enum StreamDebugLevel { info, warning, high }

enum StreamDebugKind { connecting, ok, warn }

enum StreamDebugStatus { idle, active, reconnecting }

class StreamDebugEntry {
  const StreamDebugEntry({
    required this.at,
    required this.playerKey,
    required this.cameraName,
    required this.level,
    required this.message,
    this.kind = StreamDebugKind.ok,
  });

  final DateTime at;
  final String playerKey;
  final String cameraName;
  final StreamDebugLevel level;
  final String message;
  final StreamDebugKind kind;
}

const streamDebugCap = 100;
const streamDebugFilters = ['all', 'warning', 'high'];

/// After RTSP fails, keep using HTTP. Do not go back to RTSP on reconnect.
bool shouldSkipRtsp({required bool skipRtsp, required bool reconnectingHttp}) {
  return skipRtsp || reconnectingHttp;
}

List<StreamDebugEntry> appendStreamDebug(
  List<StreamDebugEntry> current,
  StreamDebugEntry next, {
  int cap = streamDebugCap,
}) {
  if (current.isNotEmpty) {
    final last = current.last;
    if (last.level == next.level && last.message == next.message) return current;
  }
  final out = [...current, next];
  if (out.length <= cap) return out;
  return out.sublist(out.length - cap);
}

/// [filter] is `all`, `warning`, or `high`. Warning is warnings only; high is high alerts only.
List<StreamDebugEntry> filterStreamDebug(List<StreamDebugEntry> logs, String filter) {
  final newest = logs.reversed.toList();
  switch (filter) {
    case 'high':
      return newest.where((e) => e.level == StreamDebugLevel.high).toList();
    case 'warning':
      return newest.where((e) => e.level == StreamDebugLevel.warning).toList();
    default:
      return newest;
  }
}

({int all, int warning, int high}) streamDebugCounts(List<StreamDebugEntry> logs) {
  var warning = 0;
  var high = 0;
  for (final e in logs) {
    if (e.level == StreamDebugLevel.warning) warning++;
    if (e.level == StreamDebugLevel.high) high++;
  }
  return (all: logs.length, warning: warning, high: high);
}

StreamDebugStatus streamDebugStatusFor(List<StreamDebugEntry> logs) {
  if (logs.isEmpty) return StreamDebugStatus.idle;
  for (final e in logs.reversed) {
    if (e.level == StreamDebugLevel.high) return StreamDebugStatus.reconnecting;
    if (e.kind == StreamDebugKind.connecting) return StreamDebugStatus.reconnecting;
    if (e.kind == StreamDebugKind.ok) return StreamDebugStatus.active;
  }
  return StreamDebugStatus.idle;
}

String streamDebugStatusLabel(StreamDebugStatus status) {
  switch (status) {
    case StreamDebugStatus.active:
      return 'Active';
    case StreamDebugStatus.reconnecting:
      return 'Reconnecting';
    case StreamDebugStatus.idle:
      return 'Idle';
  }
}

String streamDebugLevelLabel(StreamDebugLevel level) {
  switch (level) {
    case StreamDebugLevel.high:
      return 'High alert';
    case StreamDebugLevel.warning:
      return 'Warning';
    case StreamDebugLevel.info:
      return 'Info';
  }
}

StreamDebugKind streamDebugKindFor(StreamDebugLevel level, {StreamDebugKind? kind}) {
  if (kind != null) return kind;
  if (level == StreamDebugLevel.info) return StreamDebugKind.ok;
  return StreamDebugKind.warn;
}

/// Strip user:password from RTSP/HTTP URLs for logs.
String sanitizeStreamUrl(String? url) {
  if (url == null || url.trim().isEmpty) return '';
  final raw = url.trim();
  final parsed = Uri.tryParse(raw);
  if (parsed != null && parsed.host.isNotEmpty) {
    return parsed.replace(userInfo: '').toString();
  }
  return raw.replaceFirst(RegExp(r'://[^/@]+@'), '://');
}

String formatStreamDebugCopy(List<StreamDebugEntry> logs) {
  final newest = logs.reversed.toList();
  return newest.map((e) {
    final h = e.at.hour.toString().padLeft(2, '0');
    final m = e.at.minute.toString().padLeft(2, '0');
    final s = e.at.second.toString().padLeft(2, '0');
    return '$h:$m:$s  ${streamDebugLevelLabel(e.level)}  ${e.message}';
  }).join('\n');
}

String streamDebugConnectingRtspMessage() => 'Connecting to the camera over RTSP.';

String streamDebugUsingStreamMessage(String stream) {
  final which = stream == 'sub' ? 'sub' : 'main';
  return 'Using the $which stream.';
}

String streamDebugResolutionMessage(int width, int height, String level) {
  if (width <= 0 || height <= 0) return 'Decoded video size is not available yet.';
  final band = level.isEmpty ? '' : ' ($level)';
  return 'Decoded ${width}×$height$band.';
}

String streamDebugStartedRtspMessage() => 'Live picture started from the camera (RTSP).';

String streamDebugStartedFmp4Message() => 'Live picture started from the VMS restream (fMP4).';

String streamDebugStartedHlsMessage() => 'Live picture started from HLS.';

String streamDebugStartedStreamMessage() => streamDebugStartedFmp4Message();

String streamDebugRtspTimeoutMessage(Duration timeout) {
  final secs = timeout.inMilliseconds / 1000;
  final shown = secs == secs.roundToDouble() ? secs.toStringAsFixed(0) : secs.toStringAsFixed(1);
  return 'The camera did not start on RTSP in $shown seconds, so the client switched to the VMS restream.';
}

String streamDebugHlsFallbackMessage() =>
    'The VMS restream failed, so the client is trying HLS.';

String streamDebugFailedUrlMessage(String sanitizedUrl) {
  if (sanitizedUrl.isEmpty) return 'The stream URL was missing.';
  return 'Failed URL: $sanitizedUrl';
}

String streamDebugNetSnapshotMessage(double netMbps, int liveTiles) {
  return 'PC network is ${netMbps.toStringAsFixed(1)} Mbps with $liveTiles live camera(s) on this wall.';
}

String streamDebugStallReconnectMessage() =>
    'The picture froze, so the client is reconnecting the current stream.';

String streamDebugEndedReconnectMessage() =>
    'The live stream ended unexpectedly, so the client is reconnecting.';

String streamDebugErrorReconnectMessage() =>
    'The player hit a connection error, so the client is reconnecting.';

String streamDebugRestreamGaveUpMessage() =>
    'The VMS fMP4 restream did not stay up, so the client is trying HLS.';

String streamDebugConstrainedWallMessage(int liveTiles) =>
    'This PC is using software decode (Auto/Performance) with $liveTiles cameras open, which can stall live video.';

String streamDebugLowNetMessage(double netMbps, int liveTiles, {required bool high}) {
  final net = netMbps.toStringAsFixed(1);
  if (high) {
    return 'PC network is about $net Mbps with $liveTiles cameras open — streams are probably not pulling video.';
  }
  return 'PC network is only $net Mbps with $liveTiles cameras open. If pictures look frozen, the client is not receiving enough video.';
}

(StreamDebugLevel, String)? streamDebugHealthNote({
  required double netMbps,
  required int liveTiles,
  required bool constrained,
}) {
  if (liveTiles < 2) return null;
  if (netMbps < 0.15) {
    return (StreamDebugLevel.high, streamDebugLowNetMessage(netMbps, liveTiles, high: true));
  }
  if (netMbps < 1) {
    return (StreamDebugLevel.warning, streamDebugLowNetMessage(netMbps, liveTiles, high: false));
  }
  if (constrained) {
    return (StreamDebugLevel.warning, streamDebugConstrainedWallMessage(liveTiles));
  }
  return null;
}
