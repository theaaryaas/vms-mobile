import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Sliding rounded highlight. Stretch along the travel axis mid-flight, then settle.
class LiquidBlob extends StatefulWidget {
  const LiquidBlob({
    super.key,
    required this.rect,
    required this.color,
    required this.borderRadius,
    this.selectionKey,
  });

  /// Target rect in the parent [Stack] coordinates. Null hides the blob.
  final Rect? rect;

  /// When this changes, play the droplet animation. Layout-only [rect] updates follow with no stretch.
  final Object? selectionKey;
  final Color color;
  final BorderRadius borderRadius;

  static Duration durationFor(double distancePx, {required bool reduceMotion}) {
    if (reduceMotion) return Duration.zero;
    final ms = (280 + distancePx / 4).round().clamp(250, 450);
    return Duration(milliseconds: ms);
  }

  @override
  State<LiquidBlob> createState() => _LiquidBlobState();
}

class _LiquidBlobState extends State<LiquidBlob> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final CurvedAnimation _curve;
  Rect? _from;
  Rect? _to;
  Object? _selectionKey;
  Rect? _lastDrawn;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this);
    _curve = CurvedAnimation(parent: _c, curve: Curves.easeInOutCubic);
    _from = widget.rect;
    _to = widget.rect;
    _selectionKey = widget.selectionKey;
    _c.value = 1;
    _c.addListener(_onTick);
  }

  void _onTick() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      return;
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(LiquidBlob oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.rect;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final keyChanged = widget.selectionKey != _selectionKey;
    if (next == null) {
      _from = null;
      _to = null;
      _selectionKey = widget.selectionKey;
      _lastDrawn = null;
      _c.stop();
      return;
    }
    if (keyChanged) {
      _from = _lastDrawn ?? _to ?? next;
      _to = next;
      _selectionKey = widget.selectionKey;
      if (reduce || _from == next) {
        _from = next;
        _c.stop();
        return;
      }
      final dist = (_from!.center - next.center).distance;
      _c.duration = LiquidBlob.durationFor(dist, reduceMotion: false);
      _c.forward(from: 0);
      return;
    }
    if (_to != next) {
      _c.stop();
      _from = next;
      _to = next;
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _c.dispose();
    super.dispose();
  }

  Rect? _painted() {
    final a = _from;
    final b = _to;
    if (b == null) return null;
    if (a == null || a == b) return b;
    final t = _curve.value;
    final cx = lerpDouble(a.center.dx, b.center.dx, t)!;
    final cy = lerpDouble(a.center.dy, b.center.dy, t)!;
    final baseW = lerpDouble(a.width, b.width, t)!;
    final baseH = lerpDouble(a.height, b.height, t)!;
    final dist = (b.center - a.center).distance;
    final span = math.max(baseH, baseW);
    final stretch = math.sin(math.pi * t) * 0.35 * (span <= 0 ? 0 : (dist / span).clamp(0.0, 1.0));
    final vertical = (b.center.dy - a.center.dy).abs() >= (b.center.dx - a.center.dx).abs();
    final w = vertical ? baseW * (1 - stretch * 0.25) : baseW * (1 + stretch);
    final h = vertical ? baseH * (1 + stretch) : baseH * (1 - stretch * 0.25);
    return Rect.fromCenter(center: Offset(cx, cy), width: w, height: h);
  }

  @override
  Widget build(BuildContext context) {
    final rect = _painted();
    _lastDrawn = rect;
    if (rect == null || rect.width <= 0 || rect.height <= 0) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: widget.borderRadius,
            ),
          ),
        ),
      ),
    );
  }
}

Rect? rectInAncestor(GlobalKey ancestor, GlobalKey item) {
  final track = ancestor.currentContext?.findRenderObject();
  final box = item.currentContext?.findRenderObject();
  if (track is! RenderBox || box is! RenderBox) return null;
  if (!track.hasSize || !box.hasSize || !track.attached || !box.attached) return null;
  final origin = track.globalToLocal(box.localToGlobal(Offset.zero));
  return origin & box.size;
}
