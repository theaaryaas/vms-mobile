import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/app_chrome.dart';
import 'effect_math.dart';
import 'origin_tracker.dart';
import 'theme_transition_controller.dart';
import 'theme_transition_overlay.dart';
import 'theme_transition_service.dart';

class ThemeTransitionScope extends InheritedWidget {
  const ThemeTransitionScope({
    super.key,
    required this.service,
    required this.captureKey,
    required super.child,
  });

  final ThemeTransitionService service;
  final GlobalKey captureKey;

  static ThemeTransitionScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ThemeTransitionScope>();
    assert(scope != null, 'ThemeTransitionScope missing');
    return scope!;
  }

  static ThemeTransitionScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ThemeTransitionScope>();
  }

  @override
  bool updateShouldNotify(covariant ThemeTransitionScope oldWidget) {
    return oldWidget.service != service || oldWidget.captureKey != captureKey;
  }
}

class ThemeTransitionHost extends StatefulWidget {
  const ThemeTransitionHost({super.key, required this.child});

  final Widget child;

  @override
  State<ThemeTransitionHost> createState() => _ThemeTransitionHostState();
}

class _ThemeTransitionHostState extends State<ThemeTransitionHost>
    with WindowListener, WidgetsBindingObserver {
  final _captureKey = GlobalKey();
  final _origin = OriginTracker();
  final _controller = ThemeTransitionController();
  ThemeTransitionService? _service;
  Brightness? _lastPlatform;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (isDesktopWindow) {
      try {
        windowManager.addListener(this);
      } catch (_) {}
    }
    _lastPlatform = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    _controller.addListener(_applyLayeredFrame);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = context.read<AppState>();
    _service ??= ThemeTransitionService(
      appState: app,
      controller: _controller,
      originTracker: _origin,
      captureKey: _captureKey,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (isDesktopWindow) {
      try {
        windowManager.removeListener(this);
      } catch (_) {}
    }
    _controller.removeListener(_applyLayeredFrame);
    _controller.finish();
    _controller.dispose();
    super.dispose();
  }

  void _applyLayeredFrame() {
    final c = _controller;
    if (c.kind != ThemeTransitionKind.layered) return;
    final p = c.params;
    if (p == null) return;
    final timing = layerTiming(
      durationMs: c.durationMs,
      requestedStaggerMs: p.layerStaggerMs,
      order: p.layerOrder,
    );
    final elapsed = c.t * c.durationMs;
    final groups = [for (var i = 0; i < 5; i++) timing.groupProgress(i, elapsed, p.easing)];
    final tokens = ThemeTokens.layeredLerp(p.fromTokens, p.toTokens, groups);
    Midnight.applyTokens(
      tokens,
      chrome: Color.lerp(p.fromTokens.surface, p.toTokens.surface, groups[1]),
      header: Color.lerp(p.fromTokens.surface, p.toTokens.surface, groups[2]),
    );
  }

  @override
  void didChangePlatformBrightness() {
    final next = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    if (next == _lastPlatform) return;
    _lastPlatform = next;
    final app = context.read<AppState>();
    if (!app.themeFollowSystem) return;
    final dark = next == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    _service?.requestDarkMode(
      dark,
      origin: Offset(size.width / 2, size.height / 2),
      persist: true,
      followSystem: true,
      source: 'system',
    );
  }

  @override
  void onWindowResize() => _service?.abortToFinal();

  @override
  void onWindowMaximize() => _service?.abortToFinal();

  @override
  void onWindowUnmaximize() => _service?.abortToFinal();

  @override
  void onWindowMinimize() => _service?.abortToFinal();

  @override
  void onWindowRestore() => _service?.abortToFinal();

  @override
  void onWindowClose() => _service?.abortToFinal();

  Offset _localFromGlobal(Offset global) {
    final box = _captureKey.currentContext?.findRenderObject();
    if (box is RenderBox) return box.globalToLocal(global);
    return global;
  }

  @override
  Widget build(BuildContext context) {
    final service = _service!;
    service.hostContext = context;
    return ThemeTransitionScope(
      service: service,
      captureKey: _captureKey,
      child: ThemeTransitionControllerScope(
        controller: _controller,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) => _origin.record(_localFromGlobal(e.position)),
          onPointerMove: (e) => _origin.record(_localFromGlobal(e.position)),
          child: ListenableBuilder(
            listenable: Midnight.revision,
            builder: (context, _) => widget.child,
          ),
        ),
      ),
    );
  }

  GlobalKey get captureKey => _captureKey;
}

class ThemeCaptureLayer extends StatelessWidget {
  const ThemeCaptureLayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = ThemeTransitionScope.of(context);
    return RepaintBoundary(key: scope.captureKey, child: child);
  }
}
