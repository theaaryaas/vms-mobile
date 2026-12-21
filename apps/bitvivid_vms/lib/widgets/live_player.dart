import 'dart:async';
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../api/vms_client.dart';
import '../playback/playback_logic.dart';
import '../playback/stream_debug.dart';
import '../playback/stream_policy.dart';
import '../theme.dart';

class LiveFrames {
  static final Map<String, Player> _players = {};

  static void attach(String playerKey, Player player) => _players[playerKey] = player;

  static void detach(String playerKey, Player player) {
    if (_players[playerKey] == player) _players.remove(playerKey);
  }

  static Future<Uint8List?> grab(String playerKey) async {
    final p = _players[playerKey];
    if (p == null) return null;
    return p.screenshot(format: 'image/jpeg');
  }

  static Future<void> seekBack(String playerKey, int seconds) async {
    final p = _players[playerKey];
    if (p == null) return;
    final pos = p.state.position;
    var target = pos - Duration(seconds: seconds);
    if (target.isNegative) target = Duration.zero;
    await p.seek(target);
  }

  static Future<void> seekFraction(String playerKey, double t) async {
    final p = _players[playerKey];
    if (p == null) return;
    final d = p.state.duration;
    if (d.inMilliseconds <= 0) return;
    await p.seek(Duration(milliseconds: (d.inMilliseconds * t.clamp(0.0, 1.0)).round()));
  }

  static Future<void> setPlaying(String playerKey, bool play) async {
    final p = _players[playerKey];
    if (p == null) return;
    if (play) {
      await p.play();
    } else {
      await p.pause();
    }
  }

  static Future<void> seekDayFraction(String playerKey, double t) async {
    final p = _players[playerKey];
    if (p == null) return;
    final want = Duration(milliseconds: (86400 * 1000 * t.clamp(0.0, 1.0)).round());
    final d = p.state.duration;
    if (d.inMilliseconds > 0 && want > d) {
      await p.seek(d);
      return;
    }
    await p.seek(want);
  }

  static Future<void> seekTo(String playerKey, Duration pos) async {
    final p = _players[playerKey];
    if (p == null) return;
    var want = pos;
    if (want.isNegative) want = Duration.zero;
    final d = p.state.duration;
    if (d.inMilliseconds > 0 && want > d) want = d;
    await p.seek(want);
  }

  static Future<void> seekMany(Iterable<String> ids, double t) async {
    await Future.wait(ids.map((id) => seekDayFraction(id, t)));
  }

  static Future<void> seekManyTo(Iterable<String> ids, Duration pos) async {
    await Future.wait(ids.map((id) => seekTo(id, pos)));
  }

  static Future<void> setPlayingMany(Iterable<String> ids, bool play) async {
    await Future.wait(ids.map((id) => setPlaying(id, play)));
  }

  static Future<void> setRate(String playerKey, double rate) async {
    final p = _players[playerKey];
    if (p == null) return;
    await p.setRate(clampPlaybackRate(rate));
  }

  static Future<void> setMuted(String playerKey, bool muted) async {
    final p = _players[playerKey];
    if (p == null) return;
    await p.setVolume(muted ? 0 : 100);
  }

  static bool isMuted(String playerKey) => (_players[playerKey]?.state.volume ?? 100) < 1;

  static final Map<String, TransformationController> _zoom = {};

  static void attachZoom(String playerKey, TransformationController c) => _zoom[playerKey] = c;

  static void detachZoom(String playerKey, TransformationController c) {
    if (_zoom[playerKey] == c) _zoom.remove(playerKey);
  }

  static void zoomBy(String playerKey, double factor) {
    final c = _zoom[playerKey];
    if (c == null) return;
    final scale = c.value.getMaxScaleOnAxis();
    final next = (scale * factor).clamp(1.0, 8.0);
    if ((next - scale).abs() < 0.01) return;
    c.value = Matrix4.identity()..scale(next);
  }

  static void resetZoom(String playerKey) {
    final c = _zoom[playerKey];
    if (c == null) return;
    c.value = Matrix4.identity();
  }

