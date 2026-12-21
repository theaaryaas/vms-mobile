import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../playback/playback_logic.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/app_seg_bar.dart';

class PlaybackExplorer extends StatefulWidget {
  const PlaybackExplorer({super.key});

  @override
  State<PlaybackExplorer> createState() => _PlaybackExplorerState();
}

class _PlaybackExplorerState extends State<PlaybackExplorer> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cams = s.playbackCameras;
    return ColoredBox(
      color: Midnight.side,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: TextField(
              onChanged: s.setPlaybackSearch,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search name or IP...',
                prefixIcon: Icon(Icons.search, size: 18, color: Midnight.muted),
                prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 32),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: AppSegBar(
              labels: const ['All', 'Recorded', 'Offline'],
              selectedIndex: s.playbackFilter.index,
              onSelected: (i) => s.setPlaybackFilter(PlaybackFilter.values[i]),
            ),
          ),
          Expanded(
            child: cams.isEmpty
                ? Center(child: Text('No cameras match', style: TextStyle(color: Midnight.muted, fontSize: 12)))
                : Scrollbar(
                    controller: _scroll,
                    thumbVisibility: true,
                    child: ListView.builder(
                    controller: _scroll,
                    primary: false,
                    padding: const EdgeInsets.only(right: 10, bottom: 8),
                    itemCount: cams.length,
                    itemBuilder: (context, i) => _CamRow(camera: cams[i]),
                  ),
                  ),
          ),
          Divider(height: 1, color: Midnight.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Text(
              [
                '${s.allUnique.length} cams',
                if (s.playbackSiteLabel.isNotEmpty) s.playbackSiteLabel,
                if (s.sessions.isNotEmpty) 'Archive ready',
              ].join('  ·  '),
              style: mono(size: 10),
            ),
          ),
        ],
      ),
    );
  }
}

class _CamRow extends StatelessWidget {
  const _CamRow({required this.camera});
  final Camera camera;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final selected = s.playbackCam?.playerKey == camera.playerKey;
    final count = s.playbackSegmentCounts[camera.playerKey];
    final status = camera.isOff ? 'Offline' : 'Live';
    final segs = count == null
        ? (camera.groupId != null ? 'recordings' : null)
        : '$count segments';
    return Material(
      color: selected ? Midnight.primaryContainer : Midnight.side,
      child: InkWell(
        onTap: () => s.selectPlaybackCamera(camera),
        hoverColor: Midnight.hoverFill,
        splashColor: Midnight.primary.withValues(alpha: 0.18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: camera.isOff ? Midnight.error.withValues(alpha: 0.7) : Midnight.green,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${camera.id}  ·  ${camera.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: selected ? Midnight.onPrimaryContainer : Midnight.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        status,
                        if (cameraDisplayIp(camera).isNotEmpty) cameraDisplayIp(camera),
                        if (segs != null) segs,
                      ].join('  ·  '),
                      style: mono(
                        size: 10,
                        color: camera.isOff
                            ? Midnight.error.withValues(alpha: 0.8)
                            : (selected ? Midnight.onPrimaryContainer.withValues(alpha: 0.78) : Midnight.muted),
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) Icon(Icons.circle, size: 8, color: Midnight.onPrimaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}
