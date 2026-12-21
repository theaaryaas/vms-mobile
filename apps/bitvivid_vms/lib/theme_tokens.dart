import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class AccentTheme {
  const AccentTheme(this.id, this.name, this.darkColor, this.lightColor);
  final int id;
  final String name;
  final Color darkColor;
  final Color lightColor;

  Color color(bool dark) => dark ? darkColor : lightColor;
}

const kAccentThemes = [
  AccentTheme(0, 'Royal', Color(0xFF8C9BFF), Color(0xFF3F51D8)),
  AccentTheme(1, 'Ocean', Color(0xFF38BDF8), Color(0xFF0369A1)),
  AccentTheme(2, 'Forest', Color(0xFF4ADE80), Color(0xFF15803D)),
  AccentTheme(3, 'Ember', Color(0xFFFB923C), Color(0xFFC2410C)),
  AccentTheme(4, 'Graphite', Color(0xFFCBD5E1), Color(0xFF374151)),
];

AccentTheme accentThemeById(int id) => kAccentThemes[id.clamp(0, kAccentThemes.length - 1)];

class ThemeTokens {
  const ThemeTokens({
    required this.dark,
    required this.themeId,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceRaised,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.videoTileBackground,
    required this.scrim,
    required this.accent,
    required this.onAccent,
    required this.accentHover,
    required this.accentPressed,
    required this.accentSubtle,
    required this.focusRing,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.neutral,
  });

  final bool dark;
  final int themeId;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceRaised;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textDisabled;
  final Color videoTileBackground;
  final Color scrim;
  final Color accent;
  final Color onAccent;
  final Color accentHover;
  final Color accentPressed;
  final Color accentSubtle;
  final Color focusRing;
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;
  final Color neutral;

  /// Selected toggle / chip fill. Dark uses the accent; light a 28% wash.
  Color get selectedFill => dark ? accent : Color.lerp(surface, accent, 0.28)!;
  Color get onSelectedFill => dark ? onAccent : textPrimary;
  Color get controlHover => accent.withValues(alpha: dark ? 0.22 : 0.14);

  Color badgeFill(Color status) {
    var mix = 0.14;
    var fill = Color.lerp(surface, status, mix)!;
    while (wcagContrast(status, fill) < 4.5 && mix > 0.02) {
      mix -= 0.02;
      fill = Color.lerp(surface, status, mix)!;
    }
    return wcagContrast(status, fill) >= 4.5 ? fill : surface;
  }

  static const _lightBg = Color(0xFFF5F7FA);
  static const _lightSurface = Color(0xFFFFFFFF);
  static const _lightAlt = Color(0xFFEEF1F5);
  static const _lightRaised = Color(0xFFFFFFFF);
  static const _lightBorder = Color(0xFFD5DBE3);
  static const _lightBorderStrong = Color(0xFF9AA4B2);
  static const _lightText = Color(0xFF111827);
  static const _lightMuted = Color(0xFF4B5563);
  static const _lightDisabled = Color(0xFF9CA3AF);
  static const _lightTile = Color(0xFFDDE3EA);
  static const _lightScrim = Color(0x66111827);

  static const _darkBg = Color(0xFF0F1115);
  static const _darkSurface = Color(0xFF171A21);
  static const _darkAlt = Color(0xFF1F232C);
  static const _darkRaised = Color(0xFF232833);
  static const _darkBorder = Color(0xFF2E3440);
  static const _darkBorderStrong = Color(0xFF4B5563);
  static const _darkText = Color(0xFFF3F4F6);
  static const _darkMuted = Color(0xFFA7AFBD);
  static const _darkDisabled = Color(0xFF6B7280);
  static const _darkTile = Color(0xFF0B0D12);
  static const _darkScrim = Color(0x99000000);

  static const _onAccentLight = Color(0xFFFFFFFF);
  static const _onAccentDark = Color(0xFF0B0D12);
  /// Windows caption close-button hover (OS convention, not a palette accent).
  static const captionCloseHover = Color(0xFFE81123);

