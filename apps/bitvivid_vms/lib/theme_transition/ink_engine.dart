/// Mathematical liquid-ink field, coverage quantiles, and marching-squares contours.
///
/// No Flutter imports — this library is unit-testable in isolation.
library;

import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'ink_constants.dart';

/// Long-lived isolate entry. Receives `[InkGridSpec, SendPort]` and replies with [InkGrid].
void inkGridIsolateEntry(SendPort ready) {
  final inbox = ReceivePort();
  ready.send(inbox.sendPort);
  inbox.listen((message) {
    final list = message as List<dynamic>;
    final spec = list[0] as InkGridSpec;
    final reply = list[1] as SendPort;
    try {
      reply.send(InkGrid.buildIsolate(spec));
    } catch (_) {
      reply.send(null);
    }
  });
}

int u32(int n) => n & 0xFFFFFFFF;

int u32Mul(int a, int b) => ((a & 0xFFFFFFFF) * (b & 0xFFFFFFFF)) & 0xFFFFFFFF;

/// Deterministic 32-bit mix of two integer lattice coordinates and a seed.
int hash2(int x, int y, int seed) {
  var h = u32(seed);
  h = u32Mul(h ^ u32(x), 0x27d4eb2d);
  h = u32(h ^ (h >> 15));
  h = u32Mul(h ^ u32(y), 0x165667b1);
  h = u32(h ^ (h >> 16));
  h = u32Mul(h, 0x85ebca6b);
  h = u32(h ^ (h >> 13));
  h = u32Mul(h, 0xc2b2ae35);
  return u32(h ^ (h >> 16));
}

double hash01(int x, int y, int seed) => hash2(x, y, seed) / 4294967295.0;

double _fade(double t) => t * t * t * (t * (t * 6 - 15) + 10);

double valueNoise(double x, double y, int seed) {
  final x0 = x.floor();
  final y0 = y.floor();
  final fx = x - x0;
  final fy = y - y0;
  final u = _fade(fx);
  final v = _fade(fy);
  final n00 = hash01(x0, y0, seed);
  final n10 = hash01(x0 + 1, y0, seed);
  final n01 = hash01(x0, y0 + 1, seed);
  final n11 = hash01(x0 + 1, y0 + 1, seed);
  final nx0 = n00 + (n10 - n00) * u;
  final nx1 = n01 + (n11 - n01) * u;
  return nx0 + (nx1 - nx0) * v;
}

double noiseSigned(double x, double y, int seed) => valueNoise(x, y, seed) * 2 - 1;

double fbm(double x, double y, int seed, {int octaves = 4}) {
  var sum = 0.0;
  var amp = 0.5;
  var freq = 1.0;
  var norm = 0.0;
  for (var i = 0; i < octaves; i++) {
    sum += amp * noiseSigned(x * freq, y * freq, u32(seed + i * 101));
    norm += amp;
    amp *= 0.5;
    freq *= 2;
  }
  if (norm <= 0) return 0;
  return sum / norm;
}

class InkPoint {
  const InkPoint(this.x, this.y);
  final double x;
  final double y;

  double distanceTo(InkPoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }
}

class InkLoop {
  const InkLoop(this.points);
  final List<InkPoint> points;

  bool get isClosed {
    if (points.length < 4) return false;
    return points.first.distanceTo(points.last) < 1e-3;
  }
}

class InkGridSpec {
  const InkGridSpec({
    required this.width,
    required this.height,
    required this.originX,
    required this.originY,
    required this.seed,
    this.timeSec = 0,
  });

  final double width;
  final double height;
  final double originX;
  final double originY;
  final int seed;
  final double timeSec;
}

/// Sampled ink potential. Lower values are covered first (ink starts at the origin).
class InkGrid {
  InkGrid._({
    required this.width,
    required this.height,
    required this.originX,
    required this.originY,
    required this.seed,
    required this.cell,
    required this.xCount,
    required this.yCount,
    required this.field,
    required this.flow,
    required this.interiorMask,
    required this.interiorCount,
  });