  static Duration positionOf(String playerKey) => _players[playerKey]?.state.position ?? Duration.zero;

  static bool isPlaying(String playerKey) => _players[playerKey]?.state.playing ?? false;

  static Future<void> disposeAll() async {
    final players = _players.values.toList();
    _players.clear();
    for (final player in players) {
      try {
        await player.dispose();
      } catch (_) {}
    }
  }
}

/// Live: camera RTSP, then go2rtc fMP4 (same HTTPS restream Chrome/MSE uses).
/// MPEG-TS HLS is only used when the VMS has no `stream.mp4` URL.
class LivePlayer extends StatefulWidget {
  const LivePlayer({
    super.key,
    required this.camera,
    required this.stream,
    required this.client,
    this.vod = false,
    this.vodStart,
    this.vodEnd,
    this.aspect = 'fill',
    this.watermark = false,
    this.rtspTimeout = const Duration(milliseconds: 1500),
    this.compactOverlay = false,
    this.showMetaBadges = true,
    this.rate = 1,
    this.constrained = false,
    this.debugEnabled = false,
    this.onStreamMeta,
    this.onDebug,
    this.debugNetMbps,
    this.debugLiveTiles,
    this.allowAutoQualitySwitch = false,
    this.onQualityFailed,
    this.onQualityHealthy,
  });

  final Camera camera;
  final String stream;
  final VmsClient client;
  final bool vod;
  final int? vodStart;
  final int? vodEnd;
  final String aspect;
  final bool watermark;
  final Duration rtspTimeout;
  final bool compactOverlay;
  final bool showMetaBadges;
  final double rate;
  /// Weak PC / RDP: software decode + tiny live-RTSP cache. HTTP/VOD still use a buffer.
  final bool constrained;
  final bool debugEnabled;
  final void Function(String resolution, String protocol)? onStreamMeta;
  final void Function(StreamDebugLevel level, String message, bool includeHealth, StreamDebugKind kind)? onDebug;
  final double Function()? debugNetMbps;
  final int Function()? debugLiveTiles;
  /// When true the parent may switch Main/Sub once. Failure is still reported.
  final bool allowAutoQualitySwitch;
  final VoidCallback? onQualityFailed;
  final VoidCallback? onQualityHealthy;

  @override
  State<LivePlayer> createState() => _LivePlayerState();
}

enum _PlayMode { rtsp, httpLive, vod }

class _LivePlayerState extends State<LivePlayer> {
  static const _liveBuffer = 16 * 1024 * 1024;
  static const _liveBackBytes = 4 * 1024 * 1024;
  static const _vodBuffer = 32 * 1024 * 1024;

  late final Player _player;
  late final VideoController _video;
  final TransformationController _zoom = TransformationController();
  StreamSubscription<String>? _errors;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _completedSub;
  StreamSubscription<int?>? _widthSub;
  StreamSubscription<int?>? _heightSub;
  Timer? _watchdog;
  Timer? _hintTimer;
  Timer? _stallTimer;
  Timer? _netTimer;
  Timer? _firstFrameFail;
  Timer? _healthyTimer;
  final List<DateTime> _qualityStalls = [];
  bool _qualityFailedReported = false;
  bool _hls = false;
  bool _mp4 = false;
  bool _skipRtsp = false;
  int _mp4Tries = 0;
  int _vodWindow = 0;
  int _openGen = 0;
  DateTime? _lastVodRetry;
  DateTime? _lastReconnect;
  DateTime? _openedAt;
  DateTime? _lastProgress;
  Duration _lastPos = Duration.zero;
  bool _stallTickBusy = false;
  bool _started = false;
  bool _isPlaying = false;
  int _videoW = 0;
  int _videoH = 0;
  String _label = 'Connecting RTSP…';

