import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

const hoverTipCardKey = ValueKey('hover-tip-card');

/// Compact hover label. Uses a root [OverlayEntry] so the card sizes to the
/// text instead of inheriting the overlay's tight constraints (which painted
/// a full-workspace panel).
class HoverTip extends StatefulWidget {
  const HoverTip({
    super.key,
    required this.message,
    required this.child,
    this.wait = const Duration(milliseconds: 200),
  });

  final String message;
  final Widget child;
  final Duration wait;

  @override
  State<HoverTip> createState() => _HoverTipState();
}

class _HoverTipState extends State<HoverTip> with WidgetsBindingObserver {
  Timer? _wait;
  OverlayEntry? _entry;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant HoverTip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.message.isEmpty || widget.message != oldWidget.message) {
      _hide();
    }
  }

  @override
  void didChangeMetrics() => _hide();

  @override
  void deactivate() {
    _hide();
    super.deactivate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _wait?.cancel();
    _hide();
    super.dispose();
  }

  void _arm() {
    _wait?.cancel();
    if (widget.message.isEmpty) return;
    _wait = Timer(widget.wait, () {
      if (mounted) _show();
    });
  }

  void _disarm() {
    _wait?.cancel();
    _hide();
  }

  void _show() {
    _hide();
    if (!mounted || widget.message.isEmpty) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    final target = box.localToGlobal(Offset.zero) & box.size;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final message = widget.message;
    _entry = OverlayEntry(
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        return IgnorePointer(
          child: CustomSingleChildLayout(
            delegate: _HoverTipDelegate(
              target: target,
              viewport: mq.size,
              padding: mq.padding,
            ),
            child: Material(
              key: hoverTipCardKey,
              elevation: 4,
              shadowColor: Colors.black26,
              color: Midnight.cardHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
                side: BorderSide(color: Midnight.line),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  message,
                  softWrap: false,
                  style: TextStyle(color: Midnight.text, fontSize: 12, height: 1.2),
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_entry!);
  }

  void _hide() {
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.message.isEmpty) return widget.child;
    return Semantics(
      tooltip: widget.message,
      child: MouseRegion(
        onEnter: (_) => _arm(),
        onExit: (_) => _disarm(),
        child: widget.child,
      ),
    );
  }
}

class _HoverTipDelegate extends SingleChildLayoutDelegate {
  _HoverTipDelegate({
    required this.target,
    required this.viewport,
    required this.padding,
  });

  final Rect target;
  final Size viewport;
  final EdgeInsets padding;

  static const _gap = 6.0;
  static const _margin = 4.0;

  @override
  Size getSize(BoxConstraints constraints) => constraints.biggest;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxW = (viewport.width - padding.horizontal - _margin * 2).clamp(48.0, viewport.width);
    return BoxConstraints(maxWidth: maxW, maxHeight: viewport.height);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final leftMin = padding.left + _margin;
    final leftMax = viewport.width - padding.right - childSize.width - _margin;
    var x = target.center.dx - childSize.width / 2;
    if (leftMax >= leftMin) {
      x = x.clamp(leftMin, leftMax);
    } else {
      x = leftMin;
    }

    final topMin = padding.top + _margin;
    final topMax = viewport.height - padding.bottom - childSize.height - _margin;
    var y = target.top - _gap - childSize.height;
    if (y < topMin) y = target.bottom + _gap;
    if (topMax >= topMin) {
      y = y.clamp(topMin, topMax);
    } else {
      y = topMin;
    }
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(covariant _HoverTipDelegate oldDelegate) {
    return oldDelegate.target != target || oldDelegate.viewport != viewport || oldDelegate.padding != padding;
  }
}
