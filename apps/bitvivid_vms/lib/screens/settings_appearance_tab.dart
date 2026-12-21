import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../theme_transition/theme_transition.dart';
import 'appearance_preview.dart';
import 'settings_widgets.dart';

class SettingsAppearanceTab extends StatefulWidget {
  const SettingsAppearanceTab({super.key});

  static const themes = kAccentThemes;

  @override
  State<SettingsAppearanceTab> createState() => _SettingsAppearanceTabState();
}

class _SettingsAppearanceTabState extends State<SettingsAppearanceTab> {
  final _previewKey = GlobalKey<LiveThemePreviewState>();

  Offset? _origin(BuildContext context) {
    final scope = ThemeTransitionScope.maybeOf(context);
    return renderBoxCenter(
      context,
      ancestor: scope?.captureKey.currentContext?.findRenderObject(),
    );
  }

  Future<void> _previewChip(AppState s, AccentTheme theme, BuildContext chipContext) async {
    final service = ThemeTransitionScope.maybeOf(context)?.service;
    final origin = _origin(chipContext);
    if (service != null) {
      await service.applySelection(
        dark: s.darkMode,
        themeId: theme.id,
        origin: origin,
        persist: false,
        preview: true,
        source: 'themeChip',
      );
    } else {
      s.setPreviewThemeId(theme.id);
    }
  }

