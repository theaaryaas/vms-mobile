import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../layout/wall_presets.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/app_seg_bar.dart';

Future<void> openLayoutDialog(BuildContext context) {
  final s = context.read<AppState>();
  return showDialog<void>(
    context: context,
    builder: (_) => LayoutDialog(app: s),
  );
}

class LayoutDialog extends StatefulWidget {
  const LayoutDialog({super.key, required this.app});
  final AppState app;

  @override
  State<LayoutDialog> createState() => _LayoutDialogState();
}

class _LayoutDialogState extends State<LayoutDialog> {
  late bool _presetsTab;
  late WallPreset _preset;
  late String _aspect;
  late int _cols;
  late int _rows;
  late String _large;
  late String _position;

  @override
  void initState() {
    super.initState();
    final s = widget.app;
    _aspect = s.wallAspect;
    _preset = s.wallPreset;
    _presetsTab = _preset.id != 'custom';
    _cols = _preset.columns.clamp(1, 10);
    _rows = _preset.rows.clamp(1, 10);
    _large = 'none';
    _position = 'topLeft';
  }

  void _selectPreset(WallPreset p) {
    if (!p.enabled) return;
    setState(() {
      _preset = p;
      _cols = p.columns;
      _rows = p.rows;
    });
  }

  void _rebuildCustom() {
    setState(() {
      _preset = customGrid(_cols, _rows, large: _large, position: _position);
    });
  }

