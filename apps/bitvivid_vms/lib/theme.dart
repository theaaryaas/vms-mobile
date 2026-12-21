import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'theme_tokens.dart';

export 'theme_tokens.dart';

/// Runtime token bus used by existing screens. Values come from [ThemeTokens].
class Midnight {
  static bool dark = true;
  static Color accent = kAccentThemes.first.darkColor;
  static ThemeTokens tokens = ThemeTokens.resolve(dark: true, themeId: 0);
  static Color? _chromeOverride;
  static Color? _headerOverride;
  static final revision = ValueNotifier<int>(0);
  static int _revMs = 0;
  static bool _revQueued = false;

  static void apply({required bool darkMode, required int themeId}) {
    dark = darkMode;
    tokens = ThemeTokens.resolve(dark: darkMode, themeId: themeId);
    accent = tokens.accent;
    _chromeOverride = null;
    _headerOverride = null;
    _bumpRevision(immediate: true);
  }

  static void applyTokens(ThemeTokens next, {Color? chrome, Color? header}) {
    dark = next.dark;
    tokens = next;
    accent = next.accent;
    _chromeOverride = chrome;
    _headerOverride = header;
    _bumpRevision();
  }

  static void _bumpRevision({bool immediate = false}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (immediate || now - _revMs >= 64) {
      _revQueued = false;
      _revMs = now;
      revision.value++;
      return;
    }
    if (_revQueued) return;
    _revQueued = true;
    Future<void>.delayed(const Duration(milliseconds: 64), () {
      _revQueued = false;
      _revMs = DateTime.now().millisecondsSinceEpoch;
      revision.value++;
    });
  }

  static Color get bg => tokens.background;
  static Color get chrome => _chromeOverride ?? tokens.surface;
  static Color get header => _headerOverride ?? tokens.surface;
  static Color get side => tokens.surfaceAlt;
  static Color get card => tokens.surface;
  /// Raised control / selected row. Must differ from [side] and [lowest].
  static Color get cardHigh => dark
      ? tokens.surfaceRaised
      : Color.lerp(tokens.surfaceAlt, tokens.border, 0.42)!;
  static Color get cardHighest => dark
      ? Color.lerp(tokens.surfaceRaised, tokens.border, 0.28)!
      : Color.lerp(tokens.surfaceAlt, tokens.border, 0.62)!;
  static Color get line => tokens.border;
  static Color get text => tokens.textPrimary;
  static Color get muted => tokens.textSecondary;
  static Color get primary => tokens.accent;
  static Color get onPrimary => tokens.onAccent;
  /// Selected toggle / nav blob. Dark uses the accent; light uses a 28% wash.
  static Color get primaryContainer => tokens.selectedFill;
  static Color get onPrimaryContainer => tokens.onSelectedFill;
  static Color get hoverFill => tokens.controlHover;
  static Color get green => tokens.success;
  static Color get successContainer => tokens.badgeFill(tokens.success);
  static Color get onSuccessContainer => tokens.success;
  static Color get secondary => tokens.info;
  static Color get secondaryContainer => tokens.badgeFill(tokens.info);
  static Color get onSecondaryContainer => tokens.info;
  static Color get error => tokens.danger;
  static Color get errorContainer => tokens.badgeFill(tokens.danger);
  static Color get onErrorContainer => tokens.danger;
  static Color get infoContainer => tokens.badgeFill(tokens.info);
  static Color get onInfoContainer => tokens.info;
  static Color get tertiaryContainer => tokens.badgeFill(tokens.warning);
  static Color get onTertiaryContainer => tokens.warning;
  static Color get tile => tokens.videoTileBackground;
  static Color get warning => tokens.warning;
  /// Inset well for segmented tracks and search fields.
  static Color get lowest => dark ? tokens.background : Color.lerp(tokens.surfaceAlt, tokens.border, 0.22)!;
}

