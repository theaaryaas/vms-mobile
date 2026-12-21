import 'package:bitvivid_vms/theme_transition/ink_constants.dart';
import 'package:bitvivid_vms/theme_transition/ink_engine.dart';
import 'package:flutter_test/flutter_test.dart';

InkGrid grid({
  double w = 1280,
  double h = 800,
  double ox = 200,
  double oy = 120,
  int seed = 42,
  double t = 0,
}) {
  return InkGrid.build(InkGridSpec(
    width: w,
    height: h,
    originX: ox,
    originY: oy,
    seed: seed,
    timeSec: t,
  ));
}

void main() {
  test('coverage curve starts at 0, is monotonic, and ends at 100%', () {
    expect(inkCoverageAtReferenceTime(0), 0);
    expect(inkCoverageAt(0, kInkRefDurationMs), 0);
    var prev = -1.0;
    for (var ms = 0; ms <= kInkRefDurationMs; ms += 20) {
      final c = inkCoverageAt(ms / 1000.0, kInkRefDurationMs);
      expect(c >= prev - 1e-12, isTrue, reason: 't=${ms}ms coverage $c < $prev');
      prev = c;
    }
    expect(inkCoverageAt(2.3, kInkRefDurationMs), 1);
    expect(inkCoverageAt(9, kInkRefDurationMs), 1);
  });

  test('coverage curve matches every specified checkpoint', () {
    for (final (t, c) in kInkCoverageKeypoints) {
      expect(inkCoverageAtReferenceTime(t), closeTo(c, 1e-9), reason: 't=$t');
      expect(inkCoverageAt(t, kInkRefDurationMs), closeTo(c, 1e-9), reason: 't=$t');
    }
  });

  test('duration scaling keeps the visual distribution of stages', () {
    const long = 4000;
    expect(inkCoverageAt(0, long), 0);
    expect(inkCoverageAt(4.0, long), 1);
    for (final (t, c) in kInkCoverageKeypoints) {
      final scaled = t * (long / kInkRefDurationMs);
      expect(inkCoverageAt(scaled, long), closeTo(c, 1e-9), reason: 'scaled t=$scaled');
    }
  });

  test('cell size formula and padding produce a closed sampling grid', () {
    expect(inkCellSize(1920, 1080), 8);
    expect(inkCellSize(1366, 768), inInclusiveRange(kInkCellMin, kInkCellMax));
    final g = grid(w: 1920, h: 1080);
    expect(g.cell, 8);
    expect(g.interiorCount, greaterThan(20000));
    expect(g.sampleCount, greaterThan(g.interiorCount));
  });

  test('histogram quantiles achieve the target coverage within 0.5%', () {
    final g = grid();
    for (final target in [0.07, 0.14, 0.25, 0.47, 0.57, 0.76, 0.90, 0.95]) {
      final thresh = g.thresholdForCoverage(target);
      final got = g.measuredCoverage(thresh);
      expect(got, closeTo(target, 0.005), reason: 'target=$target got=$got');
    }
    expect(g.measuredCoverage(g.thresholdForCoverage(0)), 0);
    expect(g.measuredCoverage(g.thresholdForCoverage(1)), 1);
  });

  test('initial ink region begins around the specified origin', () {
    const ox = 220.0, oy = 160.0;
    final g = grid(ox: ox, oy: oy, seed: 7);
    final thresh = g.thresholdForCoverage(0.07);
    var near = 0;
    var far = 0;
    var nearN = 0;
    var farN = 0;
    for (var j = 0; j < g.yCount; j++) {
      for (var i = 0; i < g.xCount; i++) {
        if (g.interiorMask[j * g.xCount + i] == 0) continue;
        final x = g.xAt(i);
        final y = g.yAt(j);
        final d = (x - ox) * (x - ox) + (y - oy) * (y - oy);
        final inked = g.interiorInked(i, j, thresh);
        if (d < 90 * 90) {
          nearN++;
          if (inked) near++;
        } else if (d > 700 * 700) {
          farN++;
          if (inked) far++;
        }
      }
    }
    expect(nearN, greaterThan(0));
    expect(farN, greaterThan(0));
    expect(near / nearN, greaterThan(0.2));
    expect(far / farN, lessThan(0.05));
  });

  test('marching-squares contours form valid closed loops', () {
    final g = grid(seed: 11);
    final thresh = g.thresholdForCoverage(0.47);
    final loops = g.contours(thresh);
    expect(loops, isNotEmpty);
    for (final loop in loops) {
      expect(loop.points.length, greaterThanOrEqualTo(4));
      expect(loop.isClosed, isTrue);
    }
  });

  test('repeated seeds produce deterministic shapes; different seeds differ', () {
    final a = grid(seed: 3);
    final b = grid(seed: 3);
    final c = grid(seed: 7);
    expect(a.fingerprint(coverage: 0.57), a.fingerprint(coverage: 0.57));
    expect(a.fingerprint(coverage: 0.57), b.fingerprint(coverage: 0.57));
    expect(a.fingerprint(coverage: 0.57), isNot(c.fingerprint(coverage: 0.57)));
    expect(a.field.length, b.field.length);
    for (var i = 0; i < a.field.length; i++) {
      expect(a.field[i], b.field[i]);
    }
  });

  test('no uncovered interior remains at completion', () {
    final g = grid(w: 390, h: 844, seed: 11);
    final thresh = g.thresholdForCoverage(1);
    expect(g.measuredCoverage(thresh), 1);
    for (var j = 0; j < g.yCount; j++) {
      for (var i = 0; i < g.xCount; i++) {
        if (g.interiorMask[j * g.xCount + i] == 0) continue;
        expect(g.interiorInked(i, j, thresh), isTrue);
      }
    }
  });

  test('this-engine fixtures are stable for documented seeds and sizes', () {
    const seeds = [3, 7, 11, 42];
    const sizes = [(1280.0, 800.0), (390.0, 844.0), (1920.0, 1080.0)];
    const times = [0.2, 0.8, 1.4, 2.0];
    final prints = <String, int>{};
    for (final seed in seeds) {
      for (final (w, h) in sizes) {
        final g = grid(w: w, h: h, seed: seed, ox: w * 0.28, oy: h * 0.22);
        for (final t in times) {
          final cov = inkCoverageAt(t, kInkRefDurationMs);
          final fp = g.fingerprint(coverage: cov, timeSec: t);
          prints['$seed ${w}x$h t=$t'] = fp;
          final again = grid(w: w, h: h, seed: seed, ox: w * 0.28, oy: h * 0.22);
          expect(
            again.fingerprint(coverage: cov, timeSec: t),
            fp,
            reason: 'parity $seed ${w}x$h t=$t',
          );
          final measured = g.measuredCoverage(g.thresholdForCoverage(cov, timeSec: t), timeSec: t);
          if (cov > 0 && cov < 1) {
            expect(measured, closeTo(cov, 0.005), reason: 'coverage $seed t=$t');
          }
        }
      }
    }
    expect(prints.length, seeds.length * sizes.length * times.length);
  });
}