  Future<void> _cancelPreview(AppState s, BuildContext chipContext) async {
    final service = ThemeTransitionScope.maybeOf(context)?.service;
    if (service != null) {
      await service.applySelection(
        dark: s.darkMode,
        themeId: s.themeId,
        origin: _origin(chipContext),
        persist: false,
        preview: false,
        source: 'cancelPreview',
      );
    } else {
      s.discardThemePreview();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final dark = context.select<AppState, bool>((st) => st.darkMode);
    final themeId = context.select<AppState, int>((st) => st.effectiveThemeId);
    final previewing = context.select<AppState, bool>((st) => st.isThemePreviewing);
    final current = accentThemeById(themeId);
    final tokens = ThemeTokens.resolve(dark: dark, themeId: themeId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Workspace Theme', style: TextStyle(fontWeight: FontWeight.w700, color: Midnight.text)),
                  const Spacer(),
                  if (previewing)
                    Text('Previewing: ${current.name}', style: TextStyle(color: Midnight.muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 12),
              FocusTraversalGroup(
                policy: WidgetOrderTraversalPolicy(),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in SettingsAppearanceTab.themes)
                      _AccentChip(
                        theme: t,
                        dark: dark,
                        selected: themeId == t.id,
                        onSelected: () => _previewChip(s, t, context),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    if (previewing)
                      TextButton(
                        onPressed: () => _cancelPreview(s, context),
                        child: const Text('Cancel preview'),
                      ),
                    OutlinedButton(
                      onPressed: () {
                        if (previewing) s.applyThemePreview();
                        s.saveClientPrefs();
                      },
                      child: const Text('Defer'),
                    ),
                    FilledButton(
                      onPressed: () {
                        if (previewing) {
                          s.applyThemePreview();
                        } else {
                          s.saveClientPrefs();
                        }
                      },
                      child: const Text('Apply Theme'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _ThemeTransitionCard(
          onPreviewPane: () => _previewKey.currentState?.playTransition(),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked = constraints.maxWidth < 860;
            final preview = SizedBox(
              height: 280,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Text('Live Preview', style: TextStyle(fontWeight: FontWeight.w700, color: Midnight.text)),
                  ),
                  Expanded(
                    child: RepaintBoundary(
                      child: LiveThemePreview(
                        key: _previewKey,
                        tokens: tokens,
                      ),
                    ),
                  ),
                ],
              ),
            );
            final overrides = _ViewOverrides();
            if (stacked) {
              return Column(
                children: [
                  preview,
                  const SizedBox(height: 16),
                  overrides,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: preview),
                const SizedBox(width: 16),
                Expanded(child: overrides),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AccentChip extends StatefulWidget {
  const _AccentChip({
    required this.theme,
    required this.dark,
    required this.selected,
    required this.onSelected,
  });

  final AccentTheme theme;
  final bool dark;
  final bool selected;
  final VoidCallback onSelected;

  @override
  State<_AccentChip> createState() => _AccentChipState();
}

class _AccentChipState extends State<_AccentChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final t = ThemeTokens.resolve(dark: widget.dark, themeId: widget.theme.id);
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.theme.name,
      child: Focus(
        onFocusChange: (v) => setState(() => _focused = v),
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.arrowRight || event.logicalKey == LogicalKeyboardKey.arrowDown) {
            node.nextFocus();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowLeft || event.logicalKey == LogicalKeyboardKey.arrowUp) {
            node.previousFocus();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.space) {
            widget.onSelected();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.onSelected,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? t.selectedFill : t.accentSubtle,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: _focused ? t.focusRing : (selected ? t.accent : t.border),
                  width: _focused ? 2 : 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: t.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: selected ? t.onSelectedFill.withValues(alpha: 0.45) : t.border, width: 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    widget.theme.name,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected ? t.onSelectedFill : t.textPrimary,
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.check, size: 14, color: t.onSelectedFill),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewOverrides extends StatelessWidget {
  const _ViewOverrides();

  @override
  Widget build(BuildContext context) {
    final follows = context.select<AppState, (bool, bool, bool, bool, bool, bool, int)>(
      (s) => (
        s.viewFollowTheme['monitor'] ?? true,
        s.viewFollowTheme['sites'] ?? true,
        s.viewFollowTheme['alerts'] ?? false,
        s.viewFollowTheme['maps'] ?? true,
        s.viewFollowTheme['playback'] ?? true,
        s.darkMode,
        s.effectiveThemeId,
      ),
    );
    final s = context.read<AppState>();
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Per-View Overrides', style: TextStyle(fontWeight: FontWeight.w700, color: Midnight.text)),
          const SizedBox(height: 6),
          Text(
            'Choose which views follow the theme immediately or wait until the next shift.',
            style: TextStyle(color: Midnight.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          SettingsOverrideRow(title: 'Monitor Live Wall', follow: follows.$1, onChanged: (v) => s.setViewFollowsTheme('monitor', v)),
          SettingsOverrideRow(title: 'Sites & Connection', follow: follows.$2, onChanged: (v) => s.setViewFollowsTheme('sites', v)),
          SettingsOverrideRow(title: 'Alerts & Incidents', follow: follows.$3, onChanged: (v) => s.setViewFollowsTheme('alerts', v)),
          SettingsOverrideRow(title: 'GIS', follow: follows.$4, onChanged: (v) => s.setViewFollowsTheme('maps', v)),
          SettingsOverrideRow(title: 'Playback', follow: follows.$5, onChanged: (v) => s.setViewFollowsTheme('playback', v)),
        ],
      ),
    );
  }
}

class _ThemeTransitionCard extends StatelessWidget {
  const _ThemeTransitionCard({required this.onPreviewPane});

  final VoidCallback onPreviewPane;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final prefs = s.themeTransition;
    final none = prefs.effect == ThemeTransitionEffect.none;
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Theme Transition', style: TextStyle(fontWeight: FontWeight.w700, color: Midnight.text)),
          const SizedBox(height: 4),
          Text(
            'How Light and Dark mode replace each other across the window.',
            style: TextStyle(color: Midnight.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          const Text('Transition', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          _TransitionDropdown(
            value: prefs.effect,
            onChanged: (v) => s.setThemeTransition(prefs.copyWith(effect: v)),
          ),
          const SizedBox(height: 6),
          Text(prefs.effect.description, style: TextStyle(color: Midnight.muted, fontSize: 12)),
          const SizedBox(height: 12),
          _TickedSlider(
            label: 'Animation Duration',
            value: none ? prefs.inkDurationMs : prefs.durationMs,
            min: none ? kInkMinDurationMs : prefs.durationMin,
            max: none ? kInkMaxDurationMs : prefs.durationMax,
            step: none ? 100 : prefs.durationStep,
            suffix: 'ms',
            enabled: !none,
            disabledHint: 'Not used when Transition is None',
            onChanged: (v) => s.setThemeTransition(prefs.copyWith(durationMs: v)),
          ),
          _TickedSlider(
            label: 'Start Delay',
            value: prefs.delayMs,
            min: kInkMinDelayMs,
            max: kInkMaxDelayMs,
            step: 10,
            suffix: 'ms',
            enabled: !none,
            disabledHint: 'Not used when Transition is None',
            onChanged: (v) => s.setThemeTransition(prefs.copyWith(delayMs: v)),
          ),
          if (prefs.effect.usesEasing)
            _OptionDropdown<ThemeEasing>(
              label: 'Easing',
              value: prefs.easing,
              values: ThemeEasing.values,
              name: (e) => e.label,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(easing: v)),
            ),
          if (prefs.effect.usesOrigin)
            _OptionDropdown<ThemeOriginMode>(
              label: 'Origin',
              value: prefs.originMode,
              values: ThemeOriginMode.values,
              name: (e) => e.label,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(originMode: v)),
            ),
          if (prefs.effect.usesDirection)
            _OptionDropdown<ThemeWipeDirection>(
              label: 'Direction',
              value: prefs.direction,
              values: ThemeWipeDirection.values,
              name: (e) => e.label,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(direction: v)),
            ),
          if (prefs.effect == ThemeTransitionEffect.directionalWipe)
            _TickedSlider(
              label: 'Edge Softness',
              value: prefs.wipeSoftnessPct,
              min: 0,
              max: 100,
              step: 1,
              suffix: '%',
              enabled: true,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(wipeSoftnessPct: v)),
            ),
          if (prefs.effect == ThemeTransitionEffect.circularReveal)
            _TickedSlider(
              label: 'Edge Softness',
              value: prefs.circleSoftnessPct,
              min: 0,
              max: 100,
              step: 1,
              suffix: '%',
              enabled: true,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(circleSoftnessPct: v)),
            ),
          if (prefs.effect == ThemeTransitionEffect.frostGlass)
            _TickedSlider(
              label: 'Blur Strength',
              value: prefs.blurPx,
              min: 0,
              max: kFrostMaxBlurPx,
              step: 1,
              suffix: 'px',
              enabled: true,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(blurPx: v)),
            ),
          if (prefs.effect == ThemeTransitionEffect.gradientSweep) ...[
            _OptionDropdown<ThemeGradientMode>(
              label: 'Gradient Colours',
              value: prefs.gradientMode,
              values: ThemeGradientMode.values,
              name: (e) => e.label,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(gradientMode: v)),
            ),
            if (prefs.gradientMode == ThemeGradientMode.custom)
              _HexRow(
                a: prefs.customColorA,
                b: prefs.customColorB,
                c: prefs.customColorC,
                onChanged: (a, b, c) => s.setThemeTransition(prefs.copyWith(customColorA: a, customColorB: b, customColorC: c)),
              ),
            _TickedSlider(
              label: 'Band Width',
              value: prefs.bandWidthPct,
              min: 10,
              max: 60,
              step: 1,
              suffix: '%',
              enabled: true,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(bandWidthPct: v)),
            ),
          ],
          if (prefs.effect == ThemeTransitionEffect.layeredSurface) ...[
            _TickedSlider(
              label: 'Layer Stagger',
              value: prefs.layerStaggerMs,
              min: 0,
              max: 300,
              step: 10,
              suffix: 'ms',
              enabled: true,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(layerStaggerMs: v)),
            ),
            _OptionDropdown<ThemeLayerOrder>(
              label: 'Layer Order',
              value: prefs.layerOrder,
              values: ThemeLayerOrder.values,
              name: (e) => e.label,
              onChanged: (v) => s.setThemeTransition(prefs.copyWith(layerOrder: v)),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton(
                onPressed: () => s.setThemeTransition(prefs.resetSelected()),
                child: const Text('Reset to defaults'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: onPreviewPane,
                child: const Text('Preview Transition'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TransitionDropdown extends StatelessWidget {
  const _TransitionDropdown({required this.value, required this.onChanged});

  final ThemeTransitionEffect value;
  final ValueChanged<ThemeTransitionEffect> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return MenuAnchor(
          alignmentOffset: const Offset(0, 6),
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(Midnight.cardHighest),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            elevation: const WidgetStatePropertyAll(8),
            shadowColor: WidgetStatePropertyAll(Midnight.text.withValues(alpha: 0.28)),
            minimumSize: WidgetStatePropertyAll(Size(width, 0)),
            maximumSize: WidgetStatePropertyAll(Size(width, 560)),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
          ),
          builder: (context, controller, _) {
            return Material(
              color: Midnight.lowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: Midnight.line),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => controller.isOpen ? controller.close() : controller.open(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(value.label, style: TextStyle(fontSize: 13, color: Midnight.text)),
                      ),
                      Icon(Icons.arrow_drop_down, color: Midnight.muted),
                    ],
                  ),
                ),
              ),
            );
          },
          menuChildren: [
            for (final e in ThemeTransitionEffect.values)
              MenuItemButton(
                onPressed: () => onChanged(e),
                style: ButtonStyle(
                  backgroundColor: WidgetStatePropertyAll(
                    e == value ? Midnight.primaryContainer : Midnight.cardHighest,
                  ),
                ),
                child: SizedBox(
                  width: width - 24,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: e == value ? Midnight.onPrimaryContainer : Midnight.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          e.description,
                          style: TextStyle(
                            fontSize: 11,
                            color: e == value ? Midnight.onPrimaryContainer.withValues(alpha: 0.78) : Midnight.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _OptionDropdown<T> extends StatelessWidget {
  const _OptionDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.name,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> values;
  final String Function(T) name;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Midnight.text)),
          const SizedBox(height: 6),
          InputDecorator(
            decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                items: [
                  for (final v in values)
                    DropdownMenuItem(value: v, child: Text(name(v), style: const TextStyle(fontSize: 13))),
                ],
                onChanged: (v) {
                  if (v != null) onChanged(v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HexRow extends StatelessWidget {
  const _HexRow({required this.a, required this.b, required this.c, required this.onChanged});
  final String a;
  final String b;
  final String c;
  final void Function(String a, String b, String c) onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(child: _HexField(label: 'Colour 1', value: a, onChanged: (v) => onChanged(v, b, c))),
          const SizedBox(width: 8),
          Expanded(child: _HexField(label: 'Colour 2', value: b, onChanged: (v) => onChanged(a, v, c))),
          const SizedBox(width: 8),
          Expanded(child: _HexField(label: 'Colour 3', value: c, onChanged: (v) => onChanged(a, b, v))),
        ],
      ),
    );
  }
}

class _HexField extends StatelessWidget {
  const _HexField({required this.label, required this.value, required this.onChanged});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value,
      style: const TextStyle(fontSize: 12),
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: onChanged,
    );
  }
}

class _TickedSlider extends StatefulWidget {
  const _TickedSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.enabled,
    required this.onChanged,
    this.onChangeEnd,
    this.suffix = 'ms',
    this.disabledHint = '',
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final bool enabled;
  final String suffix;
  final String disabledHint;
  final ValueChanged<int> onChanged;
  final ValueChanged<int>? onChangeEnd;

  @override
  State<_TickedSlider> createState() => _TickedSliderState();
}

class _TickedSliderState extends State<_TickedSlider> {
  int? _drag;

  @override
  void didUpdateWidget(covariant _TickedSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _drag == null) {
      // parent committed a new value
    }
  }

  int get _shown => _drag ?? widget.value;

  List<int> get _ticks {
    final span = widget.max - widget.min;
    return [
      widget.min,
      widget.min + (span * 0.25).round(),
      widget.min + (span * 0.5).round(),
      widget.min + (span * 0.75).round(),
      widget.max,
    ];
  }

  int _snap(double v) {
    final snapped = ((v - widget.min) / widget.step).round() * widget.step + widget.min;
    return snapped.clamp(widget.min, widget.max);
  }

  @override
  Widget build(BuildContext context) {
    final divisions = ((widget.max - widget.min) / widget.step).round().clamp(1, 400);
    final slider = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${widget.label}: $_shown ${widget.suffix}', style: TextStyle(fontSize: 13, color: Midnight.text)),
        Slider(
          min: widget.min.toDouble(),
          max: widget.max.toDouble(),
          divisions: divisions,
          value: _shown.toDouble().clamp(widget.min.toDouble(), widget.max.toDouble()),
          label: '$_shown ${widget.suffix}',
          semanticFormatterCallback: (v) => '${v.round()} ${widget.suffix}',
          onChanged: widget.enabled
              ? (v) {
                  setState(() => _drag = _snap(v));
                }
              : null,
          onChangeEnd: widget.enabled
              ? (v) {
                  final next = _snap(v);
                  setState(() => _drag = null);
                  widget.onChanged(next);
                  widget.onChangeEnd?.call(next);
                }
              : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final tick in _ticks)
                Text('$tick', style: TextStyle(fontSize: 10, color: Midnight.muted)),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
    return Semantics(
      label: widget.label,
      slider: true,
      value: '$_shown ${widget.suffix}',
      child: widget.enabled
          ? slider
          : Tooltip(message: widget.disabledHint, child: Opacity(opacity: 0.45, child: IgnorePointer(child: slider))),
    );
  }
}
