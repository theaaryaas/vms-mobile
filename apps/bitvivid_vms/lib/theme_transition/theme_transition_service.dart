import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/app_chrome.dart';
import 'effect_math.dart';
import 'ink_constants.dart';
import 'ink_engine.dart';
import 'origin_tracker.dart';
import 'snapshot_capture.dart';
import 'theme_transition_controller.dart';
import 'theme_transition_settings.dart';
import 'theme_transition_trace.dart';
import 'windows_bridge.dart';

class _ThemeRequest {
  const _ThemeRequest({
    required this.id,
    required this.dark,
    required this.themeId,
    required this.origin,
    required this.persist,
    required this.preview,
    required this.followSystem,
    required this.source,
  });

  final int id;
  final bool dark;
  final int? themeId;
  final Offset? origin;
  final bool persist;
  final bool preview;
  final bool followSystem;
  final String source;
}

bool shouldSkipThemeAnimation({
  required ThemeTransitionPrefs prefs,
  required bool disableAnimations,
  required bool highContrast,
  required bool osAnimationsEnabled,
  required bool osHighContrast,
  required bool remoteSession,
  required bool minimized,
  required bool visible,
}) {
  if (prefs.effect == ThemeTransitionEffect.none) return true;
  if (disableAnimations || highContrast) return true;
  if (!osAnimationsEnabled || osHighContrast || remoteSession) return true;
  if (minimized || !visible) return true;
  return false;
}

ThemeTransitionKind kindForEffect(ThemeTransitionEffect effect) {
  return switch (effect) {
    ThemeTransitionEffect.liquidInk => ThemeTransitionKind.ink,
    ThemeTransitionEffect.fade => ThemeTransitionKind.fade,
    ThemeTransitionEffect.directionalWipe => ThemeTransitionKind.wipe,
    ThemeTransitionEffect.circularReveal => ThemeTransitionKind.circular,
    ThemeTransitionEffect.frostGlass => ThemeTransitionKind.frost,
    ThemeTransitionEffect.gradientSweep => ThemeTransitionKind.sweep,
    ThemeTransitionEffect.layeredSurface => ThemeTransitionKind.layered,
    ThemeTransitionEffect.none => ThemeTransitionKind.idle,
  };
}

class ThemeTransitionService {
  ThemeTransitionService({
    required this.appState,
    required this.controller,
    required this.originTracker,
    required this.captureKey,
  });

  final AppState appState;
  final ThemeTransitionController controller;
  final OriginTracker originTracker;
  final GlobalKey captureKey;

  _ThemeRequest? _pending;
  bool _running = false;
  int _gen = 0;
  int _seq = 0;
  BuildContext? hostContext;

  Isolate? _inkIsolate;
  SendPort? _inkPort;
  Future<SendPort>? _inkReady;
  WindowsA11ySnapshot? _a11yCache;
  DateTime? _a11yAt;

  bool get busy => controller.busy || _running;
  bool get previewing => controller.previewing;

  Future<void> requestDarkMode(
    bool dark, {
    Offset? origin,
    bool persist = true,
    bool preview = false,
    bool followSystem = false,
    String source = 'modeChip',
  }) {
    return applySelection(
      dark: dark,
      origin: origin,
      persist: persist,
      preview: preview,
      followSystem: followSystem,
      source: source,
    );
  }

  Future<void> applySelection({
    required bool dark,
    int? themeId,
    Offset? origin,
    bool persist = true,
    bool preview = false,
    bool followSystem = false,
    String source = 'apply',
  }) async {
    final req = _ThemeRequest(
      id: ++_seq,
      dark: dark,
      themeId: themeId,
      origin: origin,
      persist: persist,
      preview: preview,
      followSystem: followSystem,
      source: source,
    );
    ThemeTransitionTrace.request(
      id: req.id,
      source: source,
      from: _label(appState.darkMode, appState.effectiveThemeId),
      to: _label(dark, themeId ?? appState.effectiveThemeId),
      effect: appState.themeTransition.effect.id,
    );
    if (_isRedundant(req)) {
      ThemeTransitionTrace.duplicate(req.id, 'already-active');
      return;
    }
    if (_sameVisual(req)) {
      ThemeTransitionTrace.duplicate(req.id, 'visual-noop');
      _commit(req);
      return;
    }
    if (_running || controller.busy) {
      _pending = req;
      _gen++;
      controller.completePlayback();
      return;
    }
    await _run(req);
  }

