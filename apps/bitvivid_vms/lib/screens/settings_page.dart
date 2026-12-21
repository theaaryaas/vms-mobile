import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../theme_transition/theme_transition.dart';
import '../update/update_models.dart';
import 'settings_appearance_tab.dart';
import 'settings_client_tab.dart';
import 'settings_exports_tab.dart';
import 'settings_updates_tab.dart';
import 'settings_widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final snap = context.select<AppState, (int, UpdateChannel, bool, int)>((st) => (
          st.settingsTab.clamp(0, 3),
          st.updateChannel,
          st.darkMode,
          st.effectiveThemeId,
        ));
    final tab = snap.$1;
    final channel = snap.$2;
    final title = switch (tab) {
      1 => 'Client tools',
      2 => 'Updates & Releases',
      3 => 'Playback & exports',
      _ => 'Appearance & Themes',
    };
    final subtitle = switch (tab) {
      1 => 'Desktop notifications, live playback buffer, and RTSP fallback.',
      2 => 'Track GitHub Releases, pick Stable or Beta, and roll back for 15 days after an update.',
      3 => 'Download folder, simultaneous exports, and parallel recording segment fetches.',
      _ => 'Switch Light, Dark or Follow System, configure the theme transition, and preview color themes.',
    };
    return ColoredBox(
      color: Midnight.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Midnight.text)),
                          const SizedBox(height: 4),
                          Text(subtitle, style: TextStyle(color: Midnight.muted, fontSize: 13)),
                        ],
                      ),
                    ),
                    if (tab == 0)
                      _AppearanceModeChips(state: s)
                    else if (tab == 2)
                      SettingsChipGroup(
                        boxed: true,
                        children: [
                          SettingsModeChip(
                            label: 'Stable',
                            on: channel == UpdateChannel.stable,
                            onTap: () => s.setUpdateChannel(UpdateChannel.stable),
                          ),
                          SettingsModeChip(
                            label: 'Beta',
                            on: channel == UpdateChannel.beta,
                            onTap: () => s.setUpdateChannel(UpdateChannel.beta),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SettingsChipGroup(
                    boxed: true,
                    children: [
                      SettingsModeChip(label: 'Appearance', on: tab == 0, onTap: () => s.setSettingsTab(0)),
                      SettingsModeChip(label: 'Client', on: tab == 1, onTap: () => s.setSettingsTab(1)),
                      SettingsModeChip(label: 'Playback', on: tab == 3, onTap: () => s.setSettingsTab(3)),
                      SettingsModeChip(label: 'Updates', on: tab == 2, onTap: () => s.setSettingsTab(2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [
                  for (final c in previous) Positioned.fill(child: c),
                  if (current != null) Positioned.fill(child: current),
                ],
              ),
              transitionBuilder: (child, anim) {
                final offset = Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero).animate(anim);
                return FadeTransition(opacity: anim, child: SlideTransition(position: offset, child: child));
              },
              child: KeyedSubtree(
                key: ValueKey(tab),
                child: _SettingsScroll(
                  child: switch (tab) {
                    1 => const SettingsClientTab(),
                    2 => const SettingsUpdatesTab(),
                    3 => const SettingsExportsTab(),
                    _ => const SettingsAppearanceTab(),
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppearanceModeChips extends StatelessWidget {
  const _AppearanceModeChips({this.state});
  final AppState? state;

  Offset? _origin(BuildContext context) {
    final scope = ThemeTransitionScope.maybeOf(context);
    return renderBoxCenter(
      context,
      ancestor: scope?.captureKey.currentContext?.findRenderObject(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = state ?? context.read<AppState>();
    final dark = context.select<AppState, bool>((s) => s.darkMode);
    final follow = context.select<AppState, bool>((s) => s.themeFollowSystem);
    final ctrl = ThemeTransitionControllerScope.maybeOf(context);
    final service = ThemeTransitionScope.maybeOf(context)?.service;
    Widget chips({required bool busy}) {
      return SettingsChipGroup(
        children: [
          SettingsModeChip(
            label: 'Light',
            icon: Icons.light_mode,
            on: !follow && !dark,
            enabled: !busy,
            onTap: () {
              if (service != null) {
                service.requestDarkMode(false, origin: _origin(context), followSystem: false);
              } else {
                app.themeFollowSystem = false;
                app.setDarkMode(false);
              }
            },
          ),
          SettingsModeChip(
            label: 'Dark',
            icon: Icons.dark_mode,
            on: !follow && dark,
            enabled: !busy,
            onTap: () {
              if (service != null) {
                service.requestDarkMode(true, origin: _origin(context), followSystem: false);
              } else {
                app.themeFollowSystem = false;
                app.setDarkMode(true);
              }
            },
          ),
          SettingsModeChip(
            label: 'System',
            icon: Icons.contrast,
            on: follow,
            enabled: !busy,
            onTap: () {
              if (service != null) {
                service.requestFollowSystem(origin: _origin(context));
              } else {
                app.themeFollowSystem = true;
                final sysDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
                app.setDarkMode(sysDark);
              }
            },
          ),
        ],
      );
    }

    if (ctrl == null) return chips(busy: false);
    return ListenableBuilder(
      listenable: ctrl,
      builder: (_, __) => chips(busy: ctrl.busy || ctrl.previewing),
    );
  }
}

class _SettingsScroll extends StatelessWidget {
  const _SettingsScroll({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 20, 28, 24),
      child: child,
    );
  }
}
