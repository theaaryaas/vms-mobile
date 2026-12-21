import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/liquid_nav.dart';

class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.child, this.height});

  final Widget child;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Midnight.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Midnight.line),
      ),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }
}

class SettingsModeChip extends StatelessWidget {
  const SettingsModeChip({
    super.key,
    required this.label,
    this.icon,
    required this.on,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final IconData? icon;
  final bool on;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = on ? Midnight.onPrimaryContainer : Midnight.muted;
    final boxed = _SettingsChipShape.of(context);
    final radius = boxed ? 6.0 : 99.0;
    return Semantics(
      button: true,
      selected: on,
      enabled: enabled,
      label: label,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(radius),
        hoverColor: Midnight.hoverFill,
        splashColor: Midnight.primary.withValues(alpha: 0.22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
            ),
          ]),
        ),
      ),
    );
  }
}

class SettingsChipGroup extends StatefulWidget {
  const SettingsChipGroup({super.key, required this.children, this.boxed = false});

  final List<Widget> children;
  /// Boxed r8/r6 track (settings tabs). Pills stay for Light/Dark/System.
  final bool boxed;

  @override
  State<SettingsChipGroup> createState() => _SettingsChipGroupState();
}

class _SettingsChipGroupState extends State<SettingsChipGroup> {
  final _trackKey = GlobalKey();
  List<GlobalKey> _keys = [];
  Rect? _rect;
  int? _blobIndex;
  var _measureQueued = false;

  @override
  void initState() {
    super.initState();
    _keys = List.generate(widget.children.length, (_) => GlobalKey());
  }

  @override
  void didUpdateWidget(SettingsChipGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.children.length != widget.children.length) {
      _keys = List.generate(widget.children.length, (_) => GlobalKey());
    }
    _queueMeasure();
  }

  int? get _selectedIndex {
    for (var i = 0; i < widget.children.length; i++) {
      final child = widget.children[i];
      if (child is SettingsModeChip && child.on) return i;
    }
    return null;
  }

  void _queueMeasure() {
    if (_measureQueued) return;
    _measureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureQueued = false;
      if (!mounted) return;
      final index = _selectedIndex;
      if (index == null || index >= _keys.length) return;
      final next = rectInAncestor(_trackKey, _keys[index]);
      if (next == null) return;
      if (next == _rect && index == _blobIndex) return;
      setState(() {
        _rect = next;
        _blobIndex = index;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    _queueMeasure();
    final boxed = widget.boxed;
    final radius = boxed ? 8.0 : 99.0;
    final inner = boxed ? 6.0 : 99.0;
    return _SettingsChipShape(
      boxed: boxed,
      child: Container(
        padding: EdgeInsets.all(boxed ? 3 : 4),
        decoration: BoxDecoration(
          color: Midnight.lowest,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: Midnight.line),
        ),
        child: Stack(
          key: _trackKey,
          alignment: Alignment.centerLeft,
          clipBehavior: Clip.none,
          children: [
            LiquidBlob(
              rect: _rect,
              selectionKey: _blobIndex,
              color: Midnight.primaryContainer,
              borderRadius: BorderRadius.circular(inner),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < widget.children.length; i++)
                  KeyedSubtree(key: _keys[i], child: widget.children[i]),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsChipShape extends InheritedWidget {
  const _SettingsChipShape({required this.boxed, required super.child});

  final bool boxed;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SettingsChipShape>()?.boxed ?? false;

  @override
  bool updateShouldNotify(_SettingsChipShape oldWidget) => boxed != oldWidget.boxed;
}

class SettingsStatusPill extends StatelessWidget {
  const SettingsStatusPill({super.key, required this.label, this.ok = false});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: ok ? Midnight.successContainer : Midnight.cardHighest,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: ok ? Midnight.onSuccessContainer : Midnight.muted,
        ),
      ),
    );
  }
}

class SettingsOverrideRow extends StatelessWidget {
  const SettingsOverrideRow({
    super.key,
    required this.title,
    required this.follow,
    required this.onChanged,
  });

  final String title;
  final bool follow;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: Midnight.text)),
                const SizedBox(height: 2),
                Text(
                  follow ? 'Follow immediately' : 'Defer until next shift',
                  style: TextStyle(color: Midnight.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          PopupMenuButton<bool>(
            tooltip: 'Theme follow mode',
            color: Midnight.cardHighest,
            initialValue: follow,
            onSelected: onChanged,
            itemBuilder: (context) => [
              const PopupMenuItem(value: true, child: Text('Follow immediately')),
              const PopupMenuItem(value: false, child: Text('Defer until next shift')),
            ],
            child: SettingsStatusPill(label: follow ? 'Synced' : 'Deferred', ok: follow),
          ),
        ],
      ),
    );
  }
}
