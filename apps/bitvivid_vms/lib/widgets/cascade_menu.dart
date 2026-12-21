import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

const _kGap = 4.0;
const _kMinWidth = 196.0;
const _kMaxWidth = 280.0;
const _kMaxHeight = 420.0;
const _kCloseDelay = Duration(milliseconds: 180);

/// One row in a nested context menu. Leaves have [value]; parents have [children].
class CascadeItem {
  const CascadeItem({
    required this.label,
    this.value,
    this.icon,
    this.checked,
    this.danger = false,
    this.enabled = true,
    this.children,
  }) : separator = false;

  const CascadeItem.separator()
      : label = '',
        value = null,
        icon = null,
        checked = null,
        danger = false,
        enabled = true,
        children = null,
        separator = true;

  final String label;
  final String? value;
  final IconData? icon;
  final bool? checked;
  final bool danger;
  final bool enabled;
  final List<CascadeItem>? children;
  final bool separator;
}

class CascadeMenuController {
  _CascadeMenuAnchorState? _state;

  bool get isOpen => _state?._isOpen ?? false;

  void open({required Offset position}) => _state?._open(position);

  void close() => _state?._close();
}

/// Right-click host that shows a Midnight cascade overlay (submenus prefer left).
class CascadeMenuAnchor extends StatefulWidget {
  const CascadeMenuAnchor({
    super.key,
    required this.items,
    required this.onSelect,
    required this.builder,
    this.child,
  });

  final List<CascadeItem> items;
  final void Function(String value) onSelect;
  final Widget Function(BuildContext context, CascadeMenuController controller, Widget? child) builder;
  final Widget? child;

  @override
  State<CascadeMenuAnchor> createState() => _CascadeMenuAnchorState();
}

void _releaseOverlay(OverlayEntry? entry) {
  if (entry == null) return;
  entry.remove();
  entry.dispose();
}

class _CascadeMenuAnchorState extends State<CascadeMenuAnchor> {
  final _controller = CascadeMenuController();
  OverlayEntry? _entry;
  var _disposed = false;

  bool get _isOpen => _entry != null;

  @override
  void initState() {
    super.initState();
    _controller._state = this;
  }

  @override
  void dispose() {
    _disposed = true;
    _controller._state = null;
    _dropOverlay();
    super.dispose();
  }

  void _open(Offset globalPosition) {
    if (_disposed || !mounted) return;
    _dropOverlay();
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder: (ctx) {
        final box = overlay.context.findRenderObject() as RenderBox?;
        final cursor = (box != null && box.hasSize) ? box.globalToLocal(globalPosition) : globalPosition;
        return _CascadeBarrier(
          onDismiss: _close,
          child: CustomSingleChildLayout(
            delegate: _CursorMenuDelegate(cursor: cursor),
            child: _CascadePanel(
              items: widget.items,
              onSelect: (value) {
                if (_disposed) return;
                widget.onSelect(value);
                _close();
              },
              onDismiss: _close,
            ),
          ),
        );
      },
    );
    _entry = entry;
    overlay.insert(entry);
    if (_disposed || !mounted) {
      _dropOverlay();
      return;
    }
    setState(() {});
  }

  void _dropOverlay() {
    final entry = _entry;
    _entry = null;
    _releaseOverlay(entry);
  }

  void _close() {
    if (_disposed) {
      _dropOverlay();
      return;
    }
    _dropOverlay();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    _controller._state = this;
    return widget.builder(context, _controller, widget.child);
  }
}

class _CascadeBarrier extends StatelessWidget {
  const _CascadeBarrier({required this.onDismiss, required this.child});
  final VoidCallback onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            onSecondaryTap: onDismiss,
          ),
        ),
        Focus(
          autofocus: true,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
              onDismiss();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: child,
        ),
      ],
    );
  }
}

class _CursorMenuDelegate extends SingleChildLayoutDelegate {
  _CursorMenuDelegate({required this.cursor});
  final Offset cursor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      minWidth: _kMinWidth,
      maxWidth: _kMaxWidth,
      maxHeight: constraints.maxHeight.clamp(0, _kMaxHeight),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    var x = cursor.dx;
    var y = cursor.dy;
    if (x + childSize.width > size.width) x = size.width - childSize.width;
    if (y + childSize.height > size.height) y = size.height - childSize.height;
    if (x < 0) x = 0;
    if (y < 0) y = 0;
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(covariant _CursorMenuDelegate oldDelegate) => oldDelegate.cursor != cursor;
}

/// Places [child] beside [anchor] (overlay-local), preferring the right side.
class _AdjacentMenuDelegate extends SingleChildLayoutDelegate {
  _AdjacentMenuDelegate({required this.anchor});
  final Rect anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      minWidth: _kMinWidth,
      maxWidth: _kMaxWidth,
      maxHeight: constraints.maxHeight.clamp(0, _kMaxHeight),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final rightX = anchor.right + _kGap;
    final leftX = anchor.left - childSize.width - _kGap;
    final fitsRight = rightX + childSize.width <= size.width;
    final fitsLeft = leftX >= 0;
    final double x;
    if (fitsRight) {
      x = rightX;
    } else if (fitsLeft) {
      x = leftX;
    } else {
      final spaceRight = size.width - anchor.right;
      final spaceLeft = anchor.left;
      x = (spaceRight >= spaceLeft ? rightX : leftX).clamp(0.0, (size.width - childSize.width).clamp(0.0, size.width));
    }
    var y = anchor.top;
    if (y + childSize.height > size.height) y = size.height - childSize.height;
    if (y < 0) y = 0;
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(covariant _AdjacentMenuDelegate oldDelegate) => oldDelegate.anchor != anchor;
}

