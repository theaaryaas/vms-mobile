import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'screens/lite_window.dart';
import 'screens/local_account_screen.dart';
import 'screens/login_screen.dart';
import 'screens/monitor_shell.dart';
import 'screens/splash_screen.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'theme_transition/theme_transition.dart';
import 'widgets/app_chrome.dart';
import 'widgets/site_toast.dart';

void _ignoreWindowsAltKeyAssert(FlutterErrorDetails details) {
  final text = details.exceptionAsString();
  if (text.contains('keysPressed') && text.contains('RawKeyDownEvent')) {
    return;
  }
  FlutterError.presentError(details);
}

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = _ignoreWindowsAltKeyAssert;
  MediaKit.ensureInitialized();

  var litePayload = <String, dynamic>{};
  final liteFlag = args.indexOf('--lite');
  final isLite = liteFlag >= 0 && liteFlag + 1 < args.length;
  if (isLite) {
    try {
      final decoded = jsonDecode(File(args[liteFlag + 1]).readAsStringSync());
      if (decoded is Map) litePayload = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (isDesktopWindow) {
      await windowManager.ensureInitialized();
      final liteDark = litePayload['dark'] != false;
      Midnight.apply(darkMode: liteDark, themeId: 0);
      final liteBg = Midnight.bg;
      final options = WindowOptions(
        size: const Size(900, 540),
        minimumSize: const Size(480, 320),
        center: true,
        backgroundColor: liteBg,
        skipTaskbar: false,
        title: 'BitVivid Lite',
        titleBarStyle: TitleBarStyle.hidden,
        windowButtonVisibility: false,
      );
      await windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.setTitleBarStyle(TitleBarStyle.hidden, windowButtonVisibility: false);
        await windowManager.setBackgroundColor(liteBg);
        await WindowsThemeBridge.setImmersiveDarkMode(liteDark);
        await windowManager.setPreventClose(false);
        await windowManager.setResizable(true);
        await windowManager.show();
        await windowManager.focus();
      });
    }
    runApp(LiteLiveApp(payload: litePayload));
    return;
  }

  if (isDesktopWindow) {
    await windowManager.ensureInitialized();
  }

  final bootstrap = await ThemeBootstrap.load();

  if (isDesktopWindow) {
    final options = WindowOptions(
      size: const Size(1440, 900),
      minimumSize: const Size(1100, 700),
      center: true,
      backgroundColor: bootstrap.windowBackground,
      skipTaskbar: false,
      title: 'BitVivid VMS',
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.setTitleBarStyle(
        TitleBarStyle.hidden,
        windowButtonVisibility: false,
      );
      await windowManager.setBackgroundColor(bootstrap.windowBackground);
      await WindowsThemeBridge.setImmersiveDarkMode(bootstrap.dark);
      await windowManager.show();
      await windowManager.focus();
    });
  }
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState(
        initialDark: bootstrap.dark,
        initialThemeId: bootstrap.themeId,
        initialFollowSystem: bootstrap.followSystem,
        initialTransition: bootstrap.transition,
      ),
      child: const BitVividApp(),
    ),
  );
}

class BitVividApp extends StatelessWidget {
  const BitVividApp({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.select<AppState, bool>((s) => s.darkMode);
    final themeId = context.select<AppState, int>((s) => s.effectiveThemeId);
    return MaterialApp(
      title: 'BitVivid VMS',
      debugShowCheckedModeBanner: false,
      themeAnimationDuration: Duration.zero,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      theme: midnightTheme(dark: false, themeId: themeId),
      darkTheme: midnightTheme(dark: true, themeId: themeId),
      home: const ThemeTransitionHost(child: _SessionHost()),
    );
  }
}

class _SessionHost extends StatelessWidget {
  const _SessionHost();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    Widget page;
    if (s.booting) {
      page = SplashScreen(message: s.bootMessage);
    } else if (!s.localUnlocked) {
      page = const LocalAccountScreen();
    } else if (s.connecting && !s.signedIn) {
      page = SplashScreen(message: s.status);
    } else if (s.signedIn) {
      page = const MonitorShell();
    } else {
      page = const LoginScreen();
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ThemeCaptureLayer(
          child: AppChrome(
            titleContent: s.localUnlocked && s.signedIn ? const MonitorToolbar() : null,
            child: page,
          ),
        ),
        const ThemeTransitionOverlay(),
        const SiteToastOverlay(),
      ],
    );
  }
}
