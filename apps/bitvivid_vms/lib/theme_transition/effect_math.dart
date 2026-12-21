/// UI-free progress, mask and timing maths for the extra theme transitions.
library;

import 'dart:math' as math;

import 'theme_transition_settings.dart';

double applyEasing(ThemeEasing easing, double t) {
  final x = t.clamp(0.0, 1.0);
  return switch (easing) {
    ThemeEasing.linear => x,
    ThemeEasing.ease => x * x * (3 - 2 * x),
    ThemeEasing.easeIn => x * x,
    ThemeEasing.easeOut => 1 - (1 - x) * (1 - x),
    ThemeEasing.easeInOut => x < 0.5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2,
    ThemeEasing.spring => springEase(x),
  };
}

/// Under-damped ease-out (damping 0.8). May overshoot before clamp.
double springEaseUnclamped(double t) {
  const zeta = 0.8;
  const k = 6.2;
  final wd = k * math.sqrt(1 - zeta * zeta) * 1.35;
  return 1 - math.exp(-zeta * k * t) * math.cos(wd * t);
}

double springEase(double t) => springEaseUnclamped(t.clamp(0.0, 1.0)).clamp(0.0, 1.0);

double travelLength(double width, double height, ThemeWipeDirection dir) {
  return switch (dir) {
    ThemeWipeDirection.leftToRight || ThemeWipeDirection.rightToLeft => width,
    ThemeWipeDirection.topToBottom || ThemeWipeDirection.bottomToTop => height,
    ThemeWipeDirection.diagonalDown || ThemeWipeDirection.diagonalUp => math.sqrt(width * width + height * height),
  };
}

/// Position along the wipe/sweep axis, 0 at the start edge.
double axisPosition(double x, double y, double width, double height, ThemeWipeDirection dir) {
  final hyp = math.sqrt(width * width + height * height).clamp(1.0, 1e7);
  return switch (dir) {
    ThemeWipeDirection.leftToRight => x,
    ThemeWipeDirection.rightToLeft => width - x,
    ThemeWipeDirection.topToBottom => y,
    ThemeWipeDirection.bottomToTop => height - y,
    ThemeWipeDirection.diagonalDown => (x * width + y * height) / hyp,
    ThemeWipeDirection.diagonalUp => hyp - (x * width + y * height) / hyp,
  };
}

class WipeMask {
  const WipeMask({required this.trailing, required this.leading, required this.soft, required this.travel});

  /// Axis position where the overlay becomes fully transparent (new theme).
  final double trailing;

  /// Axis position where the overlay is fully opaque (old theme).
  final double leading;
  final double soft;
  final double travel;
}

WipeMask wipeMask({
  required double width,
  required double height,
  required double p,
  required ThemeWipeDirection direction,
  required double softnessPct,
}) {
  final travel = travelLength(width, height, direction);
  final soft = (softnessPct.clamp(0, 100) / 100) * 0.25 * travel;
  final leading = p.clamp(0.0, 1.0) * (travel + soft);
  return WipeMask(trailing: leading - soft, leading: leading, soft: soft, travel: travel);
}

/// Overlay opacity (1 = old snapshot, 0 = new theme).
double wipeOpacity(double axisPos, WipeMask mask) {
  if (axisPos <= mask.trailing) return 0;
  if (axisPos >= mask.leading || mask.soft <= 1e-6) {
    return axisPos >= mask.leading ? 1 : 0;
  }
  return ((axisPos - mask.trailing) / mask.soft).clamp(0.0, 1.0);
}

double farthestCornerDistance(double ox, double oy, double width, double height) {
  var far = 0.0;
  for (final cx in [0.0, width]) {
    for (final cy in [0.0, height]) {
      final d = math.sqrt((cx - ox) * (cx - ox) + (cy - oy) * (cy - oy));
      if (d > far) far = d;
    }
  }
  return far;
}

/// Circle radius including the soft rim. Softness 100% → 120 px rim.
double circleRadius({
  required double p,
  required double farthest,
  required double softnessPct,
}) {
  final soft = (softnessPct.clamp(0, 100) / 100) * 120.0;
  return p.clamp(0.0, 1.0) * farthest + soft;
}

double circleSoftPx(double softnessPct) => (softnessPct.clamp(0, 100) / 100) * 120.0;