ThemeData midnightTheme({bool dark = true, int themeId = 0, ThemeTokens? tokens}) {
  final t = tokens ?? ThemeTokens.resolve(dark: dark, themeId: themeId);
  final selectedFill = t.selectedFill;
  final onSelected = t.onSelectedFill;
  final scheme = (dark ? ColorScheme.dark : ColorScheme.light)(
    primary: t.accent,
    onPrimary: t.onAccent,
    primaryContainer: selectedFill,
    onPrimaryContainer: onSelected,
    secondary: t.info,
    onSecondary: t.onAccent,
    secondaryContainer: selectedFill,
    onSecondaryContainer: onSelected,
    surface: t.background,
    onSurface: t.textPrimary,
    outline: t.border,
    error: t.danger,
    onError: t.onAccent,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: t.background,
    canvasColor: t.background,
    cardColor: t.surface,
    dividerColor: t.border,
    fontFamily: 'Segoe UI',
    colorScheme: scheme,
    appBarTheme: AppBarTheme(backgroundColor: t.surface, foregroundColor: t.textPrimary),
    dialogTheme: DialogThemeData(
      backgroundColor: t.surfaceRaised,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: t.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(color: t.textPrimary, fontSize: 13),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 700),
      showDuration: const Duration(milliseconds: 1200),
      decoration: BoxDecoration(color: t.surfaceRaised, borderRadius: BorderRadius.circular(6)),
      textStyle: TextStyle(color: t.textPrimary, fontSize: 12),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: t.accent,
      thumbColor: t.accent,
      overlayColor: t.accent.withValues(alpha: 0.16),
      inactiveTrackColor: t.border,
      tickMarkShape: SliderTickMarkShape.noTickMark,
      showValueIndicator: ShowValueIndicator.onDrag,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.onAccent : t.surface),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.accent : t.border),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(t.surfaceRaised),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(8),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.accent,
        foregroundColor: t.onAccent,
        disabledBackgroundColor: t.border,
        disabledForegroundColor: t.textDisabled,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.textPrimary,
        side: BorderSide(color: t.borderStrong),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: t.accent),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.surfaceAlt,
      hintStyle: TextStyle(color: t.textDisabled),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: t.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: t.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: t.focusRing, width: 2)),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(t.borderStrong),
      thickness: const WidgetStatePropertyAll(8),
      radius: const Radius.circular(8),
      crossAxisMargin: 2,
      mainAxisMargin: 2,
      thumbVisibility: const WidgetStatePropertyAll(true),
    ),
    focusColor: t.focusRing.withValues(alpha: 0.24),
    hoverColor: t.controlHover,
    highlightColor: t.accent.withValues(alpha: 0.12),
    splashColor: t.accent.withValues(alpha: 0.18),
    chipTheme: ChipThemeData(
      color: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return selectedFill;
        return t.surfaceAlt;
      }),
      backgroundColor: t.surfaceAlt,
      selectedColor: selectedFill,
      disabledColor: t.surfaceAlt,
      checkmarkColor: onSelected,
      labelStyle: TextStyle(color: t.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
      secondaryLabelStyle: TextStyle(color: onSelected, fontSize: 12, fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
      side: BorderSide(color: t.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      showCheckmark: false,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        side: WidgetStatePropertyAll(BorderSide(color: t.border)),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return selectedFill;
          return t.surfaceAlt;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onSelected;
          return t.textSecondary;
        }),
        overlayColor: WidgetStatePropertyAll(t.controlHover),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
        ),
      ),
    ),
  );
}

TextStyle mono({Color? color, double size = 11, FontWeight? weight}) {
  return TextStyle(
    fontFamily: 'Consolas',
    color: color ?? Midnight.muted,
    fontSize: size,
    fontWeight: weight,
  );
}

/// Compact status pill matching LIVE (radius 99, 10px, w700).
class FeedPill extends StatelessWidget {
  const FeedPill({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.leading,
    this.compact = false,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Widget? leading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            leading!,
            SizedBox(width: compact ? 4 : 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 9 : 10,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}
