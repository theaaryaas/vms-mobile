/// Liquid Ink Reveal mathematical constants and coverage curve.
///
/// Values come from the product spec. Do not change them for performance.
library;

import 'dart:math' as math;

const double kWarpFreq = 1.7;
const double kWarpAmp = 3.2;
const double kMarbleAmp = 0.18;
const double kDetailFreq = 6.5;
const double kDetailAmp = 0.15;
const double kRidgeAmp = 0.1;
const int kRidgeExponent = 6;
const double kRidgeFreq = 14;
const double kFlow = 0.22;
const double kVerticalDrag = 1.3;

const int kInkSampleTarget = 32000;
const int kInkCellMin = 4;
const int kInkCellMax = 10;
const int kInkHistogramBins = 2048;

const int kInkRefDurationMs = 2300;
const int kInkDefaultDelayMs = 80;
const int kInkMinDurationMs = 800;
const int kInkMaxDurationMs = 4000;
const int kInkMinDelayMs = 0;
const int kInkMaxDelayMs = 1000;
const int kInkFadeMs = 320;
const int kFadeMinDurationMs = 150;
const int kFadeMaxDurationMs = 1000;
const int kInkStartDelayDefaultMs = 80;

/// Reference coverage keypoints: time in seconds on a 2.3s animation → coverage 0..1.
const List<(double timeSec, double coverage)> kInkCoverageKeypoints = [
  (0.00, 0.00),
  (0.10, 0.07),
  (0.20, 0.14),
  (0.27, 0.19),
  (0.37, 0.25),
  (0.43, 0.32),
  (0.53, 0.38),
  (0.67, 0.47),
  (0.80, 0.57),
  (0.97, 0.64),
  (1.13, 0.70),
  (1.30, 0.76),
  (1.43, 0.81),
  (1.53, 0.85),
  (1.70, 0.90),
  (1.87, 0.92),
  (2.00, 0.95),
  (2.13, 0.97),
  (2.30, 1.00),
];

int inkCellSize(double width, double height) {
  final area = width.clamp(1.0, 1e7) * height.clamp(1.0, 1e7);
  final raw = math.sqrt(area / kInkSampleTarget).round();
  if (raw < kInkCellMin) return kInkCellMin;
  if (raw > kInkCellMax) return kInkCellMax;
  return raw;
}

/// Coverage 0..1 for elapsed time, with the reference curve scaled to [durationMs].
double inkCoverageAt(double elapsedSec, int durationMs) {
  final duration = durationMs.clamp(1, 30000);
  final durationSec = duration / 1000.0;
  if (elapsedSec <= 0) return 0;
  if (elapsedSec >= durationSec) return 1;
  final t = elapsedSec * (kInkRefDurationMs / 1000.0) / durationSec;
  return inkCoverageAtReferenceTime(t);
}

double inkCoverageAtReferenceTime(double timeSec) {
  final pts = kInkCoverageKeypoints;
  if (timeSec <= pts.first.$1) return pts.first.$2;
  if (timeSec >= pts.last.$1) return pts.last.$2;
  for (var i = 1; i < pts.length; i++) {
    final (t1, c1) = pts[i];
    if (timeSec <= t1) {
      final (t0, c0) = pts[i - 1];
      final span = t1 - t0;
      if (span <= 0) return c1;
      final u = (timeSec - t0) / span;
      return c0 + (c1 - c0) * u;
    }
  }
  return 1;
}