  final double width;
  final double height;
  final double originX;
  final double originY;
  final int seed;
  final int cell;
  final int xCount;
  final int yCount;
  final Float32List field;
  final Float32List flow;
  final Uint8List interiorMask;
  final int interiorCount;

  int get sampleCount => field.length;

  static InkGrid build(InkGridSpec spec) {
    final width = spec.width.clamp(1.0, 1e7);
    final height = spec.height.clamp(1.0, 1e7);
    final cell = inkCellSize(width, height);
    final innerCols = math.max(1, (width / cell).ceil());
    final innerRows = math.max(1, (height / cell).ceil());
    final xCount = innerCols + 3;
    final yCount = innerRows + 3;
    final n = xCount * yCount;
    final field = Float32List(n);
    final flow = Float32List(n);
    final mask = Uint8List(n);
    var interiorCount = 0;

    final ox = spec.originX.clamp(0.0, width);
    final oy = spec.originY.clamp(0.0, height);
    final seed = u32(spec.seed);
    final span = math.max(width, height);
    final t = spec.timeSec;

    var far = 1e-6;
    for (final cx in [0.0, width]) {
      for (final cy in [0.0, height]) {
        final d = _anisoDist(cx, cy, ox, oy, span);
        if (d > far) far = d;
      }
    }

    for (var j = 0; j < yCount; j++) {
      final y = (j - 1) * cell.toDouble();
      final padY = j == 0 || j == yCount - 1;
      for (var i = 0; i < xCount; i++) {
        final x = (i - 1) * cell.toDouble();
        final idx = j * xCount + i;
        final pad = padY || i == 0 || i == xCount - 1;
        if (pad) {
          mask[idx] = 0;
          field[idx] = 8;
          flow[idx] = 0;
          continue;
        }
        mask[idx] = 1;
        interiorCount++;
        field[idx] = sampleInkField(
          x: x,
          y: y,
          width: width,
          height: height,
          originX: ox,
          originY: oy,
          farthest: far,
          span: span,
          timeSec: t,
          seed: seed,
        );
        flow[idx] = fbm(x / span * 2.1 + 4.2, y / span * 2.1 + 1.7, u32(seed + 91));
      }
    }

    return InkGrid._(
      width: width,
      height: height,
      originX: ox,
      originY: oy,
      seed: seed,
      cell: cell,
      xCount: xCount,
      yCount: yCount,
      field: field,
      flow: flow,
      interiorMask: mask,
      interiorCount: interiorCount,
    );
  }

  /// Top-level isolate entry.
  static InkGrid buildIsolate(InkGridSpec spec) => InkGrid.build(spec);

  double xAt(int i) => (i - 1) * cell.toDouble();
  double yAt(int j) => (j - 1) * cell.toDouble();

  double fieldAt(int i, int j) => field[j * xCount + i];

  /// Working sample including cheap time-dependent liquid drift.
  double drifted(int idx, double timeSec) => field[idx] + kFlow * timeSec * flow[idx];

