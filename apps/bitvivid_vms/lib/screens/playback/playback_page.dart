import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/hover_tip.dart';
import '../../widgets/live_player.dart';
import '../../widgets/video_transport_bar.dart';
import 'playback_explorer.dart';
import 'playback_stage.dart';

class PlaybackPage extends StatelessWidget {
  const PlaybackPage({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final medium = box.maxWidth >= 900;
        final focused = context.watch<AppState>().focusedPlayback;
        return ColoredBox(
          color: Midnight.bg,
          child: focused
              ? const _PlaybackFullscreen()
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (medium) const SizedBox(width: 248, child: PlaybackExplorer()),
                    if (medium) VerticalDivider(width: 1, thickness: 1, color: Midnight.line),
                    const Expanded(child: PlaybackStage()),
                  ],
                ),
        );
      },
    );
  }
}

class _PlaybackFullscreen extends StatelessWidget {
  const _PlaybackFullscreen();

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
          s.focusedPlayback = false;
          s.bump();
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          s.focusedPlayback = false;
          s.bump();
        },
      },
      child: Focus(
        autofocus: true,
        child: ColoredBox(
          color: Midnight.bg,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cam != null && s.clientFor(cam) != null)
                LivePlayer(
                  key: ValueKey('pb-fs-${cam.playerKey}-${range.$1}-${range.$2}'),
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
                )
              else
                const Center(child: Text('No recording')),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 96,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Midnight.lowest.withValues(alpha: 0.78)],
                      ),
                    ),
                  ),
                ),
              ),
              if (cam != null)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 20,
                  child: Center(
                    child: VideoTransportBar(
                      playerKey: cam.playerKey,
                      playing: s.timelinePlaying,
                      onPlayPause: s.togglePlaybackPlaying,
                      onSkip: s.skipPlayback,
                      rate: s.playbackRate,
                      onRate: s.setPlaybackRate,
                      onSnapshot: s.snapshotPlayback,
                      onFill: s.togglePlaybackFill,
                      onFullscreen: () {
                        s.focusedPlayback = false;
                        s.bump();
                      },
                      playhead: s.playheadTick,
                      clockDay: clockDay,
                      filled: s.playbackAspect == 'fill',
                      fullscreen: true,
                    ),
                  ),
                ),
              Positioned(
                top: 12,
                right: 12,
                child: HoverTip(
                  message: 'Exit full screen',
                  child: IconButton(
                    onPressed: () {
                      s.focusedPlayback = false;
                      s.bump();
                    },
                    icon: const Icon(Icons.close_fullscreen),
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