/// Overlay opacity for circular reveal (1 outside, 0 inside).
double circleOpacity({
  required double x,
  required double y,
  required double ox,
  required double oy,
  required double radius,
  required double softPx,
}) {
  final d = math.sqrt((x - ox) * (x - ox) + (y - oy) * (y - oy));
  final inner = radius - softPx;
  if (d <= inner) return 0;
  if (d >= radius || softPx <= 1e-6) return d >= radius ? 1 : 0;
  return ((d - inner) / softPx).clamp(0.0, 1.0);
}

class SweepBand {
  const SweepBand({
    required this.start,
    required this.end,
    required this.travel,
    required this.edgeFade,
  });

  final double start;
  final double end;
  final double travel;
  final double edgeFade;

  double get width => end - start;
}

/// Band is fully off-screen at p = 0 and p = 1.
SweepBand sweepBand({
  required double width,
  required double height,
  required double p,
  required ThemeWipeDirection direction,
  required double bandWidthPct,
}) {
  final travel = travelLength(width, height, direction);
  final band = (bandWidthPct.clamp(10, 60) / 100) * travel;
  final t = p.clamp(0.0, 1.0);
  var start = t * (travel + 2 * band) - 2 * band;
  if (t <= 0) start = -2 * band;
  if (t >= 1) start = travel;
  return SweepBand(
    start: start,
    end: start + band,
    travel: travel,
    edgeFade: 0.15 * band,
  );
}

/// Snapshot overlay opacity: 1 ahead of the trailing edge, 0 behind it.
double sweepSnapshotOpacity(double axisPos, SweepBand band) {
  return axisPos >= band.start ? 1 : 0;
}

/// Band fill 0–0.85 with 15% edge fades.
double sweepBandOpacity(double axisPos, SweepBand band) {
  if (axisPos < band.start || axisPos > band.end || band.width <= 1e-6) return 0;
  final local = axisPos - band.start;
  final fade = band.edgeFade.clamp(1e-6, band.width / 2);
  double edge;
  if (local < fade) {
    edge = local / fade;
  } else if (local > band.width - fade) {
    edge = (band.end - axisPos) / fade;
  } else {
    edge = 1;
  }
  return 0.85 * edge.clamp(0.0, 1.0);
}

class LayerTiming {
  const LayerTiming({required this.staggerMs, required this.fadeMs, required this.starts});

  final int staggerMs;
  final int fadeMs;

  /// Start time in ms for groups 0..4 in visual order (0 = first to change).
  final List<int> starts;

  int get groupCount => starts.length;

  double groupProgress(int index, double elapsedMs, ThemeEasing easing) {
    if (index < 0 || index >= starts.length || fadeMs <= 0) return 1;
    final local = ((elapsedMs - starts[index]) / fadeMs).clamp(0.0, 1.0);
    return applyEasing(easing, local);
  }
}

/// Five groups. Stagger shrinks so every group finishes by [durationMs].
LayerTiming layerTiming({
  required int durationMs,
  required int requestedStaggerMs,
  required ThemeLayerOrder order,
}) {
  final duration = durationMs.clamp(1, 60000);
  var stagger = requestedStaggerMs.clamp(0, 300);
  var fade = duration - 4 * stagger;
  if (fade < 150) {
    stagger = math.max(0, ((duration - 150) / 4).floor());
    fade = duration - 4 * stagger;
  }
  if (fade < 150) {
    stagger = 0;
    fade = duration;
  }
  final starts = [for (var i = 0; i < 5; i++) i * stagger];
  if (order == ThemeLayerOrder.frontToBack) {
    return LayerTiming(staggerMs: stagger, fadeMs: fade, starts: starts.reversed.toList());
  }
  return LayerTiming(staggerMs: stagger, fadeMs: fade, starts: starts);
}

(double x, double y) originPoint(ThemeOriginMode mode, double width, double height, double controlX, double controlY) {
  return switch (mode) {
    ThemeOriginMode.control => (controlX, controlY),
    ThemeOriginMode.centre => (width / 2, height / 2),
    ThemeOriginMode.topLeft => (0.0, 0.0),
    ThemeOriginMode.topRight => (width, 0.0),
    ThemeOriginMode.bottomLeft => (0.0, height),
    ThemeOriginMode.bottomRight => (width, height),
  };
}
