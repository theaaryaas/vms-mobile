import 'package:bitvivid_vms/theme_transition/theme_transition.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('spring easing never reveals more than 100%', () {
    var unclampedMax = 0.0;
    for (var i = 0; i <= 100; i++) {
      final t = i / 100;
      unclampedMax = springEaseUnclamped(t) > unclampedMax ? springEaseUnclamped(t) : unclampedMax;
      expect(springEase(t), inInclusiveRange(0.0, 1.0));
      expect(applyEasing(ThemeEasing.spring, t), inInclusiveRange(0.0, 1.0));
    }
    expect(unclampedMax, greaterThan(1.0));
  });

  test('wipe mask is opaque at p=0 and gone at p=1 for every direction', () {
    const sizeW = 1920.0;
    const sizeH = 1080.0;
    for (final dir in ThemeWipeDirection.values) {
      final start = wipeMask(width: sizeW, height: sizeH, p: 0, direction: dir, softnessPct: 20);
      final end = wipeMask(width: sizeW, height: sizeH, p: 1, direction: dir, softnessPct: 20);
      expect(wipeOpacity(0, start), 1, reason: '$dir start origin');
      expect(wipeOpacity(start.travel, start), 1, reason: '$dir start far');
      expect(wipeOpacity(0, end), 0, reason: '$dir end origin');
      expect(wipeOpacity(end.travel, end) <= 1e-6, isTrue, reason: '$dir end far ${wipeOpacity(end.travel, end)}');
    }
  });

  test('circular reveal from corners and centre reaches the farthest corner', () {
    const w = 1280.0;
    const h = 800.0;
    for (final origin in [
      (0.0, 0.0),
      (w, 0.0),
      (0.0, h),
      (w, h),
      (w / 2, h / 2),
    ]) {
      final far = farthestCornerDistance(origin.$1, origin.$2, w, h);
      expect(far, greaterThan(0));
      final r1 = circleRadius(p: 1, farthest: far, softnessPct: 10);
      expect(r1, greaterThanOrEqualTo(far));
      expect(
        circleOpacity(x: origin.$1, y: origin.$2, ox: origin.$1, oy: origin.$2, radius: r1, softPx: circleSoftPx(10)),
        0,
      );
      final corners = [(0.0, 0.0), (w, 0.0), (0.0, h), (w, h)];
      for (final c in corners) {
        expect(
          circleOpacity(x: c.$1, y: c.$2, ox: origin.$1, oy: origin.$2, radius: r1, softPx: circleSoftPx(10)),
          lessThan(0.05),
          reason: 'corner $c from $origin',
        );
      }
    }
  });

  test('sweep band is off-screen at p=0 and p=1', () {
    for (final dir in ThemeWipeDirection.values) {
      final a = sweepBand(width: 1920, height: 1080, p: 0, direction: dir, bandWidthPct: 30);
      final b = sweepBand(width: 1920, height: 1080, p: 1, direction: dir, bandWidthPct: 30);
      expect(a.end <= 0, isTrue, reason: '$dir p=0 end ${a.end}');
      expect(b.start >= b.travel, isTrue, reason: '$dir p=1 start ${b.start} travel ${b.travel}');
    }
  });

  test('layer stagger shrinks so every group ends by the duration', () {
    final tight = layerTiming(durationMs: 400, requestedStaggerMs: 300, order: ThemeLayerOrder.backToFront);
    expect(tight.fadeMs, greaterThanOrEqualTo(150));
    for (var i = 0; i < 5; i++) {
      expect(tight.starts[i] + tight.fadeMs, lessThanOrEqualTo(400 + 1));
      expect(tight.groupProgress(i, 400, ThemeEasing.linear), 1);
    }
    final roomy = layerTiming(durationMs: 900, requestedStaggerMs: 90, order: ThemeLayerOrder.backToFront);
    expect(roomy.staggerMs, 90);
    expect(roomy.starts.last + roomy.fadeMs, lessThanOrEqualTo(900));
    final reverse = layerTiming(durationMs: 900, requestedStaggerMs: 90, order: ThemeLayerOrder.frontToBack);
    expect(reverse.starts.first, greaterThan(reverse.starts.last));
  });

  test('invalid stored options fall back to defaults', () {
    final prefs = ThemeTransitionPrefs.fromStore(
      effectId: 'not-an-effect',
      animationEnabled: true,
      inkDurationMs: 12,
      fadeDurationMs: 9000,
      delayMs: 4000,
      wipeDurationMs: 1,
      circleDurationMs: 99999,
      frostDurationMs: 10,
      sweepDurationMs: 10,
      layeredDurationMs: 10,
      fadeEasing: 'nope',
      wipeEasing: 'nope',
      originMode: 'sideways',
      direction: 'spin',
      wipeSoftnessPct: 400,
      circleSoftnessPct: -4,
      blurPx: 99,
      gradientMode: 'rainbow',
      customColorA: 'red',
      customColorB: '#GGGGGG',
      customColorC: 'zzz',
      bandWidthPct: 2,
      layerStaggerMs: 800,
      layerOrder: 'insideOut',
    );
    expect(prefs.effect, ThemeTransitionEffect.liquidInk);
    expect(prefs.inkDurationMs, kInkMinDurationMs);
    expect(prefs.fadeDurationMs, kFadeMaxDurationMs);
    expect(prefs.delayMs, kInkMaxDelayMs);
    expect(prefs.wipeDurationMs, kWipeMinDurationMs);
    expect(prefs.circleDurationMs, kCircleMaxDurationMs);
    expect(prefs.blurPx, kFrostMaxBlurPx);
    expect(prefs.wipeSoftnessPct, 100);
    expect(prefs.circleSoftnessPct, 0);
    expect(prefs.bandWidthPct, 10);
    expect(prefs.layerStaggerMs, 300);
    expect(prefs.originMode, ThemeOriginMode.control);
    expect(prefs.direction, ThemeWipeDirection.leftToRight);
    expect(prefs.gradientMode, ThemeGradientMode.themeAccents);
    expect(prefs.layerOrder, ThemeLayerOrder.backToFront);
    expect(prefs.customColorA, '#3F51D8');
  });
}