  Future<void> requestFollowSystem({Offset? origin}) {
    final dark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    return requestDarkMode(dark, origin: origin, persist: true, followSystem: true, source: 'system');
  }

  Future<void> previewTransition({Offset? origin}) async {
    if (_running || controller.busy || controller.previewing) return;
    controller.previewing = true;
    final original = appState.darkMode;
    final originalFollow = appState.themeFollowSystem;
    try {
      await applySelection(
        dark: !original,
        origin: origin,
        persist: false,
        preview: true,
        followSystem: false,
        source: 'preview',
      );
      await Future<void>.delayed(const Duration(milliseconds: 280));
    } finally {
      appState.applyAppearance(
        dark: original,
        persist: false,
        followSystem: originalFollow,
      );
      controller.previewing = false;
      unawaited(_syncWindowChrome(original));
    }
  }

  Future<void> abortToFinal() async {
    _gen++;
    final queued = _pending;
    _pending = null;
    controller.finish();
    Midnight.apply(darkMode: appState.darkMode, themeId: appState.effectiveThemeId);
    if (queued != null && !_isRedundant(queued)) {
      await _run(queued);
      return;
    }
    await _syncWindowChrome(appState.darkMode);
  }

  bool _isRedundant(_ThemeRequest req) {
    return _sameVisual(req) && req.followSystem == appState.themeFollowSystem;
  }

  bool _sameVisual(_ThemeRequest req) {
    if (req.dark != appState.darkMode) return false;
    if (req.themeId != null && req.themeId != appState.effectiveThemeId) return false;
    return true;
  }

  String _label(bool dark, int themeId) => '${dark ? 'dark' : 'light'}:${accentThemeById(themeId).name}';

  Future<void> _run(_ThemeRequest req) async {
    if (_isRedundant(req)) {
      ThemeTransitionTrace.duplicate(req.id, 'already-active');
      return;
    }
    _running = true;
    final gen = ++_gen;
    ThemeTransitionTrace.start(req.id);
    try {
      await _runBody(req, gen);
    } finally {
      _running = false;
      final next = _pending;
      _pending = null;
      if (next != null && !_isRedundant(next)) {
        await _run(next);
      }
    }
  }

