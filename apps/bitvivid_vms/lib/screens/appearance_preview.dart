import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../theme_transition/effect_math.dart';
import '../theme_transition/ink_engine.dart';
import '../theme_transition/theme_transition_controller.dart';
import '../theme_transition/theme_transition_overlay.dart';
import '../theme_transition/theme_transition_service.dart';
import '../theme_transition/theme_transition_settings.dart';

/// Mock of the app used on Settings → Appearance. Never uses live streams.
class LiveThemePreview extends StatefulWidget {
  const LiveThemePreview({
    super.key,
    required this.tokens,
    this.prefs,
  });

  final ThemeTokens tokens;
  /// Optional override for tests. Production reads prefs at preview time.
  final ThemeTransitionPrefs? prefs;

  @override
  State<LiveThemePreview> createState() => LiveThemePreviewState();
}

class LiveThemePreviewState extends State<LiveThemePreview> {
  final _boundaryKey = GlobalKey();
  final _controller = ThemeTransitionController();
  bool _busy = false;
  bool _flipDark = false;
  ThemeTokens? _layered;

  @visibleForTesting
  ThemeTransitionController get debugController => _controller;

  ThemeTokens get _base {
    if (!_flipDark) return widget.tokens;
    return ThemeTokens.resolve(dark: !widget.tokens.dark, themeId: widget.tokens.themeId);
  }

  ThemeTokens get _shown => _layered ?? _base;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onLayered);
  }

  void _onLayered() {
    if (_controller.kind != ThemeTransitionKind.layered) {
      if (_layered != null && mounted) setState(() => _layered = null);
      return;
    }
    final p = _controller.params;
    if (p == null) return;
    final timing = layerTiming(
      durationMs: _controller.durationMs,
      requestedStaggerMs: p.layerStaggerMs,
      order: p.layerOrder,
    );
    final elapsed = _controller.t * _controller.durationMs;
    final groups = [for (var i = 0; i < 5; i++) timing.groupProgress(i, elapsed, p.easing)];
    if (!mounted) return;
    setState(() => _layered = ThemeTokens.layeredLerp(p.fromTokens, p.toTokens, groups));
  }

  Future<void> playTransition() async {
    if (_busy) return;
    _busy = true;
    try {
      await _playOnce();
      if (!mounted) return;
      await Future<void>.delayed(const Duration(milliseconds: 280));
    } finally {
      if (mounted) {
        setState(() {
          _flipDark = false;
          _busy = false;
          _layered = null;
        });
        _controller.finish();
      } else {
        _busy = false;
      }
    }
  }

  Future<void> _playOnce() async {
    if (!mounted) return;
    final prefs = widget.prefs ?? context.read<AppState>().themeTransition;
    if (prefs.delayMs > 0 && prefs.effect != ThemeTransitionEffect.none) {
      await Future<void>.delayed(Duration(milliseconds: prefs.delayMs));
    }
    if (!mounted) return;
    if (prefs.effect == ThemeTransitionEffect.none) {
      setState(() => _flipDark = !_flipDark);
      await Future<void>.delayed(const Duration(milliseconds: 180));
      return;
    }
    final from = _base;
    final to = ThemeTokens.resolve(dark: !from.dark, themeId: from.themeId);
    final ctx = _boundaryKey.currentContext;
    final box = ctx?.findRenderObject();
    final size = box is RenderBox ? box.size : const Size(320, 220);
    final origin = Offset(size.width / 2, size.height / 2);
    final kind = kindForEffect(prefs.effect);
    final durationMs = prefs.durationMs.clamp(1, 8000);
    final params = ThemeEffectParams(
      easing: prefs.easing,
      origin: origin,
      size: size,
      direction: prefs.direction,
      softnessPct: prefs.softnessPct.toDouble(),
      blurPx: prefs.blurPx.toDouble(),
      bandWidthPct: prefs.bandWidthPct.toDouble(),
      bandColors: prefs.gradientMode == ThemeGradientMode.themeAccents
          ? [from.accent, to.accent]
          : [
              for (final hex in prefs.customColors)
                Color.fromARGB(
                  255,
                  ((parseHexRgb(hex) ?? 0) >> 16) & 0xFF,
                  ((parseHexRgb(hex) ?? 0) >> 8) & 0xFF,
                  (parseHexRgb(hex) ?? 0) & 0xFF,
                ),
            ],
      fromTokens: from,
      toTokens: to,
      layerStaggerMs: prefs.layerStaggerMs,
      layerOrder: prefs.layerOrder,
      frostDarkTint: from.dark,
    );

    if (kind == ThemeTransitionKind.layered) {
      _controller.begin(kind: kind, durationMs: durationMs, params: params);
      setState(() {
        _flipDark = !_flipDark;
        _layered = from;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      _controller.play();
      await _controller.playback?.future;
      _controller.finish();
      if (mounted) setState(() => _layered = null);
      return;
    }

    ui.Image? shot;
    if (box is RenderRepaintBoundary) {
      try {
        shot = await box.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));
      } catch (_) {
        shot = null;
      }
    }
    if (shot == null || !mounted) {
      shot?.dispose();
      setState(() => _flipDark = !_flipDark);
      return;
    }
    InkGrid? grid;
    var runKind = kind;
    if (kind == ThemeTransitionKind.ink) {
      grid = InkGrid.build(InkGridSpec(
        width: size.width,
        height: size.height,
        originX: origin.dx,
        originY: origin.dy,
        seed: math.Random().nextInt(0x7fffffff),
      ));
    }
    _controller.begin(
      image: shot,
      kind: runKind,
      durationMs: durationMs,
      grid: grid,
      params: params,
    );
    setState(() => _flipDark = !_flipDark);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    _controller.play();
    await _controller.playback?.future;
    _controller.finish();
  }

  @override
  void dispose() {
    _controller.removeListener(_onLayered);
    _controller.finish();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _shown;
    return ThemeTransitionControllerScope(
      controller: _controller,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              key: _boundaryKey,
              child: _MockApp(tokens: t),
            ),
            const ThemeTransitionOverlay(),
          ],
        ),
      ),
    );
  }
}

