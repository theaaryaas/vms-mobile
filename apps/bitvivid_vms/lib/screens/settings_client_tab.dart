import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../playback/playback_logic.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/app_seg_bar.dart';
import 'settings_widgets.dart';

class SettingsClientTab extends StatelessWidget {
  const SettingsClientTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Client tools', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Desktop notifications', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            subtitle: Text(
              'One summary toast for a backlog, then only new alerts (max 3). The Alerts page always lists everything.',
              style: TextStyle(color: Midnight.muted, fontSize: 12),
            ),
            value: s.desktopNotifications,
            onChanged: s.setDesktopNotifications,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Stream debugger', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            subtitle: Text(
              'Shows a debugger icon on live tiles. Logs why a camera reconnects, falls back, or looks stalled — in plain language.',
              style: TextStyle(color: Midnight.muted, fontSize: 12),
            ),
            value: s.streamDebugger,
            onChanged: s.setStreamDebugger,
          ),
          const SizedBox(height: 8),
          Text('Default stream: ${s.streamSourceLabel}', style: const TextStyle(fontSize: 13)),
          Text(
            'Every live tile uses this unless you pin Main or Sub on a camera.',
            style: TextStyle(color: Midnight.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          AppSegBar(
            expanded: false,
            labels: const ['Main', 'Sub'],
            selectedIndex: s.defaultStream == 'sub' ? 1 : 0,
            onSelected: (i) => s.setDefaultStream(i == 1 ? 'sub' : 'main'),
          ),
          const SizedBox(height: 8),
          Text('Instant playback (live tile, client buffer): ${s.instantSeconds}s (max 60)', style: const TextStyle(fontSize: 13)),
          Slider(
            min: 5,
            max: 60,
            divisions: 35,
            value: s.instantSeconds.toDouble(),
            onChanged: (v) => s.setInstantSeconds(v.round()),
          ),
          const SizedBox(height: 8),
          Text(
            'RTSP stream fallback: ${(s.rtspFallbackMs / 1000).toStringAsFixed(1)}s (0.5–15s)',
            style: const TextStyle(fontSize: 13),
          ),
          Slider(
            min: 500,
            max: 15000,
            divisions: 29,
            value: s.rtspFallbackMs.toDouble(),
            onChanged: (v) => s.setRtspFallbackMs(v.round()),
          ),
          const SizedBox(height: 8),
          Text(
            s.playbackProfile == 'auto'
                ? 'Live decode: Auto${s.isPlaybackConstrained ? ' (performance on this PC)' : ' (quality on this PC)'}'
                : 'Live decode: ${s.playbackProfile == 'performance' ? 'Performance' : 'Quality'}',
            style: const TextStyle(fontSize: 13),
          ),
          Text(
            'Performance uses software decode and a tiny RTSP buffer on weak or remote PCs. Quality keeps GPU decode. HTTP fallback and recordings always keep a buffer.',
            style: TextStyle(color: Midnight.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          AppSegBar(
            expanded: false,
            labels: const ['Auto', 'Performance', 'Quality'],
            selectedIndex: playbackProfiles.indexOf(s.playbackProfile).clamp(0, 2),
            onSelected: (i) => s.setPlaybackProfile(playbackProfiles[i]),
          ),
          const SizedBox(height: 8),
          Text('Notification sound: ${s.notifySound}', style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            AppSegBar(
              expanded: false,
              labels: const ['bell', 'chime', 'beep'],
              selectedIndex: const ['bell', 'chime', 'beep'].indexOf(s.notifySound),
              onSelected: (i) {
                s.notifySound = const ['bell', 'chime', 'beep'][i];
                s.saveClientPrefs();
                s.bump();
              },
            ),
            OutlinedButton(
              onPressed: () {
                s.notifySound = 'custom';
                s.saveClientPrefs();
                s.bump();
              },
              child: const Text('Pick file…'),
            ),
          ]),
        ],
      ),
    );
  }
}