  Future<void> _runBody(_ThemeRequest req, int gen) async {
    final dark = req.dark;
    final themeId = req.themeId;
    final persist = req.persist && !req.preview;
    final preview = req.preview;
    final followSystem = req.followSystem;
    final origin = req.origin;

    final prefs = appState.themeTransition;
    final media = _media();
    final flagsFuture = Future.wait<Object>([
      _windowFlags(),
      _accessibility(),
    ]);

    final size = _captureSize();
    final controlPx = originTracker.resolve(
      windowSize: size,
      controlCenter: origin,
      focusCenter: focusedControlCenter(ancestor: captureKey.currentContext?.findRenderObject()),
    );
    final originMode = prefs.effect.usesOrigin ? prefs.originMode : ThemeOriginMode.control;
    final originPair = originPoint(originMode, size.width, size.height, controlPx.dx, controlPx.dy);
    final originPx = Offset(originPair.$1, originPair.$2);

    final fromTokens = ThemeTokens.resolve(dark: appState.darkMode, themeId: appState.effectiveThemeId);
    final toTokens = ThemeTokens.resolve(dark: dark, themeId: themeId ?? appState.effectiveThemeId);
    final kind = kindForEffect(prefs.effect);
    final durationMs = prefs.durationMs.clamp(1, 30000);
    final params = _params(prefs, size, originPx, fromTokens, toTokens);

    final delay = prefs.delayMs > 0
        ? Future<void>.delayed(Duration(milliseconds: prefs.delayMs))
        : Future<void>.value();

    Future<ui.Image?> shotFuture = Future<ui.Image?>.value(null);
    Future<InkGrid?> inkFuture = Future<InkGrid?>.value(null);
    if (kind != ThemeTransitionKind.layered && !_inWidgetTest) {
      shotFuture = _captureShot();
    }
    if (kind == ThemeTransitionKind.ink && !_inWidgetTest) {
      inkFuture = _buildInkGrid(InkGridSpec(
        width: size.width,
        height: size.height,
        originX: originPx.dx,
        originY: originPx.dy,
        seed: math.Random().nextInt(0x7fffffff),
      ));
    }

    final flags = await flagsFuture;
    final win = flags[0] as _WindowFlags;
    final os = flags[1] as WindowsA11ySnapshot;

    if (shouldSkipThemeAnimation(
      prefs: prefs,
      disableAnimations: media?.disableAnimations == true,
      highContrast: media?.highContrast == true,
      osAnimationsEnabled: os.animationsEnabled,
      osHighContrast: os.highContrast,
      remoteSession: os.remoteSession,
      minimized: win.minimized,
      visible: win.visible,
    )) {
      (await shotFuture)?.dispose();
      if (gen != _gen) {
        _restoreTokensIfIdle();
        ThemeTransitionTrace.cancel(req.id, 'superseded-skip');
        return;
      }
      _commit(req);
      await _syncWindowChrome(dark);
      _announce(dark, themeId: themeId ?? appState.effectiveThemeId);
      ThemeTransitionTrace.complete(req.id);
      return;
    }

    await delay;
    if (gen != _gen) {
      (await shotFuture)?.dispose();
      _restoreTokensIfIdle();
      ThemeTransitionTrace.cancel(req.id, 'superseded-delay');
      return;
    }

    if (kind == ThemeTransitionKind.layered) {
      try {
        controller.begin(kind: kind, durationMs: durationMs, params: params);
        final runId = controller.runId;
        _commit(req, applyTokens: false);
        Midnight.applyTokens(fromTokens);
        unawaited(_syncWindowChrome(dark));
        await _waitFrames(1);
        if (gen != _gen) {
          _safeFinish(runId);
          ThemeTransitionTrace.cancel(req.id, 'superseded-layered');
          return;
        }
        controller.play();
        await _waitPlayback(durationMs);
        if (gen != _gen) {
          _safeFinish(runId);
          ThemeTransitionTrace.cancel(req.id, 'superseded-layered-play');
          return;
        }
        Midnight.apply(darkMode: dark, themeId: themeId ?? appState.effectiveThemeId);
        appState.bump();
        controller.finish();
        _announce(dark, themeId: themeId ?? appState.effectiveThemeId);
        ThemeTransitionTrace.complete(req.id);
      } catch (_) {
        _commit(req);
        await _syncWindowChrome(dark);
        controller.finish();
        _announce(dark, themeId: themeId ?? appState.effectiveThemeId);
        ThemeTransitionTrace.complete(req.id);
      }
      return;
    }

    final shot = await shotFuture;
    if (gen != _gen) {
      shot?.dispose();
      _restoreTokensIfIdle();
      ThemeTransitionTrace.cancel(req.id, 'superseded-capture');
      return;
    }
    if (shot == null) {
      _commit(req);
      await _syncWindowChrome(dark);
      _announce(dark, themeId: themeId ?? appState.effectiveThemeId);
      ThemeTransitionTrace.complete(req.id);
      return;
    }

    var runKind = kind;
    InkGrid? built;
    if (kind == ThemeTransitionKind.ink) {
      built = await inkFuture;
      if (built == null) runKind = ThemeTransitionKind.fade;
    }
    if (gen != _gen) {
      shot.dispose();
      _restoreTokensIfIdle();
      ThemeTransitionTrace.cancel(req.id, 'superseded-ink');
      return;
    }

    try {
      controller.begin(
        image: shot,
        kind: runKind,
        durationMs: durationMs,
        grid: built,
        params: params,
      );
    } catch (_) {
      shot.dispose();
      await _runFadeFallback(
        dark: dark,
        themeId: themeId,
        persist: persist,
        preview: preview,
        followSystem: followSystem,
        gen: gen,
      );
      return;
    }
    final runId = controller.runId;
    unawaited(_syncWindowChrome(dark));
    await _waitFrames(1);
    if (gen != _gen) {
      _safeFinish(runId);
      ThemeTransitionTrace.cancel(req.id, 'superseded-cover');
      return;
    }
    _commit(req);
    await _waitFrames(1);
    if (gen != _gen) {
      _safeFinish(runId);
      ThemeTransitionTrace.cancel(req.id, 'superseded-commit');
      return;
    }
    controller.play();

    await _waitPlayback(durationMs);
    if (gen != _gen) {
      _safeFinish(runId);
      ThemeTransitionTrace.cancel(req.id, 'superseded-play');
      return;
    }
    controller.finish();
    _announce(dark, themeId: themeId ?? appState.effectiveThemeId);
    ThemeTransitionTrace.complete(req.id);
  }

