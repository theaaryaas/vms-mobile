import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme.dart';
import 'theme_transition_settings.dart';

class ThemeBootstrap {
  const ThemeBootstrap({
    required this.dark,
    required this.themeId,
    required this.followSystem,
    required this.transition,
  });

  final bool dark;
  final int themeId;
  final bool followSystem;
  final ThemeTransitionPrefs transition;

  Color get windowBackground => ThemeTokens.resolve(dark: dark, themeId: themeId).background;

  static Future<ThemeBootstrap> load() async {
    final p = await SharedPreferences.getInstance();
    final follow = p.getBool('themeFollowSystem') ?? false;
    final themeId = (p.getInt('themeId') ?? 0).clamp(0, kAccentThemes.length - 1);
    var dark = p.getBool('darkMode') ?? true;
    if (follow) {
      dark = SchedulerBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    }
    Midnight.apply(darkMode: dark, themeId: themeId);
    final transition = ThemeTransitionPrefs.fromStore(
      effectId: p.getString('themeTransitionEffect'),
      animationEnabled: p.getBool('themeAnimationEnabled'),
      inkDurationMs: p.getInt('themeInkDurationMs') ?? p.getInt('themeAnimationDurationMs'),
      fadeDurationMs: p.getInt('themeFadeDurationMs'),
      delayMs: p.getInt('themeAnimationDelayMs'),
      wipeDurationMs: p.getInt('themeWipeDurationMs'),
      circleDurationMs: p.getInt('themeCircleDurationMs'),
      frostDurationMs: p.getInt('themeFrostDurationMs'),
      sweepDurationMs: p.getInt('themeSweepDurationMs'),
      layeredDurationMs: p.getInt('themeLayeredDurationMs'),
      fadeEasing: p.getString('themeFadeEasing'),
      wipeEasing: p.getString('themeWipeEasing'),
      circleEasing: p.getString('themeCircleEasing'),
      frostEasing: p.getString('themeFrostEasing'),
      sweepEasing: p.getString('themeSweepEasing'),
      layeredEasing: p.getString('themeLayeredEasing'),
      originMode: p.getString('themeOriginMode'),
      direction: p.getString('themeWipeDirection'),
      wipeSoftnessPct: p.getInt('themeWipeSoftness'),
      circleSoftnessPct: p.getInt('themeCircleSoftness'),
      blurPx: p.getInt('themeFrostBlurPx'),
      gradientMode: p.getString('themeGradientMode'),
      customColorA: p.getString('themeCustomColorA'),
      customColorB: p.getString('themeCustomColorB'),
      customColorC: p.getString('themeCustomColorC'),
      bandWidthPct: p.getInt('themeBandWidthPct'),
      layerStaggerMs: p.getInt('themeLayerStaggerMs'),
      layerOrder: p.getString('themeLayerOrder'),
    );
    return ThemeBootstrap(
      dark: dark,
      themeId: themeId,
      followSystem: follow,
      transition: transition,
    );
  }
}
