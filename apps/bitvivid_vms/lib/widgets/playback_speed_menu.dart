import 'package:material_ui/material_ui.dart';

import '../playback/playback_logic.dart';
import '../theme.dart';
import 'hover_tip.dart';

class PlaybackSpeedMenu extends StatelessWidget {
  const PlaybackSpeedMenu({super.key, required this.rate, required this.onSelected, this.compact = false});

  final double rate;
  final ValueChanged<double> onSelected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final label = '${rate.round()}x';
    return MenuAnchor(
      menuChildren: [
        for (final sp in playbackSpeedChoices)
          MenuItemButton(
            onPressed: () => onSelected(sp),
            child: Text('${sp.round()}x', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
      ],
      builder: (context, controller, _) {
        return HoverTip(
          message: 'Playback speed',
          child: InkWell(
            onTap: () => controller.isOpen ? controller.close() : controller.open(),
            borderRadius: BorderRadius.circular(8),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Midnight.cardHigh,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Midnight.line),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(compact ? 6 : 8, compact ? 4 : 6, compact ? 4 : 6, compact ? 4 : 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: mono(size: 11, color: Midnight.text, weight: FontWeight.w700)),
                    const SizedBox(width: 2),
                    Icon(Icons.arrow_drop_down, size: 18, color: Midnight.muted),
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