  void _safeFinish(int runId) {
    if (controller.runId == runId && controller.busy) {
      controller.finish();
    }
    _restoreTokensIfIdle();
  }

  void _restoreTokensIfIdle() {
    if (controller.busy) return;
    Midnight.apply(darkMode: appState.darkMode, themeId: appState.effectiveThemeId);
    appState.bump();
  }

  bool get _inWidgetTest => WidgetsBinding.instance.runtimeType.toString().contains('Test');

  Future<ui.Image?> _captureShot() async {
    try {
      return await captureThemeSnapshot(captureKey, pixelRatio: _pixelRatio());
    } catch (_) {
      return null;
    }
  }

  Future<SendPort> _ensureInkIsolate() {
    if (_inkPort != null) return Future<SendPort>.value(_inkPort);
    return _inkReady ??= () async {
      final ready = ReceivePort();
      _inkIsolate = await Isolate.spawn(inkGridIsolateEntry, ready.sendPort);
      _inkPort = await ready.first as SendPort;
      ready.close();
      return _inkPort!;
    }();
  }

  Future<InkGrid?> _buildInkGrid(InkGridSpec spec) async {
    if (_inWidgetTest) return null;
    try {
      final port = await _ensureInkIsolate().timeout(const Duration(milliseconds: 400));
      final reply = ReceivePort();
      port.send(<dynamic>[spec, reply.sendPort]);
      final result = await reply.first.timeout(const Duration(milliseconds: 1500));
      reply.close();
      return result as InkGrid?;
    } catch (_) {
      try {
        return InkGrid.build(spec);
      } catch (_) {
        return null;
      }
    }
  }

  Future<void> _runFadeFallback({
    required bool dark,
    int? themeId,
    required bool persist,
    required bool preview,
    required bool followSystem,
    required int gen,
  }) async {
    ui.Image? shot;
    try {
      shot = await captureThemeSnapshot(captureKey, pixelRatio: _pixelRatio());
    } catch (_) {
      shot = null;
    }
    if (gen != _gen) {
      shot?.dispose();
      return;
    }
    if (shot == null) {
      appState.applyAppearance(
        dark: dark,
        themeId: themeId,
        persist: persist && !preview,
        followSystem: followSystem,
        preview: preview,
      );
      await _syncWindowChrome(dark);
      _announce(dark, themeId: themeId ?? appState.effectiveThemeId);
      return;
    }
    controller.begin(image: shot, kind: ThemeTransitionKind.fade, durationMs: kInkFadeMs);
    final runId = controller.runId;
    appState.applyAppearance(
      dark: dark,
      themeId: themeId,
      persist: persist && !preview,
      followSystem: followSystem,
      preview: preview,
    );
    await _syncWindowChrome(dark);
    await _waitFrames(1);
    if (gen != _gen) {
      _safeFinish(runId);
      return;
    }
    controller.play();
    await _waitPlayback(kInkFadeMs);
    if (gen != _gen) {
      _safeFinish(runId);
      return;
    }
    controller.finish();
    _announce(dark, themeId: themeId ?? appState.effectiveThemeId);
  }

