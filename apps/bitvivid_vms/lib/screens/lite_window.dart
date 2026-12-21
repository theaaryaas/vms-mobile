import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import '../api/models.dart';
import '../api/vms_client.dart';
import '../playback/playback_logic.dart';
import '../playback/stream_policy.dart';
import '../theme.dart';
import '../widgets/app_chrome.dart';
import '../widgets/app_seg_bar.dart';
import '../widgets/brand.dart';
import '../widgets/live_player.dart';
import '../widgets/vms_drag.dart';

class LiteSession extends ChangeNotifier {
  LiteSession(Map<String, dynamic> payload) {
    dark = payload['dark'] != false;
    Midnight.dark = dark;
    final profile = '${payload['playbackProfile'] ?? 'auto'}';
    playbackProfile = playbackProfiles.contains(profile) ? profile : 'auto';
    defaultStream = migrateDefaultStream('${payload['defaultStream'] ?? ''}');
    cameraStreamOverride.addAll(parseCameraStreamOverrides('${payload['cameraStreamOverride'] ?? ''}'));
    title = '${payload['title'] ?? 'Lite'}';
    final cams = payload['cameras'];
    if (cams is List) {
      cameras = [
        for (final e in cams)
          if (e is Map) Camera.fromJson(Map<String, dynamic>.from(e)),
      ];
    }
    client = VmsClient(
      apiBase: '${payload['api'] ?? ''}',
      keycloakUrl: '${payload['keycloak'] ?? ''}',
      realm: '${payload['realm'] ?? ''}',
      clientId: '${payload['clientId'] ?? 'vmsfe'}',
      clientSecret: payload['secret']?.toString().isEmpty == true ? null : payload['secret']?.toString(),
    )..restoreSession(
        user: '${payload['user'] ?? ''}',
        access: payload['access']?.toString(),
        refresh: payload['refresh']?.toString(),
        expiresAtMs: (payload['expires'] as num?)?.toInt() ?? 0,
      );
    _dropPoll = Timer.periodic(const Duration(milliseconds: 250), (_) => _pollDrop());
    _prefsPoll = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_pollPrefs()));
  }

  Timer? _dropPoll;
  Timer? _prefsPoll;
  Timer? _qualityRetryTimer;
  int _lastDropTs = 0;
  String defaultStream = 'main';
  final Map<int, String> cameraStreamOverride = {};
  final StreamPolicy streamPolicy = StreamPolicy();

  Future<void> _pollDrop() async {
    try {
      final f = liteDropFile();
      if (!f.existsSync()) return;
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is! Map) return;
      final args = Map<String, dynamic>.from(decoded);
      final ts = (args['ts'] as num?)?.toInt() ?? 0;
      if (ts <= _lastDropTs) return;
      _lastDropTs = ts;
      await handleScreenDrop(args);
    } catch (_) {}
  }

  Future<void> _pollPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      final def = migrateDefaultStream(p.getString('defaultStream') ?? p.getString('streamSource'));
      final ov = parseCameraStreamOverrides(p.getString('cameraStreamOverride'));
      if (def == defaultStream && _sameOverrides(ov, cameraStreamOverride)) return;
      defaultStream = def;
      cameraStreamOverride
        ..clear()
        ..addAll(ov);
      _applyPrefsToTiles();
    } catch (_) {}
  }

  bool _sameOverrides(Map<int, String> a, Map<int, String> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }

  void _applyPrefsToTiles() {
    for (final t in tiles) {
      if (t.camera == null || t.mode != 'live') continue;
      final prev = t.source;
      final locked = t.sourceLocked;
      _fillResolved(t);
      if (t.source != prev || t.sourceLocked != locked) {
        t.notPlaying = false;
        t.qualityFailed = false;
        t.liveGen++;
      }
    }
    notifyListeners();
  }

  String resolvedStream(Camera cam) {
    return resolveLiveQuality(
      preferred: defaultStream,
      override: cameraStreamOverride[cam.id],
      remembered: streamPolicy.rememberedQuality(cam.id),
      rememberedAt: streamPolicy.rememberedAt(cam.id),
    );
  }

  void _fillResolved(TileSlot t) {
    final cam = t.camera;
    if (cam == null) return;
    final ov = cameraStreamOverride[cam.id];
    t.source = resolvedStream(cam);
    t.sourceLocked = ov != null;
    t.qualityReason = streamReason(
      active: t.source,
      override: ov,
      remembered: streamPolicy.rememberedQuality(cam.id),
      rememberedAt: streamPolicy.rememberedAt(cam.id),
    );
  }

  TileSlot _liveSlot(Camera cam) {
    final t = TileSlot(camera: cam, aspect: '16:9', mode: 'live');
    _fillResolved(t);
    return t;
  }

  void onTileQualityFailed(int i) {
    if (i < 0 || i >= tiles.length) return;
    final t = tiles[i];
    final cam = t.camera;
    if (cam == null || t.notPlaying) return;
    final now = DateTime.now();
    if (cameraStreamOverride[cam.id] != null) {
      t.qualityFailed = true;
      notifyListeners();
      return;
    }
    final next = streamPolicy.nextQuality(cameraId: cam.id, current: t.source, hasOverride: false, now: now);
    if (next != null) {
      streamPolicy.markSwitched(cam.id, now);
      streamPolicy.remember(cam.id, next, now);
      t.source = next;
      t.qualityReason = 'fallback';
      t.liveGen++;
      notifyListeners();
      return;
    }
    streamPolicy.markBothFailed(cam.id);
    t.notPlaying = true;
    _qualityRetryTimer ??= Timer.periodic(kQualityRetryBoth, (_) => _retryBothFailed());
    notifyListeners();
  }

  void onTileQualityHealthy(int i) {
    if (i < 0 || i >= tiles.length) return;
    final t = tiles[i];
    final cam = t.camera;
    if (cam == null) return;
    streamPolicy.reportSuccess(cam.id, t.source, DateTime.now());
    t.qualityFailed = false;
    t.notPlaying = false;
    notifyListeners();
  }

  void retryTileQuality(int i) {
    if (i < 0 || i >= tiles.length) return;
    final cam = tiles[i].camera;
    if (cam == null) return;
    streamPolicy.resetForRetry(cam.id);
    tiles[i].notPlaying = false;
    tiles[i].qualityFailed = false;
    _fillResolved(tiles[i]);
    tiles[i].liveGen++;
    notifyListeners();
  }

  void tryOtherPinnedQuality(int i) {
    if (i < 0 || i >= tiles.length) return;
    final cam = tiles[i].camera;
    if (cam == null) return;
    cameraStreamOverride[cam.id] = otherLiveQuality(tiles[i].source);
    streamPolicy.resetForRetry(cam.id);
    _fillResolved(tiles[i]);
    tiles[i].notPlaying = false;
    tiles[i].qualityFailed = false;
    tiles[i].liveGen++;
    unawaited(_persistOverrides());
    notifyListeners();
  }

  Future<void> _persistOverrides() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('cameraStreamOverride', encodeCameraStreamOverrides(cameraStreamOverride));
    } catch (_) {}
  }

  void _retryBothFailed() {
    var any = false;
    for (final t in tiles) {
      final cam = t.camera;
      if (!t.notPlaying || cam == null) continue;
      if (cameraStreamOverride[cam.id] != null) continue;
      streamPolicy.resetForRetry(cam.id);
      t.notPlaying = false;
      _fillResolved(t);
      t.liveGen++;
      any = true;
    }
    if (any) notifyListeners();
  }

  @override
  void dispose() {
    _dropPoll?.cancel();
    _prefsPoll?.cancel();
    _qualityRetryTimer?.cancel();
    super.dispose();
  }

  Future<bool> handleScreenDrop(Map<String, dynamic> args) async {
    final cams = <Camera>[];
    final raw = args['cameras'];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map) cams.add(Camera.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    if (cams.isEmpty) return false;
    var start = 0;
    try {
      final origin = await windowManager.getPosition();
      final size = await windowManager.getSize();
      final x = (args['x'] as num?)?.toDouble() ?? -1;
      final y = (args['y'] as num?)?.toDouble() ?? -1;
      if (x < origin.dx || y < origin.dy || x > origin.dx + size.width || y > origin.dy + size.height) {
        return false;
      }
      final localX = x - origin.dx;
      final localY = y - origin.dy - 88;
      if (localY >= 0 && size.height > 100) {
        final cellW = size.width / cols;
        final cellH = (size.height - 88) / rows;
        final c = (localX / cellW).floor().clamp(0, cols - 1);
        final r = (localY / cellH).floor().clamp(0, rows - 1);
        start = r * cols + c;
      }
    } catch (_) {}
    dropMany(cams, start);
    return true;
  }

  late final VmsClient client;
  String playbackProfile = 'auto';
  bool get isPlaybackConstrained => playbackConstrained(playbackProfile);
  bool dark = true;
  String title = 'Lite';
  List<Camera> cameras = [];
  int cols = 2;
  int rows = 2;
  List<TileSlot> tiles = List.generate(4, (_) => TileSlot());
  String filter = '';
  String idText = '';
  String status = 'Drop cameras, groups or folders from the main window';

  int get wallSize => cols * rows;

  void setLayout(int c, int r) {
    final assigned = [for (final t in tiles) if (!t.empty) t];
    cols = c.clamp(1, 6);
    rows = r.clamp(1, 6);
    tiles = List.generate(wallSize, (i) => i < assigned.length ? assigned[i] : TileSlot());
    notifyListeners();
  }

  void drop(int index, Camera cam) {
    if (cam.isOff) {
      status = '${cam.name} is offline';
      notifyListeners();
      return;
    }
    if (index < 0 || index >= tiles.length) return;
    tiles[index] = _liveSlot(cam);
    status = 'Playing ${cam.name}';
    notifyListeners();
  }

  void dropMany(List<Camera> incoming, [int start = 0]) {
    final live = incoming.where((c) => !c.isOff).toList();
    final used = tiles.where((t) => !t.empty).length;
    if (used + live.length > tiles.length) {
      final need = used + live.length;
      if (need <= 2) {
        setLayout(2, 1);
      } else if (need <= 4) {
        setLayout(2, 2);
      } else if (need <= 9) {
        setLayout(3, 3);
      } else {
        setLayout(4, 4);
      }
    }
    var i = start.clamp(0, tiles.length);
    for (final cam in live) {
      while (i < tiles.length && !tiles[i].empty) {
        i++;
      }
      if (i >= tiles.length) break;
      tiles[i] = _liveSlot(cam);
      i++;
    }
    status = live.isEmpty ? 'No live cameras in that drop' : 'Added ${live.length} camera(s)';
    notifyListeners();
  }

  void clear(int index) {
    if (index < 0 || index >= tiles.length) return;
    tiles[index] = TileSlot();
    notifyListeners();
  }

  void setFilter(String v) {
    filter = v;
    notifyListeners();
  }

  void addById(String raw) {
    final id = int.tryParse(raw.trim());
    if (id == null) {
      status = 'Enter a numeric camera id';
      notifyListeners();
      return;
    }
    Camera? cam;
    for (final c in cameras) {
      if (c.id == id) cam = c;
    }
    if (cam == null) {
      status = 'Camera $id is not in the catalog sent from the main window';
      notifyListeners();
      return;
    }
    dropMany([cam]);
  }
}

