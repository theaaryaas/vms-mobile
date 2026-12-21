import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Exclusive boxed selector matching Monitor Tree/Views: r8 track, r6 segments.
class AppSegBar extends StatelessWidget {
  const AppSegBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.expanded = true,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    Widget chip(int i) {
      final on = i == selectedIndex;
      final child = Material(
        color: on ? Midnight.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: () {
            if (i != selectedIndex) onSelected(i);
          },
          borderRadius: BorderRadius.circular(6),
          hoverColor: Midnight.hoverFill,
          splashColor: Midnight.primary.withValues(alpha: 0.22),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Text(
              labels[i],
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: on ? Midnight.onPrimaryContainer : Midnight.muted,
              ),
            ),
          ),
        ),
      );
      return Semantics(
        button: true,
        selected: on,
        label: labels[i],
        child: child,
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Midnight.lowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Midnight.line),
      ),
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            if (expanded) Expanded(child: chip(i)) else chip(i),
        ],
      ),
    );
  }
}
