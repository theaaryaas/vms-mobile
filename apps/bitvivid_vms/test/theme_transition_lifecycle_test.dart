import 'package:bitvivid_vms/main.dart';
import 'package:bitvivid_vms/screens/appearance_preview.dart';
import 'package:bitvivid_vms/screens/settings_page.dart';
import 'package:bitvivid_vms/state/app_state.dart';
import 'package:bitvivid_vms/theme.dart';
import 'package:bitvivid_vms/theme_transition/theme_transition.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget lifecycleHarness(AppState state) {
  return ChangeNotifierProvider.value(
    value: state,
    child: MaterialApp(
      themeAnimationDuration: Duration.zero,
      home: ThemeTransitionHost(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ThemeCaptureLayer(
              child: const Scaffold(body: SettingsPage()),
            ),
            const ThemeTransitionOverlay(),
          ],
        ),
      ),
    ),
  );
}

ThemeTransitionPrefs shortPrefs(ThemeTransitionEffect effect) {
  return ThemeTransitionPrefs(
    effect: effect,
    delayMs: 0,
    fadeDurationMs: 80,
    inkDurationMs: 80,
    wipeDurationMs: 80,
    circleDurationMs: 80,
    frostDurationMs: 80,
    sweepDurationMs: 80,
    layeredDurationMs: 80,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WindowsThemeBridge.nativeHooks = false;
    ThemeTransitionTrace.reset();
    ThemeTransitionTrace.enabled = true;
  });

  tearDown(() {
    WindowsThemeBridge.nativeHooks = true;
    ThemeTransitionTrace.enabled = false;
    ThemeTransitionTrace.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  ThemeTransitionController controllerOf(WidgetTester tester) {
    final ctx = tester.element(find.byType(SettingsPage));
    return ThemeTransitionControllerScope.of(ctx);
  }

  ThemeTransitionService serviceOf(WidgetTester tester) {
    final ctx = tester.element(find.byType(SettingsPage));
    return ThemeTransitionScope.of(ctx).service;
  }

  testWidgets('overlay starts a run once and does not restart after completion', (tester) async {
    final ctrl = ThemeTransitionController();
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ThemeTransitionControllerScope(
          controller: ctrl,
          child: const ThemeTransitionOverlay(),
        ),
      ),
    );
    ctrl.begin(kind: ThemeTransitionKind.fade, durationMs: 120);
    ctrl.play();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(ctrl.beginCount, 1);
    expect(ctrl.playing, isFalse);
    expect(ctrl.kind, ThemeTransitionKind.fade);
    await tester.pump(const Duration(milliseconds: 400));
    expect(ctrl.beginCount, 1);
    expect(ctrl.playing, isFalse);
    ctrl.finish();
    expect(ctrl.finishCount, 1);
  });

  testWidgets('redundant Light/Dark request does not start a transition', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false, initialDark: true);
    state.setThemeTransition(shortPrefs(ThemeTransitionEffect.fade));
    await tester.pumpWidget(lifecycleHarness(state));
    await settle(tester);

    final ctrl = controllerOf(tester);
    await tester.tap(find.text('Dark').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.darkMode, isTrue);
    expect(ctrl.beginCount, 0);
    expect(ThemeTransitionTrace.duplicates, greaterThanOrEqualTo(1));
  });

  testWidgets('one Light/Dark change starts exactly one overlay run', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false, initialDark: true);
    state.setThemeTransition(shortPrefs(ThemeTransitionEffect.fade));
    await tester.pumpWidget(lifecycleHarness(state));
    await settle(tester);

    final ctrl = controllerOf(tester);
    await tester.tap(find.text('Light').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(state.darkMode, isFalse);
    expect(ThemeTransitionTrace.starts, 1);
    expect(ThemeTransitionTrace.completions, 1);
    expect(ctrl.beginCount, lessThanOrEqualTo(1));
    expect(ctrl.finishCount, ctrl.beginCount);
    expect(ctrl.kind, ThemeTransitionKind.idle);
    expect(ctrl.busy, isFalse);
  });

  testWidgets('rapid Light then Dark keeps the latest theme without stacking runs', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false, initialDark: true);
    state.setThemeTransition(shortPrefs(ThemeTransitionEffect.fade));
    await tester.pumpWidget(lifecycleHarness(state));
    await settle(tester);

    final ctrl = controllerOf(tester);
    await tester.tap(find.text('Light').first);
    await tester.pump();
    await tester.tap(find.text('Dark').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(state.darkMode, isTrue);
    expect(ctrl.beginCount, lessThanOrEqualTo(2));
    expect(ctrl.finishCount, ctrl.beginCount);
    expect(ctrl.kind, ThemeTransitionKind.idle);
    expect(ctrl.busy, isFalse);
  });

  testWidgets('Preview Transition plays once in the pane and does not persist', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false, initialDark: true);
    state.setThemeTransition(shortPrefs(ThemeTransitionEffect.none));
    await tester.pumpWidget(lifecycleHarness(state));
    await settle(tester);

    final preview = tester.state<LiveThemePreviewState>(find.byType(LiveThemePreview));
    await tester.tap(find.text('Preview Transition'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(state.darkMode, isTrue);
    expect(preview.debugController.beginCount, 0);
    expect(find.text('Monitor · 2×2 Wall'), findsWidgets);
  });

  testWidgets('system brightness while follow-system is off does not animate', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false, initialDark: true, initialFollowSystem: false);
    state.setThemeTransition(shortPrefs(ThemeTransitionEffect.fade));
    await tester.pumpWidget(lifecycleHarness(state));
    await settle(tester);
    final ctrl = controllerOf(tester);
    final start = ctrl.beginCount;
    tester.binding.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(state.darkMode, isTrue);
    expect(ctrl.beginCount, start);
    tester.binding.platformDispatcher.clearPlatformBrightnessTestValue();
  });

  for (final effect in ThemeTransitionEffect.values) {
    testWidgets('effect ${effect.id} Light↔Dark runs at most one begin per request', (tester) async {
      tester.view.physicalSize = const Size(1400, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AppState(startBoot: false, initialDark: true);
      state.setThemeTransition(shortPrefs(effect));
      await tester.pumpWidget(lifecycleHarness(state));
      await settle(tester);

      final ctrl = controllerOf(tester);
      final before = ctrl.beginCount;
      await tester.tap(find.text('Light').first);
      await tester.pump();
      for (var i = 0; i < 24 && ctrl.kind != ThemeTransitionKind.idle; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.darkMode, isFalse, reason: effect.id);
      expect(ctrl.beginCount - before, lessThanOrEqualTo(1), reason: effect.id);
      expect(ctrl.kind, ThemeTransitionKind.idle, reason: effect.id);
      expect(ctrl.busy, isFalse, reason: effect.id);
    });
  }

  for (final spec in kAccentThemes) {
    testWidgets('colour theme ${spec.name} applies once as a preview', (tester) async {
      tester.view.physicalSize = const Size(1400, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = AppState(startBoot: false, initialDark: true, initialThemeId: 0);
      state.setThemeTransition(shortPrefs(ThemeTransitionEffect.none));
      await tester.pumpWidget(lifecycleHarness(state));
      await settle(tester);

      final service = serviceOf(tester);
      final ctrl = controllerOf(tester);
      final before = ctrl.beginCount;
      await service.applySelection(
        dark: true,
        themeId: spec.id,
        persist: false,
        preview: true,
        source: 'test',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.effectiveThemeId, spec.id, reason: spec.name);
      expect(ctrl.beginCount - before, 0, reason: '${spec.name} none effect');
      if (spec.id == 0) {
        expect(state.isThemePreviewing, isFalse);
      } else {
        expect(state.isThemePreviewing, isTrue);
      }
    });
  }

  testWidgets('every theme × transition combination commits once and idles', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false, initialDark: true, initialThemeId: 0);
    await tester.pumpWidget(lifecycleHarness(state));
    await settle(tester);
    final service = serviceOf(tester);
    final ctrl = controllerOf(tester);

    for (final spec in kAccentThemes) {
      for (final effect in ThemeTransitionEffect.values) {
        state.setThemeTransition(shortPrefs(effect));
        final before = ctrl.beginCount;
        final starts = ThemeTransitionTrace.starts;
        final completions = ThemeTransitionTrace.completions;
        final targetDark = !state.darkMode;
        final applied = service.applySelection(
          dark: targetDark,
          themeId: spec.id,
          persist: false,
          preview: true,
          source: 'matrix',
        );
        await tester.pump();
        for (var i = 0; i < 24 && (ctrl.kind != ThemeTransitionKind.idle || ctrl.busy); i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        await applied;
        final tag = '${spec.name} ${effect.id}';
        expect(state.effectiveThemeId, spec.id, reason: tag);
        expect(state.darkMode, targetDark, reason: tag);
        expect(ctrl.beginCount - before, lessThanOrEqualTo(1), reason: tag);
        expect(ThemeTransitionTrace.starts - starts, 1, reason: tag);
        expect(ThemeTransitionTrace.completions - completions, 1, reason: tag);
        expect(ctrl.kind, ThemeTransitionKind.idle, reason: tag);
        expect(ctrl.busy, isFalse, reason: tag);
      }
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('overlapped delay still yields one start and one complete', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false, initialDark: true);
    state.setThemeTransition(const ThemeTransitionPrefs(
      effect: ThemeTransitionEffect.fade,
      delayMs: 80,
      fadeDurationMs: 80,
      inkDurationMs: 80,
      wipeDurationMs: 80,
      circleDurationMs: 80,
      frostDurationMs: 80,
      sweepDurationMs: 80,
      layeredDurationMs: 80,
    ));
    await tester.pumpWidget(lifecycleHarness(state));
    await settle(tester);

    final service = serviceOf(tester);
    final applied = service.applySelection(
      dark: false,
      persist: false,
      preview: true,
      source: 'delay-overlap',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await applied;
    expect(state.darkMode, isFalse);
    expect(ThemeTransitionTrace.starts, 1);
    expect(ThemeTransitionTrace.completions, 1);
  });

  testWidgets('BitVividApp disables implicit Material theme animation', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false);
    state.booting = false;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const BitVividApp(),
      ),
    );
    await tester.pump();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeAnimationDuration, Duration.zero);
  });
}
