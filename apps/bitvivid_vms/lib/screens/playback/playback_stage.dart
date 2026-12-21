import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../playback/playback_logic.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/app_seg_bar.dart';
import '../../widgets/hover_tip.dart';
import '../../widgets/live_player.dart';
import '../../widgets/video_transport_bar.dart';
import 'export_dialog.dart';
import 'playback_explorer.dart';
import 'playback_timeline.dart';
import 'recording_day_picker.dart';

class PlaybackStage extends StatefulWidget {
  const PlaybackStage({super.key});

  @override
  State<PlaybackStage> createState() => _PlaybackStageState();
}

class _PlaybackStageState extends State<PlaybackStage> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final s = context.read<AppState>();
      final cam = s.playbackCam;
      if (cam == null || s.page != AppState.pagePlayback) return;
      s.syncPlaybackPlayhead(LiveFrames.positionOf(cam.playerKey));
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cam = s.playbackCam;
    final range = s.playbackHlsRange;
    final clockDay = s.playbackDay;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          s.togglePlaybackPlaying();
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          s.skipPlayback(-10);
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          s.skipPlayback(10);
        },
        const SingleActivator(LogicalKeyboardKey.keyF): () {
          s.focusedPlayback = true;
          s.bump();
        },
      },
      child: Focus(
        autofocus: true,
        child: ColoredBox(
          color: Midnight.bg,
          child: Column(
            children: [
              const _Header(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Column(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: ColoredBox(
                            color: Midnight.tile,
                            child: cam == null || s.clientFor(cam) == null
                                ? Center(
                                    child: Text(
                                      'Search any camera, including offline, and play its server recording',
                                      style: TextStyle(color: Midnight.muted),
                                      textAlign: TextAlign.center,
                                    ),
                                  )
                                : Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      LivePlayer(
                                        key: ValueKey('pb-${cam.playerKey}-${s.playbackTab}-${range.$1}-${range.$2}'),
                                        camera: cam,
                                        stream: 'sub',
                                        client: s.clientFor(cam)!,
                                        vod: true,
                                        vodStart: range.$1,
                                        vodEnd: range.$2,
                                        aspect: s.playbackAspect,
                                        showMetaBadges: false,
                                        rate: s.playbackRate,
                                        constrained: s.isPlaybackConstrained,
                                        onStreamMeta: s.setPlaybackMeta,
                                      ),
                                      Positioned(
                                        left: 10,
                                        right: 10,
                                        top: 10,
                                        child: _VideoOverlay(day: clockDay, playhead: s.playheadTick),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                      if (cam != null) ...[
                        const SizedBox(height: 8),
                        VideoTransportBar(
                          playerKey: cam.playerKey,
                          playing: s.timelinePlaying,
                          onPlayPause: s.togglePlaybackPlaying,
                          onSkip: s.skipPlayback,
                          rate: s.playbackRate,
                          onRate: s.setPlaybackRate,
                          onSnapshot: s.snapshotPlayback,
                          onFill: s.togglePlaybackFill,
                          onFullscreen: () {
                            s.focusedPlayback = true;
                            s.bump();
                          },
                          playhead: s.playheadTick,
                          clockDay: clockDay,
                          filled: s.playbackAspect == 'fill',
                          docked: true,
                        ),
                      ],
                      const SizedBox(height: 8),
                      const PlaybackTimeline(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cam = s.playbackCam;
    final narrow = MediaQuery.sizeOf(context).width < 900;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          if (narrow)
            HoverTip(
              message: 'Cameras',
              child: IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: Midnight.side,
                  builder: (_) => const SizedBox(height: 420, child: PlaybackExplorer()),
                ),
                icon: const Icon(Icons.videocam_outlined, size: 18),
              ),
            ),
          const Text('Playback', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(width: 10),
          if (cam != null)
            FeedPill(
              label: '${cam.id}  ·  ${cam.name}',
              background: Midnight.cardHigh,
              foreground: Midnight.text,
            ),
          const SizedBox(width: 10),
          AppSegBar(
            expanded: false,
            labels: const ['Server recording', 'Bookmarks ±5s'],
            selectedIndex: s.playbackTab == 'bookmark' ? 1 : 0,
            onSelected: (i) => s.setPlaybackTab(i == 1 ? 'bookmark' : 'recording'),
          ),
          const Spacer(),
          RecordingDayField(
            day: s.playbackDay,
            recordedDays: s.recordingDays,
            enabled: cam != null,
            onPicked: (d) {
              if (cam == null) return;
              s.loadRecordingTimeline(cam, d);
            },
          ),
          const SizedBox(width: 6),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: cam == null ? null : () => showExportDialog(context),
            icon: const Icon(Icons.file_download_outlined, size: 16),
            label: const Text('Export clip'),
          ),
        ],
      ),
    );
  }
}

class _VideoOverlay extends StatelessWidget {
  const _VideoOverlay({required this.day, required this.playhead});
  final DateTime day;
  final ValueListenable<double> playhead;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final right = [
      if (s.playbackRes.isNotEmpty) s.playbackRes,
      if (s.playbackProto.isNotEmpty) s.playbackProto else 'recording',
      if (s.playbackSiteLabel.isNotEmpty) s.playbackSiteLabel,
    ].join('  ·  ');
    return Row(
      children: [
        _glass(
          child: ValueListenableBuilder<double>(
            valueListenable: playhead,
            builder: (_, t, __) => Text(
              'RECORDED  ·  ${formatDayClock(day, t)}',
              style: mono(size: 11, color: Midnight.text, weight: FontWeight.w700),
            ),
          ),
        ),
        const Spacer(),
        if (s.timelinePlaying) ...[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: Midnight.error, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
        ],
        if (right.isNotEmpty)
          _glass(
            child: Text(right, style: mono(size: 11, color: Midnight.text, weight: FontWeight.w600)),
          ),
      ],
    );
  }

  Widget _glass({required Widget child, Color? color}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? Midnight.lowest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: child),
    );
  }
}