class LiteLiveApp extends StatelessWidget {
  const LiteLiveApp({super.key, required this.payload});
  final Map<String, dynamic> payload;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => LiteSession(payload),
      child: Consumer<LiteSession>(
        builder: (_, s, __) {
          Midnight.apply(darkMode: s.dark, themeId: 0);
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'BitVivid ${s.title}',
            themeAnimationDuration: Duration.zero,
            themeMode: s.dark ? ThemeMode.dark : ThemeMode.light,
            theme: midnightTheme(dark: false, themeId: 0),
            darkTheme: midnightTheme(dark: true, themeId: 0),
            home: const AppChrome(
              titleContent: LiteTitleBar(),
              child: LiteLiveShell(),
            ),
          );
        },
      ),
    );
  }
}

class LiteTitleBar extends StatelessWidget {
  const LiteTitleBar({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<LiteSession>();
    return DragToMoveArea(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTap: () async {
          if (await windowManager.isMaximized()) {
            await windowManager.unmaximize();
          } else {
            await windowManager.maximize();
          }
        },
        child: Row(
          children: [
            const BrandLogo(height: 16),
            const SizedBox(width: 10),
            Text(
              'BitVivid ${s.title}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const Expanded(child: SizedBox.expand()),
          ],
        ),
      ),
    );
  }
}

class LiteLiveShell extends StatelessWidget {
  const LiteLiveShell({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<LiteSession>();
    return ColoredBox(
      color: Midnight.bg,
      child: Scaffold(
        backgroundColor: Midnight.bg,
        body: Column(
          children: [
            Material(
              color: Midnight.chrome,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Row(
                  children: [
                    Text(s.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 12),
                    AppSegBar(
                      expanded: false,
                      labels: const ['1×1', '1|1', '2×2', '3×3', '4×4'],
                      selectedIndex: () {
                        const layouts = [(1, 1), (2, 1), (2, 2), (3, 3), (4, 4)];
                        return layouts.indexWhere((e) => s.cols == e.$1 && s.rows == e.$2);
                      }(),
                      onSelected: (i) {
                        const layouts = [(1, 1), (2, 1), (2, 2), (3, 3), (4, 4)];
                        s.setLayout(layouts[i].$1, layouts[i].$2);
                      },
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 120,
                      height: 32,
                      child: TextField(
                        onChanged: (v) => s.idText = v,
                        onSubmitted: s.addById,
                        decoration: const InputDecoration(isDense: true, hintText: 'Camera id'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    FilledButton(
                      onPressed: () => s.addById(s.idText),
                      child: const Text('Add'),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(s.status, style: TextStyle(color: Midnight.muted, fontSize: 12)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    for (var r = 0; r < s.rows; r++)
                      Expanded(
                        child: Row(
                          children: [
                            for (var c = 0; c < s.cols; c++)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: _Pane(index: r * s.cols + c),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pane extends StatelessWidget {
  const _Pane({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<LiteSession>();
    if (index >= s.tiles.length) return const SizedBox.shrink();
    final tile = s.tiles[index];
    return DragTarget<Camera>(
        onAcceptWithDetails: (d) => s.drop(index, d.data),
        builder: (_, cand, __) {
          if (tile.empty || tile.camera == null) {
            return DecoratedBox(
              decoration: BoxDecoration(
                color: Midnight.tile,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cand.isNotEmpty ? Midnight.primary : Midnight.line),
              ),
              child: Stack(
                children: [
                  const Center(
                    child: Text('Drop from main window', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Opacity(
                      opacity: 0.28,
                      child: Image.asset('assets/brand/weblogo.png', height: 22),
                    ),
                  ),
                ],
              ),
            );
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (tile.notPlaying)
                  ColoredBox(
                    color: Midnight.tile,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Not playing', style: TextStyle(color: Midnight.muted, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          FilledButton(onPressed: () => s.retryTileQuality(index), child: const Text('Retry')),
                        ],
                      ),
                    ),
                  )
                else
                  LivePlayer(
                    key: ValueKey('lite-os-${tile.camera!.id}-$index-${tile.source}-${tile.liveGen}'),
                    camera: tile.camera!,
                    stream: tile.source,
                    client: s.client,
                    aspect: '16:9',
                    watermark: true,
                    constrained: s.isPlaybackConstrained,
                    allowAutoQualitySwitch: s.cameraStreamOverride[tile.camera!.id] == null,
                    onQualityFailed: () => s.onTileQualityFailed(index),
                    onQualityHealthy: () => s.onTileQualityHealthy(index),
                  ),
                if (tile.qualityFailed && s.cameraStreamOverride[tile.camera!.id] != null)
                  ColoredBox(
                    color: Midnight.tile.withValues(alpha: 0.55),
                    child: Center(
                      child: FilledButton(
                        onPressed: () => s.tryOtherPinnedQuality(index),
                        child: Text(tile.source == 'sub' ? 'Try Main' : 'Try Sub'),
                      ),
                    ),
                  ),
                Positioned(
                  left: 8,
                  top: 8,
                  child: Text(
                    '${tile.camera!.name} · ${tile.source == 'sub' ? 'Sub' : 'Main'}',
                    style: const TextStyle(fontWeight: FontWeight.w700, shadows: [Shadow(blurRadius: 6)]),
                  ),
                ),
                Positioned(
                  right: 4,
                  top: 4,
                  child: IconButton(
                    tooltip: 'Remove feed',
                    onPressed: () => s.clear(index),
                    icon: const Icon(Icons.close, size: 16),
                  ),
                ),
              ],
            ),
          );
        },
    );
  }
}