class _MockApp extends StatelessWidget {
  const _MockApp({required this.tokens});
  final ThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: ColoredBox(
        color: tokens.background,
        child: Column(
          children: [
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: tokens.surface,
                border: Border(bottom: BorderSide(color: tokens.border)),
              ),
              child: Row(
                children: [
                  Icon(Icons.grid_view, size: 14, color: tokens.accent),
                  const SizedBox(width: 8),
                  Text('Monitor · 2×2 Wall', style: TextStyle(color: tokens.textSecondary, fontSize: 11)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: tokens.accent, borderRadius: BorderRadius.circular(6)),
                    child: Text('Apply', style: TextStyle(color: tokens.onAccent, fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Expanded(child: _MockTile(tokens: tokens, title: 'Gate Cam', live: true, filled: true)),
                                const SizedBox(width: 6),
                                Expanded(child: _MockTile(tokens: tokens, title: 'Lobby', live: true, filled: true)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Row(
                              children: [
                                Expanded(child: _MockTile(tokens: tokens, title: 'Yard PTZ', live: true, filled: true)),
                                const SizedBox(width: 6),
                                Expanded(child: _MockTile(tokens: tokens, title: 'Empty', live: false, filled: false)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 28,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: tokens.surfaceAlt,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: tokens.border),
                      ),
                      child: Text('Search cameras', style: TextStyle(color: tokens.textDisabled, fontSize: 11)),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _Badge(label: 'Synced', color: tokens.success, surface: tokens.surface),
                        const SizedBox(width: 6),
                        _Badge(label: 'Deferred', color: tokens.neutral, surface: tokens.surface),
                        const SizedBox(width: 6),
                        _Badge(label: 'Alarm', color: tokens.danger, surface: tokens.surface),
                      ],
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

class _MockTile extends StatelessWidget {
  const _MockTile({required this.tokens, required this.title, required this.live, required this.filled});
  final ThemeTokens tokens;
  final String title;
  final bool live;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.videoTileBackground,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: t.border),
      ),
      child: Stack(
        children: [
          if (filled)
            Positioned.fill(
              child: ColoredBox(
                color: Color.lerp(t.videoTileBackground, t.accent, 0.18)!,
                child: Icon(Icons.landscape, color: t.textSecondary.withValues(alpha: 0.45), size: 28),
              ),
            )
          else
            Center(child: Icon(Icons.videocam_off, color: t.textDisabled, size: 22)),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              color: t.surface.withValues(alpha: 0.86),
              child: Text(title, style: TextStyle(color: t.textPrimary, fontSize: 10, fontWeight: FontWeight.w600)),
            ),
          ),
          if (live)
            Positioned(
              left: 6,
              bottom: 6,
              child: _Badge(label: 'LIVE', color: t.success, surface: t.surface),
            ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color, required this.surface});
  final String label;
  final Color color;
  final Color surface;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Color.lerp(surface, color, 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w700)),
    );
  }
}