  void _apply() {
    widget.app.applyWallLayout(_preset, aspect: _aspect);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: Midnight.chrome,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 980,
          maxHeight: size.height * 0.9,
          minWidth: size.width < 760 ? size.width - 48 : 720,
          minHeight: 420,
        ),
        child: SizedBox(
          width: 960,
          height: 620,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Layout & Aspect Ratio', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    ),
                    IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: _leftPane()),
                      const SizedBox(width: 12),
                      SizedBox(width: 248, child: _aspectPane()),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_preset.label} — ${_preset.slotCount} camera${_preset.slotCount == 1 ? '' : 's'} per screen',
                        style: TextStyle(color: Midnight.muted, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _preset.enabled ? _apply : null,
                      child: const Text('Apply'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _leftPane() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Midnight.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Midnight.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            child: AppSegBar(
              expanded: false,
              labels: const ['Layout Presets', 'Custom Grid'],
              selectedIndex: _presetsTab ? 0 : 1,
              onSelected: (i) {
                if (i == 0) {
                  setState(() => _presetsTab = true);
                } else {
                  _presetsTab = false;
                  _rebuildCustom();
                }
              },
            ),
          ),
          Expanded(
            child: _presetsTab ? _presetsBody() : _customBody(),
          ),
        ],
      ),
    );
  }

  Widget _presetsBody() {
    const order = [
      WallPreset.catSplit,
      WallPreset.catOneLarge,
      WallPreset.catMulti,
      WallPreset.catCentre,
      WallPreset.catGrids,
    ];
    final catalog = wallPresetCatalog();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      children: [
        for (final cat in order) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8, top: 4),
            child: Text(cat, style: TextStyle(color: Midnight.muted, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in catalog.where((e) => e.category == cat))
                _PresetCard(
                  preset: p,
                  selected: _preset.id == p.id,
                  onTap: () => _selectPreset(p),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _customBody() {
    final largeOk = _large == 'none' || largeFits(_cols, _rows, _largeW, _largeH);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 12,
          children: [
            _dropdown<int>(
              label: 'Columns',
              value: _cols,
              items: [for (var n = 1; n <= 10; n++) n],
              name: (n) => '$n',
              onChanged: (v) {
                _cols = v;
                _rebuildCustom();
              },
            ),
            _dropdown<int>(
              label: 'Rows',
              value: _rows,
              items: [for (var n = 1; n <= 10; n++) n],
              name: (n) => '$n',
              onChanged: (v) {
                _rows = v;
                _rebuildCustom();
              },
            ),
            _dropdown<String>(
              label: 'Large Tile',
              value: _large,
              items: [
                for (final o in kCustomLargeOptions)
                  if (o.$1 == 'none' || largeFits(_cols, _rows, o.$3, o.$4)) o.$1,
              ],
              name: (id) {
                for (final o in kCustomLargeOptions) {
                  if (o.$1 == id) return o.$2;
                }
                return id;
              },
              onChanged: (v) {
                _large = v;
                _rebuildCustom();
              },
            ),
            _dropdown<String>(
              label: 'Position',
              value: _position,
              items: [for (final o in kCustomPositions) o.$1],
              name: (id) {
                for (final o in kCustomPositions) {
                  if (o.$1 == id) return o.$2;
                }
                return id;
              },
              onChanged: largeOk && _large != 'none'
                  ? (v) {
                      _position = v;
                      _rebuildCustom();
                    }
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Preview', style: TextStyle(color: Midnight.muted, fontSize: 11, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Midnight.lowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Midnight.line),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: WallLayoutPreview(preset: _preset, highlightLarge: true),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '$_cols × $_rows Grid (${_preset.slotCount}) — ${_preset.slotCount} cameras per screen',
          style: TextStyle(color: Midnight.muted, fontSize: 12),
        ),
      ],
    );
  }

  int get _largeW {
    for (final o in kCustomLargeOptions) {
      if (o.$1 == _large) return o.$3;
    }
    return 0;
  }

  int get _largeH {
    for (final o in kCustomLargeOptions) {
      if (o.$1 == _large) return o.$4;
    }
    return 0;
  }

  Widget _dropdown<T>({
    required String label,
    required T value,
    required List<T> items,
    required String Function(T) name,
    required ValueChanged<T>? onChanged,
  }) {
    final v = items.contains(value) ? value : items.first;
    return SizedBox(
      width: 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Midnight.muted, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          DropdownButtonFormField<T>(
            key: ValueKey(v),
            initialValue: v,
            isExpanded: true,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Midnight.lowest,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            items: [
              for (final i in items) DropdownMenuItem(value: i, child: Text(name(i), style: const TextStyle(fontSize: 13))),
            ],
            onChanged: onChanged == null ? null : (nv) { if (nv != null) onChanged(nv); },
          ),
        ],
      ),
    );
  }

  Widget _aspectPane() {
    const items = <(String id, String title, String sub, IconData icon)>[
      ('16:9', '16:9', 'Widescreen', Icons.crop_16_9),
      ('4:3', '4:3', 'Standard', Icons.crop_landscape),
      ('1:1', '1:1', 'Square', Icons.crop_square),
      ('9:16', '9:16', 'Portrait', Icons.crop_portrait),
      ('fill', 'Fill', 'Stretch to Screen', Icons.fullscreen),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Midnight.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Midnight.line),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        children: [
          Text('Aspect Ratio', style: TextStyle(color: Midnight.muted, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final e in items) ...[
            _AspectCard(
              title: e.$2,
              subtitle: e.$3,
              icon: e.$4,
              selected: _aspect == e.$1,
              onTap: () => setState(() => _aspect = e.$1),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({required this.preset, required this.selected, required this.onTap});
  final WallPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: preset.enabled ? preset.label : 'Exceeds 100 cameras per screen',
      child: Material(
        color: selected ? Midnight.primaryContainer : Midnight.lowest,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: preset.enabled ? onTap : null,
          borderRadius: BorderRadius.circular(10),
          hoverColor: Midnight.hoverFill,
          splashColor: Midnight.primary.withValues(alpha: 0.18),
          child: Opacity(
            opacity: preset.enabled ? 1 : 0.45,
            child: Container(
              width: 92,
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: selected ? Midnight.primary : Midnight.line, width: selected ? 1.6 : 1),
              ),
              child: Column(
                children: [
                  SizedBox(height: 48, child: WallLayoutPreview(preset: preset, highlightLarge: true)),
                  const SizedBox(height: 6),
                  Text(
                    preset.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: selected ? Midnight.onPrimaryContainer : Midnight.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AspectCard extends StatelessWidget {
  const _AspectCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Midnight.primaryContainer : Midnight.lowest,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        hoverColor: Midnight.hoverFill,
        splashColor: Midnight.primary.withValues(alpha: 0.18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? Midnight.primary : Midnight.line, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 18,
                color: selected ? Midnight.onPrimaryContainer : Midnight.muted,
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 18, color: selected ? Midnight.onPrimaryContainer : Midnight.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: selected ? Midnight.onPrimaryContainer : Midnight.text,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: selected ? Midnight.onPrimaryContainer.withValues(alpha: 0.78) : Midnight.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WallLayoutPreview extends StatelessWidget {
  const WallLayoutPreview({super.key, required this.preset, this.highlightLarge = false});
  final WallPreset preset;
  final bool highlightLarge;

  @override
  Widget build(BuildContext context) {
    final cols = preset.columns.clamp(1, 20);
    final rows = preset.rows.clamp(1, 20);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth / cols;
        final h = c.maxHeight / rows;
        final gap = 1.2;
        return Stack(
          children: [
            for (final cell in preset.cells)
              Positioned(
                left: cell.col * w + gap,
                top: cell.row * h + gap,
                width: (cell.colSpan * w - gap * 2).clamp(1.0, c.maxWidth),
                height: (cell.rowSpan * h - gap * 2).clamp(1.0, c.maxHeight),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cell.isLarge && highlightLarge ? Midnight.primary : Midnight.cardHighest,
                    borderRadius: BorderRadius.circular(2),
                    border: Border.all(color: Midnight.line, width: 0.6),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