  @override
  void initState() {
    super.initState();
    _player = Player(
      configuration: PlayerConfiguration(
        bufferSize: widget.vod ? _vodBuffer : _liveBuffer,
        protocolWhitelist: const ['udp', 'rtp', 'rtsp', 'tcp', 'tls', 'data', 'file', 'http', 'https', 'crypto'],
      ),
    );
    _video = VideoController(_player);
    _errors = _player.stream.error.listen(_onError);
    _playingSub = _player.stream.playing.listen((on) {
      _isPlaying = on;
      _maybeStarted();
    });
    if (!widget.vod) {
      _completedSub = _player.stream.completed.listen(_onCompleted);
      _stallTimer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_tickStall()));
      _netTimer = Timer.periodic(const Duration(seconds: 10), (_) => _noteNet());
    }
    _widthSub = _player.stream.width.listen((w) {
      _onVideoSize(w: w ?? 0);
    });
    _heightSub = _player.stream.height.listen((h) {
      _onVideoSize(h: h ?? 0);
    });
    LiveFrames.attach(widget.camera.playerKey, _player);
    LiveFrames.attachZoom(widget.camera.playerKey, _zoom);
    unawaited(_open());
  }

  @override
  void didUpdateWidget(covariant LivePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.camera.playerKey != widget.camera.playerKey ||
        oldWidget.stream != widget.stream ||
        oldWidget.vod != widget.vod ||
        oldWidget.vodStart != widget.vodStart ||
        oldWidget.vodEnd != widget.vodEnd ||
        oldWidget.client.apiBase != widget.client.apiBase ||
        oldWidget.constrained != widget.constrained) {
      _hls = false;
      _mp4 = false;
      _skipRtsp = false;
      _mp4Tries = 0;
      _vodWindow = 0;
      _lastVodRetry = null;
      _started = false;
      LiveFrames.detach(oldWidget.camera.playerKey, _player);
      LiveFrames.detachZoom(oldWidget.camera.playerKey, _zoom);
      LiveFrames.attach(widget.camera.playerKey, _player);
      LiveFrames.attachZoom(widget.camera.playerKey, _zoom);
      unawaited(_open());
    } else if (oldWidget.rate != widget.rate) {
      unawaited(_player.setRate(clampPlaybackRate(widget.rate)));
    }
  }

  String? get _rtsp => widget.client.rtspExact(widget.camera, widget.stream);

  String? get _hlsUrl => widget.client.hlsUrl(widget.camera, widget.stream);

  String? get _mp4Url => widget.client.restreamUrl(widget.camera, widget.stream);

  String? get _vodUrl {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    var start = widget.vodStart ?? now - 30;
    var end = widget.vodEnd ?? now;
    if (end <= start) end = start + 60;
    if (_vodWindow == 1) {
      start = end;
      end = start + 3600;
    } else if (_vodWindow >= 2) {
      final orig = widget.vodStart ?? start;
      start = orig - 3600;
      end = orig;
    }
    if (end <= start) end = start + 60;
    if (end > now + 30) end = now + 30;
    return widget.client.vodUrl(widget.camera, start: start, end: end);
  }

  void _onVideoSize({int? w, int? h}) {
    final before = _resolutionLabel;
    if (w != null) _videoW = w;
    if (h != null) _videoH = h;
    _maybeStarted();
    if (!mounted || !_started) return;
    if (_resolutionLabel != before) setState(() {});
    _notifyMeta();
  }

  void _notifyMeta() {
    final cb = widget.onStreamMeta;
    if (cb == null) return;
    final res = _started ? _resolutionLabel : '';
    final proto = _started ? _label : '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      cb(res, proto);
    });
  }

  String get _resolutionLabel => streamLevelLabel(_videoH);

  void _maybeStarted() {
    if (_started || !_isPlaying) return;
    if (_videoW <= 0 && _videoH <= 0) return;
    _watchdog?.cancel();
    _hintTimer?.cancel();
    if (!mounted) return;
    _lastProgress = DateTime.now();
    _lastPos = _player.state.position;
    setState(() {
      _started = true;
      _label = widget.vod ? 'recording' : ((_mp4 || _hls) ? 'Stream' : 'RTSP');
    });
    _firstFrameFail?.cancel();
    _qualityFailedReported = false;
    _healthyTimer?.cancel();
    if (!widget.vod) {
      _healthyTimer = Timer(kQualityHealthyReset, () {
        if (!mounted || !_started) return;
        widget.onQualityHealthy?.call();
      });
      _note(
        StreamDebugLevel.info,
        _hls
            ? streamDebugStartedHlsMessage()
            : _mp4
                ? streamDebugStartedFmp4Message()
                : streamDebugStartedRtspMessage(),
        kind: StreamDebugKind.ok,
      );
      final level = _resolutionLabel;
      if (_videoW > 0 && _videoH > 0) {
        _note(
          StreamDebugLevel.info,
          streamDebugResolutionMessage(_videoW, _videoH, level),
          kind: StreamDebugKind.ok,
        );
      }
    }
    _notifyMeta();
  }

  void _note(
    StreamDebugLevel level,
    String message, {
    bool health = false,
    StreamDebugKind? kind,
  }) {
    if (!mounted || !widget.debugEnabled) return;
    widget.onDebug?.call(
      level,
      message,
      health,
      streamDebugKindFor(level, kind: kind),
    );
  }

  void _noteNet() {
    if (!mounted || !widget.debugEnabled || widget.vod || !_started) return;
    final net = widget.debugNetMbps?.call() ?? 0;
    final tiles = widget.debugLiveTiles?.call() ?? 0;
    _note(StreamDebugLevel.info, streamDebugNetSnapshotMessage(net, tiles), kind: StreamDebugKind.ok);
  }

  bool _isCurrentOpen(int gen) => mounted && gen == _openGen;

  Future<void> _reconnectLive({String reason = 'stall'}) async {
    if (!mounted || widget.vod) return;
    final now = DateTime.now();
    if (_lastReconnect != null && now.difference(_lastReconnect!) < const Duration(seconds: 2)) {
      return;
    }
    _lastReconnect = now;
    _skipRtsp = true;
    _note(StreamDebugLevel.high, _reconnectMessage(reason), health: true, kind: StreamDebugKind.warn);
    _started = false;
    _label = 'Reconnecting…';
    if (mounted) setState(() {});
    if (_hls) {
      await _openHls(force: true);
      return;
    }
    if (_mp4 || _mp4Url != null) {
      await _tryRestream();
      return;
    }
    await _openHls(force: true);
  }

  String _reconnectMessage(String reason) {
    switch (reason) {
      case 'ended':
        return streamDebugEndedReconnectMessage();
      case 'error':
        return streamDebugErrorReconnectMessage();
      case 'restream':
        return streamDebugRestreamGaveUpMessage();
      default:
        return streamDebugStallReconnectMessage();
    }
  }

  Future<void> _tickStall() async {
    if (!mounted || widget.vod || !_started || _stallTickBusy) return;
    if (!_isPlaying) return;
    final opened = _openedAt;
    if (opened != null && DateTime.now().difference(opened) < const Duration(seconds: 3)) {
      return;
    }
    _stallTickBusy = true;
    try {
      final pos = _player.state.position;
      var progressed = pos > _lastPos;
      _lastPos = pos;
      if (!progressed) {
        final platform = _player.platform;
        if (platform is NativePlayer) {
          try {
            final fpsRaw = await platform.getProperty('estimated-vf-fps', waitForInitialization: false);
            if (!mounted || !_started) return;
            final fps = double.tryParse(fpsRaw) ?? 0;
            progressed = fps > 0.5;
          } catch (_) {}
        }
      }
      if (progressed) {
        _lastProgress = DateTime.now();
        return;
      }
      final last = _lastProgress ?? _openedAt ?? DateTime.now();
      if (liveStallTimedOut(last, DateTime.now())) {
        _noteQualityStall();
        unawaited(_reconnectLive(reason: 'stall'));
      }
    } finally {
      _stallTickBusy = false;
    }
  }

  void _onCompleted(bool done) {
    if (!done || !mounted || widget.vod) return;
    unawaited(_reconnectLive(reason: 'ended'));
  }

  Future<void> _applyPlayerProps(_PlayMode mode) async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    try {
      await platform.waitForPlayerInitialization.timeout(const Duration(seconds: 2));
      Future<void> set(String key, String value) =>
          platform.setProperty(key, value, waitForInitialization: false);
      await set('cache-on-disk', 'no');
      await set('cache-pause', 'no');
      await set('hwdec', widget.constrained ? 'no' : 'auto-copy');
      await set('demuxer-lavf-o', 'fflags=+discardcorrupt+genpts');
      switch (mode) {
        case _PlayMode.vod:
          await set('network-timeout', '30');
          await set('aid', 'auto');
          await set('audio', 'auto');
          await set('cache', 'yes');
          await set('untimed', 'no');
          await set('framedrop', 'decoder');
          await set('demuxer-max-bytes', '$_vodBuffer');
          await set('demuxer-max-back-bytes', '$_vodBuffer');
        case _PlayMode.httpLive:
          await set('network-timeout', '2');
          await set('aid', 'no');
          await set('audio', 'no');
          await set('cache', 'yes');
          await set('cache-secs', '4');
          await set('untimed', 'no');
          await set('framedrop', 'vo');
          await set('demuxer-max-bytes', '$_liveBuffer');
          await set('demuxer-max-back-bytes', '$_liveBackBytes');
        case _PlayMode.rtsp:
          await set('network-timeout', '2');
          await set('rtsp-transport', 'tcp');
          await set('aid', 'no');
          await set('audio', 'no');
          await set('profile', 'low-latency');
          await set('framedrop', 'vo');
          if (widget.constrained) {
            await set('cache', 'no');
            await set('demuxer-max-bytes', '512KiB');
            await set('untimed', 'yes');
          } else {
            await set('cache', 'yes');
            await set('cache-secs', '2');
            await set('untimed', 'no');
            await set('demuxer-max-bytes', '$_liveBuffer');
            await set('demuxer-max-back-bytes', '$_liveBackBytes');
          }
      }
    } catch (_) {}
  }

  void _armFirstFrameFail() {
    _firstFrameFail?.cancel();
    _healthyTimer?.cancel();
    _qualityFailedReported = false;
    _qualityStalls.clear();
    if (widget.vod) return;
    _firstFrameFail = Timer(kQualityFirstFrame, () {
      if (!mounted || _started || widget.vod) return;
      _reportQualityFailed();
    });
  }

  void _noteQualityStall() {
    if (widget.vod) return;
    _healthyTimer?.cancel();
    final now = DateTime.now();
    _qualityStalls.removeWhere((t) => now.difference(t) > kQualityStallWindow);
    _qualityStalls.add(now);
    if (_qualityStalls.length >= kQualityStallsToFail) {
      _reportQualityFailed();
    }
  }

  void _reportQualityFailed() {
    if (_qualityFailedReported || widget.vod) return;
    _qualityFailedReported = true;
    widget.onQualityFailed?.call();
  }

  Future<void> _open() async {
    final gen = ++_openGen;
    _watchdog?.cancel();
    _hintTimer?.cancel();
    _armFirstFrameFail();
    _isPlaying = false;
    _started = false;
    _videoW = 0;
    _videoH = 0;
    _openedAt = DateTime.now();
    _lastProgress = _openedAt;
    _lastPos = Duration.zero;
    _notifyMeta();
    _mp4Tries = 0;
    final headers = widget.client.mediaHeaders;
    if (widget.vod) {
      final vod = _vodUrl;
      if (vod == null) {
        _label = 'No recording URL (missing group)';
        if (mounted) setState(() {});
        return;
      }
      await _applyPlayerProps(_PlayMode.vod);
      if (!_isCurrentOpen(gen)) return;
      _hls = true;
      _label = _vodWindow == 0 ? 'Loading recording…' : 'Retrying shorter recording window…';
      if (mounted) setState(() {});
      _player.open(Media(vod, httpHeaders: headers));
      unawaited(_player.setRate(clampPlaybackRate(widget.rate)));
      _watchdog = Timer(Duration(seconds: _vodWindow == 0 ? 25 : 15), () {
        if (!mounted || _started) return;
        _retryVodWindow();
      });
      return;
    }
    final rtsp = _rtsp;
    final skip = shouldSkipRtsp(skipRtsp: _skipRtsp, reconnectingHttp: _mp4 || _hls);
    if (!_hls && !_mp4 && rtsp != null && !skip) {
      await _applyPlayerProps(_PlayMode.rtsp);
      if (!_isCurrentOpen(gen)) return;
      _label = 'Connecting RTSP…';
      if (mounted) setState(() {});
      _note(StreamDebugLevel.info, streamDebugUsingStreamMessage(widget.stream), kind: StreamDebugKind.connecting);
      _note(StreamDebugLevel.info, streamDebugConnectingRtspMessage(), kind: StreamDebugKind.connecting);
      _player.open(Media(rtsp, httpHeaders: headers));
      _hintTimer = Timer(const Duration(seconds: 1), () {
        if (!mounted || _started || _mp4 || _hls) return;
        setState(() => _label = 'Reconnecting…');
      });
      _watchdog = Timer(widget.rtspTimeout, () {
        if (!_started && gen == _openGen) unawaited(_tryRestream());
      });
      return;
    }
    await _tryRestream();
  }

  bool _isBenignDecodeNoise(String err) {
    final e = err.toLowerCase();
    return e.contains('nal unit') ||
        e.contains('invalid nal') ||
        e.contains('hevc') ||
        e.contains('non-existing pps') ||
        e.contains('error while decoding');
  }

  void _onError(String err) {
    if (!mounted) return;
    if (_isBenignDecodeNoise(err)) return;
    if (widget.vod) {
      if (!_started) _retryVodWindow();
      return;
    }
    if (_started) {
      unawaited(_reconnectLive(reason: 'error'));
      return;
    }
    if (!_mp4 && !_hls) {
      _skipRtsp = true;
      setState(() => _label = 'Reconnecting…');
      unawaited(_tryRestream());
      return;
    }
    if (_mp4) {
      _retryRestream();
      return;
    }
    unawaited(_reconnectLive(reason: 'error'));
  }

  void _retryVodWindow() {
    if (!mounted || _started || !widget.vod) return;
    if (_vodWindow >= 2) {
      _watchdog?.cancel();
      setState(() => _label = 'Recording failed');
      return;
    }
    final now = DateTime.now();
    if (_lastVodRetry != null && now.difference(_lastVodRetry!) < const Duration(seconds: 2)) {
      return;
    }
    _lastVodRetry = now;
    _watchdog?.cancel();
    _vodWindow++;
    unawaited(_open());
  }

  Future<void> _tryRestream() async {
    if (_hls) {
      await _openHls(force: true);
      return;
    }
    final gen = _openGen;
    final mp4 = _mp4Url;
    if (mp4 == null) {
      await _openHls(force: true);
      return;
    }
    _skipRtsp = true;
    final firstHttp = !_mp4;
    await _applyPlayerProps(_PlayMode.httpLive);
    if (!_isCurrentOpen(gen) || _hls) return;
    _mp4 = true;
    _started = false;
    _isPlaying = false;
    _videoW = 0;
    _videoH = 0;
    _openedAt = DateTime.now();
    _label = 'Falling back to stream…';
    _note(StreamDebugLevel.info, streamDebugUsingStreamMessage(widget.stream), kind: StreamDebugKind.connecting);
    if (firstHttp) {
      _note(StreamDebugLevel.warning, streamDebugRtspTimeoutMessage(widget.rtspTimeout));
      final failed = sanitizeStreamUrl(_rtsp);
      if (failed.isNotEmpty) {
        _note(StreamDebugLevel.warning, streamDebugFailedUrlMessage(failed));
      }
    }
    _player.open(Media(mp4, httpHeaders: widget.client.mediaHeaders));
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 8), () {
      if (!_started && gen == _openGen) _retryRestream();
    });
    if (mounted) setState(() {});
  }

  void _retryRestream() {
    if (!mounted || _started || _hls) return;
    if (_mp4Tries >= 2) {
      _mp4 = false;
      unawaited(_openHls(force: true));
      return;
    }
    _mp4Tries++;
    _mp4 = false;
    unawaited(_tryRestream());
  }

  Future<void> _openHls({bool force = false}) async {
    if (_hls && !force) return;
    if (!force && _mp4Url != null) return;
    final gen = _openGen;
    final hls = _hlsUrl;
    if (hls == null) {
      if (mounted) {
        setState(() => _label = _rtsp == null && _mp4Url == null ? 'No stream URL' : 'Stream failed');
      }
      return;
    }
    _skipRtsp = true;
    await _applyPlayerProps(_PlayMode.httpLive);
    if (!_isCurrentOpen(gen)) return;
    _hls = true;
    _mp4 = false;
    _started = false;
    _isPlaying = false;
    _videoW = 0;
    _videoH = 0;
    _openedAt = DateTime.now();
    _label = 'Trying stream…';
    _note(StreamDebugLevel.warning, streamDebugHlsFallbackMessage());
    final failed = sanitizeStreamUrl(_mp4Url ?? _rtsp);
    if (failed.isNotEmpty) {
      _note(StreamDebugLevel.warning, streamDebugFailedUrlMessage(failed));
    }
    _player.open(Media(hls, httpHeaders: widget.client.mediaHeaders));
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 12), () {
      if (mounted && !_started && gen == _openGen) unawaited(_reconnectLive(reason: 'error'));
    });
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _openGen++;
    _watchdog?.cancel();
    _hintTimer?.cancel();
    _stallTimer?.cancel();
    _netTimer?.cancel();
    _firstFrameFail?.cancel();
    _healthyTimer?.cancel();
    _errors?.cancel();
    _playingSub?.cancel();
    _completedSub?.cancel();
    _widthSub?.cancel();
    _heightSub?.cancel();
    LiveFrames.detach(widget.camera.playerKey, _player);
    LiveFrames.detachZoom(widget.camera.playerKey, _zoom);
    _zoom.dispose();
    _player.dispose();
    super.dispose();
  }

  double? get _ratio {
    switch (widget.aspect) {
      case '16:9':
        return 16 / 9;
      case '4:3':
        return 4 / 3;
      case '1:1':
        return 1;
      case '9:16':
        return 9 / 16;
      case '3:2':
        return 3 / 2;
      default:
        return null;
    }
  }

  Widget _metaPills() {
    return IgnorePointer(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_resolutionLabel.isNotEmpty) ...[
            FeedPill(
              label: _resolutionLabel,
              background: Midnight.infoContainer,
              foreground: Midnight.onInfoContainer,
              compact: widget.compactOverlay,
            ),
            const SizedBox(width: 4),
          ],
          FeedPill(
            label: _label,
            background: Midnight.tertiaryContainer,
            foreground: Midnight.onTertiaryContainer,
            compact: widget.compactOverlay,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final video = Video(
      controller: _video,
      fill: Midnight.tile,
      fit: _ratio == null ? BoxFit.cover : BoxFit.contain,
      controls: NoVideoControls,
    );
    Widget zoomed(Widget child) {
      return InteractiveViewer(
        transformationController: _zoom,
        minScale: 1,
        maxScale: 8,
        panEnabled: true,
        scaleEnabled: true,
        child: child,
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: Midnight.tile,
          child: GestureDetector(
            onDoubleTap: () => LiveFrames.resetZoom(widget.camera.playerKey),
            child: _ratio == null
                ? zoomed(video)
                : Center(child: AspectRatio(aspectRatio: _ratio!, child: zoomed(video))),
          ),
        ),
        if (!_started)
          ColoredBox(
            color: Midnight.tile,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(height: 10),
                  Text(_label, style: TextStyle(color: Midnight.muted, fontSize: 11)),
                ],
              ),
            ),
          )
        else if (widget.showMetaBadges)
          Positioned(
            left: 8,
            bottom: 8,
            child: _metaPills(),
          ),
        if (widget.watermark)
          Positioned(
            right: 10,
            bottom: 10,
            child: Opacity(
              opacity: 0.35,
              child: Image.asset('assets/brand/weblogo.png', height: 28, filterQuality: FilterQuality.medium),
            ),
          ),
      ],
    );
  }
}
