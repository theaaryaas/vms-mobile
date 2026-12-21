import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../playback/playback_logic.dart';
import '../theme.dart';
import 'hover_tip.dart';
import 'live_player.dart';
import 'playback_speed_menu.dart';

class VideoTransportBar extends StatefulWidget {
  const VideoTransportBar({
    super.key,
    required this.playerKey,
    required this.playing,
    required this.onPlayPause,
    required this.onSkip,
    required this.rate,
    required this.onRate,
    required this.onSnapshot,
    required this.onFill,
    required this.onFullscreen,
    this.clock,
    this.playhead,
    this.clockDay,
    this.filled = false,
    this.compact = false,
    this.docked = false,
    this.fullscreen = false,
  });

  final String playerKey;
  final bool playing;
  final VoidCallback onPlayPause;
  final ValueChanged<int> onSkip;
  final double rate;
  final ValueChanged<double> onRate;
  final VoidCallback onSnapshot;
  final VoidCallback onFill;
  final VoidCallback onFullscreen;
  final String? clock;
  final ValueListenable<double>? playhead;
  final DateTime? clockDay;
  final bool filled;
  final bool compact;
  final bool docked;
  final bool fullscreen;

  @override
  State<VideoTransportBar> createState() => _VideoTransportBarState();
}

class _VideoTransportBarState extends State<VideoTransportBar> {
  double get _hit => widget.compact ? 36 : widget.docked ? 40 : 48;

  double get _icon => widget.compact ? 18 : 22;

  @override
  Widget build(BuildContext context) {
    final muted = LiveFrames.isMuted(widget.playerKey);
    final transport = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _iconBtn(widget.playing ? Icons.pause : Icons.play_arrow, widget.playing ? 'Pause' : 'Play', widget.onPlayPause),
        _iconBtn(Icons.replay_10, 'Back 10 seconds', () => widget.onSkip(-10)),
        _iconBtn(Icons.forward_10, 'Forward 10 seconds', () => widget.onSkip(10)),
        PlaybackSpeedMenu(rate: widget.rate, onSelected: widget.onRate, compact: widget.compact),
      ],
    );
    final views = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _iconBtn(Icons.photo_camera_outlined, 'Snapshot', widget.onSnapshot),
        _iconBtn(Icons.zoom_in, 'Zoom in', () => LiveFrames.zoomBy(widget.playerKey, 1.25)),
        _iconBtn(Icons.zoom_out, 'Zoom out', () => LiveFrames.zoomBy(widget.playerKey, 0.8)),
        _iconBtn(muted ? Icons.volume_off : Icons.volume_up, muted ? 'Unmute' : 'Mute', () async {
          await LiveFrames.setMuted(widget.playerKey, !muted);
          if (mounted) setState(() {});
        }),
        _iconBtn(
          widget.filled ? Icons.crop_free : Icons.fit_screen,
          widget.filled ? 'Fit 16:9' : 'Fill frame',
          widget.onFill,
        ),
        _iconBtn(
          widget.fullscreen ? Icons.close_fullscreen : Icons.open_in_full,
          widget.fullscreen ? 'Exit full screen' : 'Full screen',
          widget.onFullscreen,
        ),
      ],
    );
    final clock = _clockLabel();

    final row = widget.docked
        ? Row(children: [transport, const Spacer(), if (clock != null) clock, const Spacer(), views])
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              transport,
              if (clock != null) ...[const SizedBox(width: 10), clock, const SizedBox(width: 10)] else const SizedBox(width: 8),
              views,
            ],
          );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: widget.docked ? Midnight.cardHigh : Midnight.lowest.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(widget.docked ? 10 : 12),
        border: widget.docked ? Border.all(color: Midnight.line) : null,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: widget.compact ? 6 : 10, vertical: widget.compact ? 2 : 4),
        child: row,
      ),
    );
  }

  Widget? _clockLabel() {
    final style = mono(size: widget.compact ? 11 : 13, color: Midnight.text, weight: FontWeight.w700);
    if (widget.playhead != null && widget.clockDay != null) {
      final day = widget.clockDay!;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: ValueListenableBuilder<double>(
          valueListenable: widget.playhead!,
          builder: (_, t, __) => Text(formatDayClock(day, t), style: style),
        ),
      );
    }
    if (widget.clock == null) return null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(widget.clock!, style: style),
    );
  }

  Widget _iconBtn(IconData icon, String tip, VoidCallback onTap) {
    return HoverTip(
      message: tip,
      child: IconButton(
        visualDensity: VisualDensity.compact,
        style: ButtonStyle(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          minimumSize: WidgetStatePropertyAll(Size(_hit, _hit)),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: _icon),
      ),
    );
  }
}
