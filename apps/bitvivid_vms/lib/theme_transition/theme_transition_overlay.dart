import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'effect_math.dart';
import 'ink_constants.dart';
import 'ink_engine.dart';
import 'theme_transition_controller.dart';
import 'theme_transition_settings.dart';

class ThemeTransitionOverlay extends StatefulWidget {
  const ThemeTransitionOverlay({super.key});

  @override
  State<ThemeTransitionOverlay> createState() => _ThemeTransitionOverlayState();
}

class _ThemeTransitionOverlayState extends State<ThemeTransitionOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  ThemeTransitionController? _ctrl;
  DateTime? _lastTick;
  int _frostFrames = 0;
  int _frostSlow = 0;
  int _startedRun = -1;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this);
    _anim.addListener(_onTick);
    _anim.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _ctrl?.completePlayback();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ThemeTransitionControllerScope.of(context);
    if (_ctrl != next) {
      _ctrl?.removeListener(_onCtrl);
      _ctrl = next;
      _ctrl?.addListener(_onCtrl);
    }
  }

  void _onCtrl() {
    final c = _ctrl;
    if (c == null) return;
    if (c.kind == ThemeTransitionKind.idle) {
      if (_anim.isAnimating) _anim.stop();
      if (_anim.value != 0 || _anim.status != AnimationStatus.dismissed) {
        _anim.reset();
      }
      _frostFrames = 0;
      _frostSlow = 0;
      _lastTick = null;
      _startedRun = -1;
      return;
    }
    if (!c.playing) return;
    if (_startedRun == c.runId) return;
    _startedRun = c.runId;
    _frostFrames = 0;
    _frostSlow = 0;
    _lastTick = DateTime.now();
    _anim.duration = Duration(milliseconds: c.durationMs.clamp(1, 20000));
    _anim.forward(from: 0);
  }

  void _onTick() {
    final c = _ctrl;
    if (c == null || c.kind == ThemeTransitionKind.idle || !c.playing) return;
    final raw = _anim.value;
    if (c.kind == ThemeTransitionKind.frost && !c.frostFellBack) {
      final now = DateTime.now();
      final prev = _lastTick;
      _lastTick = now;
      if (prev != null) {
        _frostFrames++;
        if (now.difference(prev).inMilliseconds > 18) _frostSlow++;
        if (_frostFrames == 5) {
          if (_frostSlow >= 3) {
            if ((c.params?.blurPx ?? 20) > 8) {
              c.demoteFrost(toFade: false);
            } else {
              c.demoteFrost(toFade: true);
            }
          }
        }
      }
    }
    if (c.kind == ThemeTransitionKind.ink && c.grid != null) {
      final sec = raw * c.durationMs / 1000.0;
      final coverage = inkCoverageAt(sec, c.durationMs);
      if (coverage <= 0) {
        c.setProgress(t: raw);
        return;
      }
      final thresh = c.grid!.thresholdForCoverage(coverage, timeSec: sec);
      c.setProgress(t: raw, loops: c.grid!.contours(thresh, timeSec: sec));
      return;
    }
    if (c.kind == ThemeTransitionKind.layered) {
      c.setProgress(t: raw);
      return;
    }
    final easing = c.params?.easing ?? ThemeEasing.linear;
    final p = applyEasing(easing, raw);
    c.setProgress(t: p);
  }

  @override
  void dispose() {
    _ctrl?.removeListener(_onCtrl);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ThemeTransitionControllerScope.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final announcement = controller.announcement;
        Widget layer = const SizedBox.shrink();
        final showPaint = controller.kind != ThemeTransitionKind.idle &&
            controller.kind != ThemeTransitionKind.layered &&
            controller.snapshot != null;
        if (showPaint) {
          layer = Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: ThemeEffectPainter(
                  snapshot: controller.snapshot!,
                  kind: controller.kind,
                  t: controller.t,
                  loops: controller.loops,
                  params: controller.params,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          );
        }
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            layer,
            if (announcement != null)
              Semantics(
                liveRegion: true,
                container: true,
                label: announcement,
                child: const SizedBox.shrink(),
              ),
          ],
        );
      },
    );
  }
}

class ThemeEffectPainter extends CustomPainter {
  ThemeEffectPainter({
    required this.snapshot,
    required this.kind,
    required this.t,
    required this.loops,
    this.params,
  });

  final ui.Image snapshot;
  final ThemeTransitionKind kind;
  final double t;
  final List<InkLoop> loops;
  final ThemeEffectParams? params;

