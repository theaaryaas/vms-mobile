import 'package:material_ui/material_ui.dart';

import '../playback/playback_logic.dart';
import '../theme.dart';

class SeekHover extends StatefulWidget {
  const SeekHover({super.key, required this.day, required this.child});

  final DateTime day;
  final Widget child;

  @override
  State<SeekHover> createState() => _SeekHoverState();
}

class _SeekHoverState extends State<SeekHover> {
  double? _t;
  double _x = 0;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onHover: (e) {
        final box = context.findRenderObject();
        if (box is! RenderBox || box.size.width <= 0) return;
        setState(() {
          _x = e.localPosition.dx.clamp(0.0, box.size.width);
          _t = (_x / box.size.width).clamp(0.0, 1.0);
        });
      },
      onExit: (_) => setState(() => _t = null),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (_t != null)
            Positioned(
              left: (_x - 28).clamp(0.0, 4000),
              top: -18,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Midnight.lowest.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(formatDayClock(widget.day, _t!), style: mono(size: 10, color: Midnight.text)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