class _CascadePanel extends StatefulWidget {
  const _CascadePanel({
    required this.items,
    required this.onSelect,
    required this.onDismiss,
    this.onHoverEnter,
    this.onHoverExit,
  });

  final List<CascadeItem> items;
  final void Function(String value) onSelect;
  final VoidCallback onDismiss;
  final VoidCallback? onHoverEnter;
  final VoidCallback? onHoverExit;

  @override
  State<_CascadePanel> createState() => _CascadePanelState();
}

class _CascadePanelState extends State<_CascadePanel> {
  OverlayEntry? _childEntry;
  int? _openIndex;
  Timer? _closeTimer;
  var _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _closeTimer?.cancel();
    _closeTimer = null;
    _removeChild();
    super.dispose();
  }

  void _cancelClose() {
    _closeTimer?.cancel();
    _closeTimer = null;
    if (_disposed) return;
    widget.onHoverEnter?.call();
  }

  void _scheduleClose() {
    if (_disposed) return;
    widget.onHoverExit?.call();
    _closeTimer?.cancel();
    _closeTimer = Timer(_kCloseDelay, () {
      if (_disposed || !mounted) return;
      _removeChild();
      setState(() => _openIndex = null);
    });
  }

  void _removeChild() {
    final entry = _childEntry;
    _childEntry = null;
    _releaseOverlay(entry);
  }

  Rect? _overlayLocal(Rect global) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final box = overlay.context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return Rect.fromPoints(box.globalToLocal(global.topLeft), box.globalToLocal(global.bottomRight));
  }

  void _openChild(int index, Rect globalAnchor, List<CascadeItem> children) {
    if (_disposed || !mounted) return;
    _cancelClose();
    final local = _overlayLocal(globalAnchor);
    if (local == null) return;
    _removeChild();
    _openIndex = index;
    _childEntry = OverlayEntry(
      builder: (ctx) {
        final box = Overlay.of(ctx, rootOverlay: true).context.findRenderObject() as RenderBox?;
        final anchor = (box != null && box.hasSize)
            ? Rect.fromPoints(box.globalToLocal(globalAnchor.topLeft), box.globalToLocal(globalAnchor.bottomRight))
            : local;
        return CustomSingleChildLayout(
          delegate: _AdjacentMenuDelegate(anchor: anchor),
          child: _CascadePanel(
            items: children,
            onSelect: widget.onSelect,
            onDismiss: widget.onDismiss,
            onHoverEnter: _cancelClose,
            onHoverExit: _scheduleClose,
          ),
        );
      },
    );
    Overlay.of(context, rootOverlay: true).insert(_childEntry!);
    if (_disposed || !mounted) {
      _removeChild();
      return;
    }
    setState(() {});
  }

  void _onRowEnter(int index, CascadeItem item, BuildContext rowContext) {
    if (_disposed || !mounted) return;
    _cancelClose();
    if (item.children != null && item.children!.isNotEmpty) {
      final box = rowContext.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final origin = box.localToGlobal(Offset.zero);
      _openChild(index, origin & box.size, item.children!);
    } else if (_openIndex != null) {
      _scheduleClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _cancelClose(),
      onExit: (_) => _scheduleClose(),
      child: Focus(
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
            widget.onDismiss();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Material(
        color: Midnight.cardHigh,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.45),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: Midnight.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: _kMinWidth, maxWidth: _kMaxWidth, maxHeight: _kMaxHeight),
          child: IntrinsicWidth(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < widget.items.length; i++) _row(i, widget.items[i]),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _row(int index, CascadeItem item) {
    if (item.separator) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Divider(height: 1, thickness: 1, color: Midnight.line),
      );
    }
    final hasChildren = item.children != null && item.children!.isNotEmpty;
    final open = _openIndex == index;
    final fg = item.danger ? Midnight.error : Midnight.text;
    return Builder(
      builder: (rowContext) {
        return MouseRegion(
          onEnter: (_) => _onRowEnter(index, item, rowContext),
          child: InkWell(
            onTap: !item.enabled
                ? null
                : () {
                    if (hasChildren) {
                      _onRowEnter(index, item, rowContext);
                    } else if (item.value != null) {
                      widget.onSelect(item.value!);
                    }
                  },
            hoverColor: item.danger ? Midnight.errorContainer : Midnight.cardHighest,
            child: ColoredBox(
              color: open ? Midnight.cardHighest : Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    _leading(item),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg),
                      ),
                    ),
                    if (hasChildren) Icon(Icons.chevron_right, size: 16, color: Midnight.muted),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

Widget _leading(CascadeItem item) {
  if (item.checked == true) {
    return Icon(Icons.check, size: 16, color: item.danger ? Midnight.error : Midnight.primary);
  }
  if (item.icon != null) {
    return Icon(item.icon, size: 16, color: item.danger ? Midnight.error : Midnight.muted);
  }
  return const SizedBox(width: 16, height: 16);
}