  double thresholdForCoverage(double coverage, {double timeSec = 0}) {
    if (coverage <= 0) return -1e9;
    if (coverage >= 1) return 1e9;
    final bins = kInkHistogramBins;
    var lo = 1e9;
    var hi = -1e9;
    for (var i = 0; i < field.length; i++) {
      if (interiorMask[i] == 0) continue;
      final v = drifted(i, timeSec);
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
    if (hi <= lo) return lo;
    final hist = Uint32List(bins);
    for (var i = 0; i < field.length; i++) {
      if (interiorMask[i] == 0) continue;
      final v = drifted(i, timeSec);
      var b = ((v - lo) / (hi - lo) * (bins - 1)).floor();
      if (b < 0) b = 0;
      if (b >= bins) b = bins - 1;
      hist[b]++;
    }
    final want = (coverage * interiorCount).clamp(1, interiorCount.toDouble());
    var acc = 0;
    for (var b = 0; b < bins; b++) {
      acc += hist[b];
      if (acc >= want) {
        return lo + (hi - lo) * (b + 0.5) / bins;
      }
    }
    return hi;
  }

  double measuredCoverage(double threshold, {double timeSec = 0}) {
    if (interiorCount == 0) return 0;
    var n = 0;
    for (var i = 0; i < field.length; i++) {
      if (interiorMask[i] == 0) continue;
      if (drifted(i, timeSec) < threshold) n++;
    }
    return n / interiorCount;
  }

  bool interiorInked(int i, int j, double threshold, {double timeSec = 0}) {
    final idx = j * xCount + i;
    if (interiorMask[idx] == 0) return false;
    return drifted(idx, timeSec) < threshold;
  }

  List<InkLoop> contours(double threshold, {double timeSec = 0}) {
    if (threshold <= -1e8) return const [];
    final segs = <_Seg>[];
    final tmp = List<InkPoint?>.filled(4, null);
    for (var j = 0; j < yCount - 1; j++) {
      for (var i = 0; i < xCount - 1; i++) {
        final v00 = drifted(j * xCount + i, timeSec);
        final v10 = drifted(j * xCount + i + 1, timeSec);
        final v01 = drifted((j + 1) * xCount + i, timeSec);
        final v11 = drifted((j + 1) * xCount + i + 1, timeSec);
        final x0 = xAt(i);
        final y0 = yAt(j);
        final x1 = xAt(i + 1);
        final y1 = yAt(j + 1);
        var n = 0;
        n = _cross(tmp, n, x0, y0, v00, x0, y1, v01, threshold);
        n = _cross(tmp, n, x0, y0, v00, x1, y0, v10, threshold);
        n = _cross(tmp, n, x1, y0, v10, x1, y1, v11, threshold);
        n = _cross(tmp, n, x0, y1, v01, x1, y1, v11, threshold);
        if (n == 2) {
          segs.add(_Seg(tmp[0]!, tmp[1]!));
        } else if (n == 4) {
          final center = (v00 + v10 + v01 + v11) * 0.25;
          if (center < threshold) {
            segs.add(_Seg(tmp[0]!, tmp[1]!));
            segs.add(_Seg(tmp[2]!, tmp[3]!));
          } else {
            segs.add(_Seg(tmp[0]!, tmp[3]!));
            segs.add(_Seg(tmp[1]!, tmp[2]!));
          }
        }
      }
    }
    return _stitch(segs);
  }

  int fingerprint({required double coverage, double timeSec = 0}) {
    final thresh = thresholdForCoverage(coverage, timeSec: timeSec);
    var h = 2166136261;
    for (var i = 0; i < field.length; i++) {
      final bit = drifted(i, timeSec) < thresh ? 1 : 0;
      h ^= bit;
      h = u32Mul(h, 16777619);
    }
    final loops = contours(thresh, timeSec: timeSec);
    h ^= u32(loops.length * 2654435761);
    for (final loop in loops) {
      h = u32Mul(h ^ u32(loop.points.length), 0x9e3779b1);
      if (loop.points.isEmpty) continue;
      final p = loop.points[loop.points.length >> 1];
      h ^= u32((p.x * 64).round());
      h = u32Mul(h, 0x85ebca6b);
      h ^= u32((p.y * 64).round());
    }
    return u32(h);
  }
}

double sampleInkField({
  required double x,
  required double y,
  required double width,
  required double height,
  required double originX,
  required double originY,
  required double farthest,
  required double span,
  required double timeSec,
  required int seed,
}) {
  final uvx = x / span;
  final uvy = y / span;
  final w1 = fbm(uvx * kWarpFreq, uvy * kWarpFreq, seed);
  final w2 = fbm(uvx * kWarpFreq + 19.13, uvy * kWarpFreq + 8.27, u32(seed + 19));
  final qx = uvx + w1 * kWarpAmp;
  final qy = uvy + w2 * kWarpAmp;

  final nd = _anisoDist(x, y, originX, originY, span) / farthest;
  final driftX = qx + kFlow * timeSec * 0.35;
  final driftY = qy + kFlow * timeSec * 0.18;

  final warpN = fbm(qx, qy, u32(seed + 3));
  final marble = math.sin((driftX * 8.0 + warpN * 2.4) * math.pi) * kMarbleAmp;
  final detail = fbm(driftX * kDetailFreq, driftY * kDetailFreq, u32(seed + 47)) * kDetailAmp;
  final ridgeN = math.sin(driftX * kRidgeFreq + driftY * (kRidgeFreq * 0.37) + warpN * 1.7);
  final ridge = math.pow(ridgeN.abs(), kRidgeExponent).toDouble() * kRidgeAmp;
  final fingers = fbm(driftX * kRidgeFreq * 0.45, driftY * kRidgeFreq * 0.45, u32(seed + 61));
  final pockets = math.pow(fingers.abs(), 4).toDouble() * 0.08 * fingers.sign;

  return 0.62 * nd + 0.16 * warpN + marble + detail + ridge + pockets;
}

double _anisoDist(double x, double y, double ox, double oy, double span) {
  final dx = (x - ox) / span;
  final dy = (y - oy) / span * kVerticalDrag;
  return math.sqrt(dx * dx + dy * dy);
}

int _cross(
  List<InkPoint?> out,
  int n,
  double x0,
  double y0,
  double v0,
  double x1,
  double y1,
  double v1,
  double thresh,
) {
  final a = v0 < thresh;
  final b = v1 < thresh;
  if (a == b) return n;
  final den = v1 - v0;
  final t = den.abs() < 1e-12 ? 0.5 : ((thresh - v0) / den).clamp(0.0, 1.0);
  out[n] = InkPoint(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t);
  return n + 1;
}

class _Seg {
  _Seg(this.a, this.b);
  final InkPoint a;
  final InkPoint b;
  bool used = false;
}

int _key(InkPoint p) {
  final ix = (p.x * 64).round();
  final iy = (p.y * 64).round();
  return u32(ix * 1000003 + iy);
}

List<InkLoop> _stitch(List<_Seg> segs) {
  if (segs.isEmpty) return const [];
  final byPoint = <int, List<int>>{};
  void add(int k, int i) {
    (byPoint[k] ??= <int>[]).add(i);
  }

  for (var i = 0; i < segs.length; i++) {
    add(_key(segs[i].a), i);
    add(_key(segs[i].b), i);
  }

  final loops = <InkLoop>[];

  InkPoint other(int i, InkPoint from) {
    final s = segs[i];
    return _key(s.a) == _key(from) ? s.b : s.a;
  }

  int? nextUnused(int k, int except) {
    final list = byPoint[k];
    if (list == null) return null;
    for (final i in list) {
      if (i == except) continue;
      if (!segs[i].used) return i;
    }
    return null;
  }

  for (var i = 0; i < segs.length; i++) {
    if (segs[i].used) continue;
    final pts = <InkPoint>[segs[i].a];
    var cur = segs[i].a;
    var idx = i;
    segs[i].used = true;
    var guard = 0;
    while (guard++ < segs.length + 2) {
      final nxtPt = other(idx, cur);
      pts.add(nxtPt);
      final nk = _key(nxtPt);
      final ni = nextUnused(nk, idx);
      if (ni == null) break;
      segs[ni].used = true;
      cur = nxtPt;
      idx = ni;
      if (_key(nxtPt) == _key(pts.first) && pts.length > 3) break;
    }
    if (pts.length >= 4) {
      if (_key(pts.first) != _key(pts.last)) {
        pts.add(pts.first);
      }
      loops.add(InkLoop(pts));
    }
  }
  return loops;
}