  static ThemeTokens resolve({required bool dark, required int themeId}) {
    final spec = accentThemeById(themeId);
    final accent = spec.color(dark);
    final surface = dark ? _darkSurface : _lightSurface;
    return ThemeTokens(
      dark: dark,
      themeId: spec.id,
      background: dark ? _darkBg : _lightBg,
      surface: surface,
      surfaceAlt: dark ? _darkAlt : _lightAlt,
      surfaceRaised: dark ? _darkRaised : _lightRaised,
      border: _minContrast(dark ? _darkBorder : _lightBorder, surface, 3),
      borderStrong: _minContrast(dark ? _darkBorderStrong : _lightBorderStrong, surface, 3),
      textPrimary: dark ? _darkText : _lightText,
      textSecondary: dark ? _darkMuted : _lightMuted,
      textDisabled: dark ? _darkDisabled : _lightDisabled,
      videoTileBackground: dark ? _darkTile : _lightTile,
      scrim: dark ? _darkScrim : _lightScrim,
      accent: accent,
      onAccent: _onAccentFor(accent, dark),
      accentHover: _shift(accent, dark ? 0.08 : -0.08),
      accentPressed: _shift(accent, dark ? 0.16 : -0.16),
      accentSubtle: Color.lerp(surface, accent, dark ? 0.18 : 0.12)!,
      focusRing: accent,
      success: dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
      warning: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
      danger: dark ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
      info: dark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8),
      neutral: dark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280),
    );
  }

  static Color _shift(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.08, 0.94)).toColor();
  }

  static Color _onAccentFor(Color accent, bool dark) {
    final preferred = dark ? _onAccentDark : _onAccentLight;
    if (wcagContrast(preferred, accent) >= 4.5) return preferred;
    return wcagContrast(_onAccentLight, accent) >= wcagContrast(_onAccentDark, accent)
        ? _onAccentLight
        : _onAccentDark;
  }

  static Color _minContrast(Color fg, Color bg, double minRatio) {
    if (wcagContrast(fg, bg) >= minRatio) return fg;
    var hsl = HSLColor.fromColor(fg);
    for (var i = 0; i < 28; i++) {
      final up = hsl.withLightness((hsl.lightness + 0.035).clamp(0.0, 1.0)).toColor();
      final down = hsl.withLightness((hsl.lightness - 0.035).clamp(0.0, 1.0)).toColor();
      final next = wcagContrast(up, bg) >= wcagContrast(down, bg) ? up : down;
      if (wcagContrast(next, bg) >= minRatio) return next;
      hsl = HSLColor.fromColor(next);
    }
    return hsl.toColor();
  }

  static Color _lerp(Color a, Color b, double t) => Color.lerp(a, b, t.clamp(0.0, 1.0))!;

  static ThemeTokens lerp(ThemeTokens a, ThemeTokens b, double t) {
    Color L(Color x, Color y) => _lerp(x, y, t);
    return ThemeTokens(
      dark: t < 0.5 ? a.dark : b.dark,
      themeId: t < 0.5 ? a.themeId : b.themeId,
      background: L(a.background, b.background),
      surface: L(a.surface, b.surface),
      surfaceAlt: L(a.surfaceAlt, b.surfaceAlt),
      surfaceRaised: L(a.surfaceRaised, b.surfaceRaised),
      border: L(a.border, b.border),
      borderStrong: L(a.borderStrong, b.borderStrong),
      textPrimary: L(a.textPrimary, b.textPrimary),
      textSecondary: L(a.textSecondary, b.textSecondary),
      textDisabled: L(a.textDisabled, b.textDisabled),
      videoTileBackground: L(a.videoTileBackground, b.videoTileBackground),
      scrim: L(a.scrim, b.scrim),
      accent: L(a.accent, b.accent),
      onAccent: L(a.onAccent, b.onAccent),
      accentHover: L(a.accentHover, b.accentHover),
      accentPressed: L(a.accentPressed, b.accentPressed),
      accentSubtle: L(a.accentSubtle, b.accentSubtle),
      focusRing: L(a.focusRing, b.focusRing),
      success: L(a.success, b.success),
      warning: L(a.warning, b.warning),
      danger: L(a.danger, b.danger),
      info: L(a.info, b.info),
      neutral: L(a.neutral, b.neutral),
    );
  }

  /// Group progresses: 0 background, 1 navigation, 2 header, 3 cards, 4 content.
  static ThemeTokens layeredLerp(ThemeTokens a, ThemeTokens b, List<double> p) {
    double g(int i) => (i < p.length ? p[i] : 1).clamp(0.0, 1.0).toDouble();
    Color L(Color x, Color y, int group) => _lerp(x, y, g(group));
    // Text rides with the surface it sits on (background + cards) so contrast holds.
    final textT = math.max(g(0), math.max(g(3), g(4)));
    return ThemeTokens(
      dark: g(0) < 0.5 ? a.dark : b.dark,
      themeId: g(4) < 0.5 ? a.themeId : b.themeId,
      background: L(a.background, b.background, 0),
      videoTileBackground: L(a.videoTileBackground, b.videoTileBackground, 0),
      scrim: L(a.scrim, b.scrim, 0),
      surfaceAlt: L(a.surfaceAlt, b.surfaceAlt, 1),
      surface: L(a.surface, b.surface, 3),
      surfaceRaised: L(a.surfaceRaised, b.surfaceRaised, 3),
      border: L(a.border, b.border, 3),
      borderStrong: L(a.borderStrong, b.borderStrong, 3),
      textPrimary: _lerp(a.textPrimary, b.textPrimary, textT),
      textSecondary: _lerp(a.textSecondary, b.textSecondary, textT),
      textDisabled: _lerp(a.textDisabled, b.textDisabled, textT),
      accent: L(a.accent, b.accent, 4),
      onAccent: L(a.onAccent, b.onAccent, 4),
      accentHover: L(a.accentHover, b.accentHover, 4),
      accentPressed: L(a.accentPressed, b.accentPressed, 4),
      accentSubtle: L(a.accentSubtle, b.accentSubtle, 4),
      focusRing: L(a.focusRing, b.focusRing, 4),
      success: L(a.success, b.success, 4),
      warning: L(a.warning, b.warning, 4),
      danger: L(a.danger, b.danger, 4),
      info: L(a.info, b.info, 4),
      neutral: L(a.neutral, b.neutral, 4),
    );
  }
}

double wcagLuminance(Color c) {
  double lin(double ch) {
    return ch <= 0.04045 ? ch / 12.92 : math.pow((ch + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

double wcagContrast(Color a, Color b) {
  final l1 = wcagLuminance(a);
  final l2 = wcagLuminance(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}
