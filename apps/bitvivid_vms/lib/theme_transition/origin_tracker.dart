import 'package:material_ui/material_ui.dart';

class OriginTracker {
  Offset? lastPointer;
  DateTime? lastPointerAt;

  void record(Offset global) {
    lastPointer = global;
    lastPointerAt = DateTime.now();
  }

  Offset resolve({
    required Size windowSize,
    Offset? controlCenter,
    Offset? focusCenter,
  }) {
    if (controlCenter != null) return _clamp(controlCenter, windowSize);
    final at = lastPointerAt;
    final p = lastPointer;
    if (p != null && at != null && DateTime.now().difference(at) < const Duration(seconds: 10)) {
      return _clamp(p, windowSize);
    }
    if (focusCenter != null) return _clamp(focusCenter, windowSize);
    return Offset(windowSize.width / 2, windowSize.height / 2);
  }

  static Offset _clamp(Offset p, Size size) {
    return Offset(
      p.dx.clamp(0.0, size.width),
      p.dy.clamp(0.0, size.height),
    );
  }
}

Offset? renderBoxCenter(BuildContext? context, {RenderObject? ancestor}) {
  if (context == null) return null;
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  final center = box.size.center(Offset.zero);
  if (ancestor != null) {
    return box.localToGlobal(center, ancestor: ancestor);
  }
  return box.localToGlobal(center);
}

Offset? focusedControlCenter({RenderObject? ancestor}) {
  final ctx = FocusManager.instance.primaryFocus?.context;
  return renderBoxCenter(ctx, ancestor: ancestor);
}