  ThemeEffectParams _params(
    ThemeTransitionPrefs prefs,
    Size size,
    Offset originPx,
    ThemeTokens fromTokens,
    ThemeTokens toTokens,
  ) {
    final custom = [
      for (final hex in prefs.customColors) _colorFromHex(hex),
    ];
    final band = prefs.gradientMode == ThemeGradientMode.themeAccents
        ? [fromTokens.accent, toTokens.accent]
        : custom;
    return ThemeEffectParams(
      easing: prefs.easing,
      origin: originPx,
      size: size,
      direction: prefs.direction,
      softnessPct: prefs.softnessPct.toDouble(),
      blurPx: prefs.blurPx.toDouble(),
      bandWidthPct: prefs.bandWidthPct.toDouble(),
      bandColors: band,
      fromTokens: fromTokens,
      toTokens: toTokens,
      layerStaggerMs: prefs.layerStaggerMs,
      layerOrder: prefs.layerOrder,
      frostDarkTint: fromTokens.dark,
    );
  }

  Color _colorFromHex(String hex) {
    final n = parseHexRgb(hex) ?? 0x3F51D8;
    return Color.fromARGB(255, (n >> 16) & 0xFF, (n >> 8) & 0xFF, n & 0xFF);
  }

  void _commit(_ThemeRequest req, {bool applyTokens = true}) {
    appState.applyAppearance(
      dark: req.dark,
      themeId: req.themeId,
      persist: req.persist && !req.preview,
      followSystem: req.followSystem,
      preview: req.preview,
      applyTokens: applyTokens,
    );
  }

  Future<void> _waitPlayback(int durationMs) async {
    final p = controller.playback;
    if (p == null) return;
    try {
      await p.future.timeout(Duration(milliseconds: durationMs + 800));
    } catch (_) {}
  }

  void _announce(bool dark, {int? themeId}) {
    final mode = dark ? 'Dark theme' : 'Light theme';
    final name = accentThemeById(themeId ?? appState.effectiveThemeId).name;
    controller.setAnnouncement('$mode, $name, applied');
    scheduleMicrotask(() => controller.setAnnouncement(null));
  }

  MediaQueryData? _media() {
    final ctx = captureKey.currentContext ?? hostContext;
    if (ctx == null || !ctx.mounted) return null;
    return MediaQuery.maybeOf(ctx);
  }

  double _pixelRatio() {
    final ctx = captureKey.currentContext;
    final dpr = ctx != null
        ? (MediaQuery.maybeOf(ctx)?.devicePixelRatio ?? 1)
        : WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;
    return dpr.clamp(1.0, 2.0);
  }

  Size _captureSize() {
    final ctx = captureKey.currentContext;
    final box = ctx?.findRenderObject();
    if (box is RenderBox && box.hasSize) return box.size;
    return const Size(1280, 720);
  }

  Future<_WindowFlags> _windowFlags() async {
    if (!isDesktopWindow || !WindowsThemeBridge.nativeHooks) {
      return const _WindowFlags(visible: true, minimized: false);
    }
    try {
      final visible = await windowManager.isVisible().timeout(const Duration(milliseconds: 200));
      final minimized = await windowManager.isMinimized().timeout(const Duration(milliseconds: 200));
      return _WindowFlags(visible: visible, minimized: minimized);
    } catch (_) {
      return const _WindowFlags(visible: true, minimized: false);
    }
  }

  Future<WindowsA11ySnapshot> _accessibility() async {
    final now = DateTime.now();
    if (_a11yCache != null &&
        _a11yAt != null &&
        now.difference(_a11yAt!) < const Duration(seconds: 4)) {
      return _a11yCache!;
    }
    final snap = await WindowsThemeBridge.queryAccessibility();
    _a11yCache = snap;
    _a11yAt = now;
    return snap;
  }

  Future<void> _waitFrames(int n) async {
    for (var i = 0; i < n; i++) {
      WidgetsBinding.instance.ensureVisualUpdate();
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  Future<void> _syncWindowChrome(bool dark) async {
    final bg = ThemeTokens.resolve(dark: dark, themeId: appState.effectiveThemeId).background;
    if (isDesktopWindow && WindowsThemeBridge.nativeHooks) {
      try {
        await windowManager.setBackgroundColor(bg).timeout(const Duration(milliseconds: 200));
      } catch (_) {}
    }
    await WindowsThemeBridge.setImmersiveDarkMode(dark);
  }
}

class _WindowFlags {
  const _WindowFlags({required this.visible, required this.minimized});
  final bool visible;
  final bool minimized;
}