  @override
  void paint(Canvas canvas, Size size) {
    final src = Rect.fromLTWH(0, 0, snapshot.width.toDouble(), snapshot.height.toDouble());
    final dst = Offset.zero & size;
    switch (kind) {
      case ThemeTransitionKind.fade:
        _paintFade(canvas, src, dst);
      case ThemeTransitionKind.ink:
        _paintInk(canvas, src, dst);
      case ThemeTransitionKind.wipe:
        _paintWipe(canvas, src, dst, size);
      case ThemeTransitionKind.circular:
        _paintCircle(canvas, src, dst, size);
      case ThemeTransitionKind.frost:
        _paintFrost(canvas, src, dst, size);
      case ThemeTransitionKind.sweep:
        _paintSweep(canvas, src, dst, size);
      case ThemeTransitionKind.idle:
      case ThemeTransitionKind.layered:
        break;
    }
  }

  void _paintFade(Canvas canvas, Rect src, Rect dst) {
    final opacity = (1 - t).clamp(0.0, 1.0);
    canvas.drawImageRect(
      snapshot,
      src,
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, opacity),
    );
  }

  void _paintInk(Canvas canvas, Rect src, Rect dst) {
    canvas.saveLayer(dst, Paint());
    canvas.drawImageRect(snapshot, src, dst, Paint()..filterQuality = FilterQuality.medium);
    if (t > 0 && loops.isNotEmpty) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final loop in loops) {
        if (loop.points.length < 3) continue;
        path.moveTo(loop.points.first.x, loop.points.first.y);
        for (var i = 1; i < loop.points.length; i++) {
          path.lineTo(loop.points[i].x, loop.points[i].y);
        }
        path.close();
      }
      canvas.drawPath(
        path,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..isAntiAlias = true
          ..style = PaintingStyle.fill,
      );
    }
    canvas.restore();
  }

  Alignment _begin(ThemeWipeDirection d) => switch (d) {
        ThemeWipeDirection.leftToRight => Alignment.centerLeft,
        ThemeWipeDirection.rightToLeft => Alignment.centerRight,
        ThemeWipeDirection.topToBottom => Alignment.topCenter,
        ThemeWipeDirection.bottomToTop => Alignment.bottomCenter,
        ThemeWipeDirection.diagonalDown => const Alignment(-1, -1),
        ThemeWipeDirection.diagonalUp => const Alignment(1, 1),
      };

  Alignment _end(ThemeWipeDirection d) => switch (d) {
        ThemeWipeDirection.leftToRight => Alignment.centerRight,
        ThemeWipeDirection.rightToLeft => Alignment.centerLeft,
        ThemeWipeDirection.topToBottom => Alignment.bottomCenter,
        ThemeWipeDirection.bottomToTop => Alignment.topCenter,
        ThemeWipeDirection.diagonalDown => const Alignment(1, 1),
        ThemeWipeDirection.diagonalUp => const Alignment(-1, -1),
      };

  void _paintMasked(Canvas canvas, Rect src, Rect dst, Shader mask) {
    canvas.saveLayer(dst, Paint());
    canvas.drawImageRect(snapshot, src, dst, Paint()..filterQuality = FilterQuality.medium);
    canvas.drawRect(
      dst,
      Paint()
        ..shader = mask
        ..blendMode = BlendMode.dstIn,
    );
    canvas.restore();
  }

  void _paintWipe(Canvas canvas, Rect src, Rect dst, Size size) {
    final p = params;
    if (p == null) {
      _paintFade(canvas, src, dst);
      return;
    }
    final mask = wipeMask(
      width: size.width,
      height: size.height,
      p: t,
      direction: p.direction,
      softnessPct: p.softnessPct,
    );
    final travel = mask.travel <= 0 ? 1.0 : mask.travel;
    final stopA = (mask.trailing / travel).clamp(0.0, 1.0);
    final stopB = (mask.leading / travel).clamp(0.0, 1.0);
    final shader = LinearGradient(
      begin: _begin(p.direction),
      end: _end(p.direction),
      colors: const [Colors.transparent, Colors.transparent, Colors.white, Colors.white],
      stops: _monoStops([0, stopA, stopB, 1]),
    ).createShader(dst);
    _paintMasked(canvas, src, dst, shader);
  }

  void _paintCircle(Canvas canvas, Rect src, Rect dst, Size size) {
    final p = params;
    if (p == null) {
      _paintFade(canvas, src, dst);
      return;
    }
    final farthest = farthestCornerDistance(p.origin.dx, p.origin.dy, size.width, size.height);
    final radius = circleRadius(p: t, farthest: farthest, softnessPct: p.softnessPct);
    final soft = circleSoftPx(p.softnessPct);
    final inner = (radius - soft).clamp(0.0, radius);
    final maxR = radius.clamp(1.0, 1e7);
    canvas.saveLayer(dst, Paint());
    canvas.drawImageRect(snapshot, src, dst, Paint()..filterQuality = FilterQuality.medium);
    if (p.softnessPct <= 0) {
      final hole = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(dst)
        ..addOval(Rect.fromCircle(center: p.origin, radius: maxR));
      canvas.drawPath(
        hole,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..isAntiAlias = true,
      );
    } else {
      final shader = RadialGradient(
        center: Alignment.center,
        radius: 1,
        colors: const [Colors.transparent, Colors.transparent, Colors.white],
        stops: _monoStops([0, (inner / maxR).clamp(0.0, 1.0), 1]),
      ).createShader(Rect.fromCircle(center: p.origin, radius: maxR));
      canvas.drawRect(
        dst,
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.dstIn,
      );
    }
    canvas.restore();
  }

  void _paintFrost(Canvas canvas, Rect src, Rect dst, Size size) {
    final p = params;
    final blur = (p?.blurPx ?? 20).clamp(0.0, 40.0);
    final frostT = t.clamp(0.0, 1.0);
    final frostIn = (frostT / 0.35).clamp(0.0, 1.0);
    final fadeOut = frostT <= 0.35 ? 1.0 : (1 - (frostT - 0.35) / 0.65).clamp(0.0, 1.0);
    final sigma = blur * frostIn;
    final tintA = 0.12 * frostIn * fadeOut;
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, fadeOut);
    if (sigma > 0.2) {
      paint.imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp);
    }
    canvas.saveLayer(dst, Paint()..color = Color.fromRGBO(255, 255, 255, fadeOut));
    canvas.drawImageRect(snapshot, src, dst, paint);
    if (tintA > 0) {
      final tint = (p?.frostDarkTint ?? true) ? Colors.black : Colors.white;
      canvas.drawRect(dst, Paint()..color = tint.withValues(alpha: tintA));
    }
    canvas.restore();
  }

  void _paintSweep(Canvas canvas, Rect src, Rect dst, Size size) {
    final p = params;
    if (p == null) {
      _paintFade(canvas, src, dst);
      return;
    }
    final band = sweepBand(
      width: size.width,
      height: size.height,
      p: t,
      direction: p.direction,
      bandWidthPct: p.bandWidthPct,
    );
    final travel = band.travel <= 0 ? 1.0 : band.travel;
    final trail = (band.start / travel).clamp(0.0, 1.0);
    final mask = LinearGradient(
      begin: _begin(p.direction),
      end: _end(p.direction),
      colors: const [Colors.transparent, Colors.transparent, Colors.white],
      stops: _monoStops([0, trail, (trail + 0.001).clamp(0.0, 1.0)]),
    ).createShader(dst);
    _paintMasked(canvas, src, dst, mask);

    final colors = p.bandColors.isEmpty ? [p.fromTokens.accent, p.toTokens.accent] : p.bandColors;
    final startStop = (band.start / travel).clamp(0.0, 1.0);
    final endStop = (band.end / travel).clamp(0.0, 1.0);
    if (endStop <= startStop) return;
    final spread = <double>[];
    final cols = <Color>[];
    cols.add(colors.first.withValues(alpha: 0));
    spread.add(startStop);
    for (var i = 0; i < colors.length; i++) {
      final u = colors.length == 1 ? 0.5 : i / (colors.length - 1);
      cols.add(colors[i].withValues(alpha: 0.85));
      spread.add(startStop + (endStop - startStop) * u);
    }
    cols.add(colors.last.withValues(alpha: 0));
    spread.add(endStop);
    canvas.drawRect(
      dst,
      Paint()
        ..shader = LinearGradient(
          begin: _begin(p.direction),
          end: _end(p.direction),
          colors: cols,
          stops: _monoStops(spread),
        ).createShader(dst),
    );
  }

  List<double> _monoStops(List<double> raw) {
    final out = <double>[];
    var prev = -1.0;
    for (final s in raw) {
      var v = s.clamp(0.0, 1.0);
      if (v <= prev) v = (prev + 0.0001).clamp(0.0, 1.0);
      out.add(v);
      prev = v;
    }
    return out;
  }

  @override
  bool shouldRepaint(covariant ThemeEffectPainter old) {
    return old.snapshot != snapshot ||
        old.kind != kind ||
        old.t != t ||
        old.loops != loops ||
        old.params != params;
  }
}

/// Kept for older tests and call sites that still import the ink painter name.
class InkRevealPainter extends ThemeEffectPainter {
  InkRevealPainter({
    required super.snapshot,
    required super.kind,
    required super.t,
    required super.loops,
  });
}

class ThemeTransitionControllerScope extends InheritedWidget {
  const ThemeTransitionControllerScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final ThemeTransitionController controller;

  static ThemeTransitionController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ThemeTransitionControllerScope>();
    assert(scope != null, 'ThemeTransitionControllerScope missing');
    return scope!.controller;
  }

  static ThemeTransitionController? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ThemeTransitionControllerScope>()?.controller;
  }

  @override
  bool updateShouldNotify(covariant ThemeTransitionControllerScope oldWidget) {
    return oldWidget.controller != controller;
  }
}
