import 'package:bitvivid_vms/screens/settings_page.dart';
import 'package:bitvivid_vms/screens/settings_widgets.dart';
import 'package:bitvivid_vms/state/app_state.dart';
import 'package:bitvivid_vms/theme.dart';
import 'package:bitvivid_vms/theme_transition/theme_transition.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget harness(AppState state, {bool reduceMotion = false, bool highContrast = false}) {
  return ChangeNotifierProvider.value(
    value: state,
    child: MaterialApp(
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            disableAnimations: reduceMotion,
            highContrast: highContrast,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: ThemeTransitionHost(
        child: const Scaffold(body: SettingsPage()),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WindowsThemeBridge.nativeHooks = false;
  });

  tearDown(() {
    WindowsThemeBridge.nativeHooks = true;
  });

  Future<void> pumpSettled(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('Appearance keeps Light, Dark, System and Theme Transition controls', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false);
    await tester.pumpWidget(harness(state));
    await pumpSettled(tester);

    expect(find.text('Light'), findsWidgets);
    expect(find.text('Dark'), findsWidgets);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('Theme Transition'), findsOneWidget);
    expect(find.text('Enable Theme Animation'), findsNothing);
    expect(find.text('Preview Transition'), findsOneWidget);
    expect(find.textContaining('Animation Duration'), findsOneWidget);
    expect(find.textContaining('Start Delay'), findsOneWidget);
    expect(find.text('Workspace Theme'), findsOneWidget);
    expect(find.text('Reset to defaults'), findsOneWidget);
    expect(find.text('Live Preview'), findsOneWidget);
    expect(find.text('Monitor · 2×2 Wall'), findsWidgets);
  });

  testWidgets('None switches instantly and persists the theme', (tester) async {
    final state = AppState(startBoot: false);
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    state.setThemeTransition(const ThemeTransitionPrefs(effect: ThemeTransitionEffect.none));
    await tester.pumpWidget(harness(state));
    await pumpSettled(tester);

    await tester.tap(find.text('Light').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(state.darkMode, isFalse);
    expect(state.themeFollowSystem, isFalse);

    await tester.tap(find.text('Dark').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(state.darkMode, isTrue);
  });

  testWidgets('Transition None applies the theme immediately', (tester) async {
    final state = AppState(startBoot: false);
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    state.setThemeTransition(const ThemeTransitionPrefs(effect: ThemeTransitionEffect.none));
    await tester.pumpWidget(harness(state));
    await pumpSettled(tester);

    await tester.tap(find.text('Light').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(state.darkMode, isFalse);
  });

  test('reduced motion, high contrast and window flags skip liquid ink', () {
    const prefs = ThemeTransitionPrefs();
    expect(
      shouldSkipThemeAnimation(
        prefs: prefs,
        disableAnimations: true,
        highContrast: false,
        osAnimationsEnabled: true,
        osHighContrast: false,
        remoteSession: false,
        minimized: false,
        visible: true,
      ),
      isTrue,
    );
    expect(
      shouldSkipThemeAnimation(
        prefs: prefs,
        disableAnimations: false,
        highContrast: true,
        osAnimationsEnabled: true,
        osHighContrast: false,
        remoteSession: false,
        minimized: false,
        visible: true,
      ),
      isTrue,
    );
    expect(
      shouldSkipThemeAnimation(
        prefs: prefs,
        disableAnimations: false,
        highContrast: false,
        osAnimationsEnabled: true,
        osHighContrast: false,
        remoteSession: false,
        minimized: false,
        visible: true,
      ),
      isFalse,
    );
  });

  testWidgets('reduced motion applies the theme without waiting on ink', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final reduced = AppState(startBoot: false);
    await tester.pumpWidget(harness(reduced, reduceMotion: true));
    await pumpSettled(tester);
    await tester.tap(find.text('Light').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(reduced.darkMode, isFalse);
  });

  testWidgets('Preview Transition does not permanently change the saved theme', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'darkMode': true});
    final state = AppState(startBoot: false, initialDark: true);
    state.setThemeTransition(const ThemeTransitionPrefs(effect: ThemeTransitionEffect.none));
    await tester.pumpWidget(harness(state));
    await pumpSettled(tester);

    expect(state.darkMode, isTrue);
    expect(find.text('Preview Transition'), findsOneWidget);
    await tester.tap(find.text('Preview Transition'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(state.darkMode, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('darkMode') ?? true, isTrue);
  });

  testWidgets('selected theme chip uses that theme accent, not a generic teal', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false);
    state.themeId = 0;
    Midnight.apply(darkMode: true, themeId: 0);
    await tester.pumpWidget(harness(state));
    await pumpSettled(tester);

    final royal = ThemeTokens.resolve(dark: true, themeId: 0);
    final chip = tester.widget<AnimatedContainer>(
      find.ancestor(of: find.text('Royal'), matching: find.byType(AnimatedContainer)).first,
    );
    final box = chip.decoration as BoxDecoration;
    expect(box.color, royal.selectedFill);
    expect((box.border as Border).top.color, royal.accent);
  });

  testWidgets('Apply Theme saves a previewed colour theme', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false);
    state.setThemeTransition(const ThemeTransitionPrefs(effect: ThemeTransitionEffect.none));
    await tester.pumpWidget(harness(state));
    await pumpSettled(tester);

    await tester.tap(find.text('Ocean'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(state.isThemePreviewing, isTrue);
    expect(state.effectiveThemeId, 1);

    await tester.tap(find.text('Apply Theme'));
    await tester.pump();
    expect(state.isThemePreviewing, isFalse);
    expect(state.themeId, 1);
  });

  test('duration and delay persist across reload', () async {
    final state = AppState(startBoot: false);
    state.setThemeTransition(const ThemeTransitionPrefs(
      effect: ThemeTransitionEffect.fade,
      fadeDurationMs: 480,
      inkDurationMs: 2300,
      delayMs: 250,
    ));
    await state.saveClientPrefs();

    final loaded = AppState(startBoot: false);
    await loaded.loadClientPrefs();
    expect(loaded.themeTransition.effect, ThemeTransitionEffect.fade);
    expect(loaded.themeTransition.animationEnabled, isTrue);
    expect(loaded.themeTransition.fadeDurationMs, 480);
    expect(loaded.themeTransition.inkDurationMs, 2300);
    expect(loaded.themeTransition.durationMs, 480);
    expect(loaded.themeTransition.delayMs, 250);
  });

  test('invalid stored durations clamp to the allowed range', () async {
    SharedPreferences.setMockInitialValues({
      'themeInkDurationMs': 50,
      'themeFadeDurationMs': 9000,
      'themeAnimationDelayMs': 5000,
      'themeId': 99,
    });
    final loaded = AppState(startBoot: false);
    await loaded.loadClientPrefs();
    expect(loaded.themeTransition.inkDurationMs, kInkMinDurationMs);
    expect(loaded.themeTransition.fadeDurationMs, kFadeMaxDurationMs);
    expect(loaded.themeTransition.delayMs, kInkMaxDelayMs);
    expect(loaded.themeId, kAccentThemes.length - 1);
  });

  test('wipe options persist across reload', () async {
    final state = AppState(startBoot: false);
    state.setThemeTransition(const ThemeTransitionPrefs(
      effect: ThemeTransitionEffect.directionalWipe,
      wipeDurationMs: 900,
      wipeEasing: ThemeEasing.easeOut,
      direction: ThemeWipeDirection.diagonalDown,
      wipeSoftnessPct: 40,
    ));
    await state.saveClientPrefs();
    final loaded = AppState(startBoot: false);
    await loaded.loadClientPrefs();
    expect(loaded.themeTransition.effect, ThemeTransitionEffect.directionalWipe);
    expect(loaded.themeTransition.wipeDurationMs, 900);
    expect(loaded.themeTransition.wipeEasing, ThemeEasing.easeOut);
    expect(loaded.themeTransition.direction, ThemeWipeDirection.diagonalDown);
    expect(loaded.themeTransition.wipeSoftnessPct, 40);
  });

  testWidgets('slider drag does not persist until pointer up', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false);
    state.setThemeTransition(const ThemeTransitionPrefs(
      effect: ThemeTransitionEffect.fade,
      fadeDurationMs: 320,
      delayMs: 80,
    ));
    await tester.pumpWidget(harness(state));
    await pumpSettled(tester);

    await tester.ensureVisible(find.byType(Slider).first);
    await tester.pump();
    final beforeDuration = state.themeTransition.durationMs;
    final prefs = await SharedPreferences.getInstance();
    final storedBefore = prefs.getInt('themeAnimationDurationMs');

    final gesture = await tester.startGesture(tester.getCenter(find.byType(Slider).first));
    await gesture.moveBy(const Offset(140, 0));
    await tester.pump();
    expect(state.themeTransition.durationMs, beforeDuration);
    expect((await SharedPreferences.getInstance()).getInt('themeAnimationDurationMs'), storedBefore);

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(state.themeTransition.durationMs, isNot(beforeDuration));
    expect((await SharedPreferences.getInstance()).getInt('themeAnimationDurationMs'), state.themeTransition.durationMs);
  });

  testWidgets('Light to Dark updates Settings page and cards together', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(startBoot: false, initialDark: false);
    state.setThemeTransition(const ThemeTransitionPrefs(effect: ThemeTransitionEffect.none));
    await tester.pumpWidget(harness(state));
    await pumpSettled(tester);

    await tester.tap(find.text('Dark').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(state.darkMode, isTrue);

    final tokens = ThemeTokens.resolve(dark: true, themeId: state.effectiveThemeId);
    final pageBox = tester.widget<ColoredBox>(
      find.descendant(of: find.byType(SettingsPage), matching: find.byType(ColoredBox)).first,
    );
    expect(pageBox.color, tokens.background);

    final card = tester.widget<Material>(
      find.descendant(of: find.byType(SettingsCard).first, matching: find.byType(Material)).first,
    );
    expect(card.color, tokens.surface);

    final forestChip = tester.widget<AnimatedContainer>(
      find.ancestor(of: find.text('Forest'), matching: find.byType(AnimatedContainer)),
    );
    final forestTokens = ThemeTokens.resolve(dark: true, themeId: 2);
    expect((forestChip.decoration as BoxDecoration?)?.color, isNot(tokens.surface));
    expect((forestChip.decoration as BoxDecoration?)?.color, forestTokens.accentSubtle);

    await tester.ensureVisible(find.text('Per-View Overrides'));
    await tester.pump();
    final overridesCard = tester.widget<Material>(
      find
          .descendant(
            of: find.ancestor(of: find.text('Per-View Overrides'), matching: find.byType(SettingsCard)),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(overridesCard.color, tokens.surface);

    await tester.tap(find.text('Light').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(state.darkMode, isFalse);
    final lightTokens = ThemeTokens.resolve(dark: false, themeId: state.effectiveThemeId);
    await tester.ensureVisible(find.text('Per-View Overrides'));
    await tester.pump();
    final lightOverrides = tester.widget<Material>(
      find
          .descendant(
            of: find.ancestor(of: find.text('Per-View Overrides'), matching: find.byType(SettingsCard)),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(lightOverrides.color, lightTokens.surface);
  });
}
