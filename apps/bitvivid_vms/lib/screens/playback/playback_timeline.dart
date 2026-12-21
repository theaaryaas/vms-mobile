import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../playback/playback_logic.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/seek_hover.dart';

class PlaybackTimeline extends StatelessWidget {
  const PlaybackTimeline({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cam = s.playbackCam;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              [
                if (s.playbackSiteLabel.isNotEmpty) s.playbackSiteLabel,
                '${s.playbackBlocks.length} hours',
                if (cam != null) cam.name,
              ].join('  ·  '),
              style: mono(size: 11),
            ),
            const Spacer(),
            _legend(Midnight.infoContainer, 'Continuous'),
            const SizedBox(width: 10),
            _legend(Midnight.warning, 'Motion'),
            const SizedBox(width: 10),
            _legend(Midnight.primary, 'Bookmark'),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilterChip(
              visualDensity: VisualDensity.compact,
              selected: s.showTlRecording,
              label: const Text('VMS recording'),
              onSelected: (v) => s.setTimelineLayer(recording: v),
            ),
            FilterChip(
              visualDensity: VisualDensity.compact,
              selected: s.showTlDetections,
              label: const Text('VMS detections'),
              onSelected: (v) => s.setTimelineLayer(detections: v),
            ),
            FilterChip(
              visualDensity: VisualDensity.compact,
              selected: s.showTlAi,
              label: const Text('AI analysis'),
              onSelected: (v) => s.setTimelineLayer(ai: v),
            ),
            FilterChip(
              visualDensity: VisualDensity.compact,
              selected: s.showTlAlerts,
              label: const Text('Critical AI alerts'),
              onSelected: (v) => s.setTimelineLayer(alerts: v),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 56,
          child: _TimelineTrack(),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final h in ['00:00', '06:00', '12:00', '18:00', '24:00']) Text(h, style: mono(size: 9)),
          ],
        ),
      ],
    );
  }

  Widget _legend(Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 4),
        Text(label, style: mono(size: 9)),
      ],
    );
  }
}

class _TimelineTrack extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final dayStart = dateOnly(s.playbackDay).millisecondsSinceEpoch ~/ 1000;
    final heat = s.showTlDetections ? s.playbackMotionHeat : const <(double, double)>[];
    final motions = <double>[
      if (s.showTlAlerts)
        for (final n in s.playbackCamMotions)
          if (parseEventTime(n.time, s.playbackDay) != null)
            parseEventTime(n.time, s.playbackDay)!.difference(dateOnly(s.playbackDay)).inSeconds / 86400,
      if (s.showTlAi)
        for (final v in s.playbackVlmLogs)
          if (v.at != null && sameCalendarDay(v.at!, s.playbackDay))
            v.at!.difference(dateOnly(s.playbackDay)).inSeconds / 86400,
    ];
    final marks = [
      for (final b in s.playbackCamBookmarks)
        if (sameCalendarDay(b.at, s.playbackDay)) b.at.difference(dateOnly(s.playbackDay)).inSeconds / 86400.0,
    ];
    return ValueListenableBuilder<double>(
      valueListenable: s.playheadTick,
      builder: (context, playhead, _) {
    return LayoutBuilder(
      builder: (context, box) {
        return SeekHover(
          day: s.playbackDay,
          child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            final t = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
            s.seekPlaybackFraction(t);
          },
          onHorizontalDragStart: (_) => s.playbackScrubbing = true,
          onHorizontalDragUpdate: (d) {
            final t = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
            s.setTimelineClock(t);
          },
          onHorizontalDragEnd: (_) {
            s.playbackScrubbing = false;
            s.seekPlaybackFraction(s.timelineT);
          },
          onLongPressStart: (d) {
            s.playbackScrubbing = true;
            final t = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
            s.setPlaybackRange(timelineTToUnix(s.playbackDay, t), timelineTToUnix(s.playbackDay, t) + 1);
          },
          onLongPressMoveUpdate: (d) {
            final t = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
            final start = s.playbackRange?.$1 ?? dayStart;
            s.setPlaybackRange(start, timelineTToUnix(s.playbackDay, t));
          },
          onLongPressEnd: (_) => s.playbackScrubbing = false,
          child: CustomPaint(
            painter: RecordingRulerPainter(
              blocks: s.showTlRecording ? s.playbackBlocks : const [],
              playhead: playhead,
              heat: heat,
              motions: motions,
              bookmarks: marks,
              range: s.playbackRange,
              dayStart: dayStart,
              bar: Midnight.infoContainer,
              motion: Midnight.warning,
              bookmark: Midnight.primary,
              play: Midnight.warning,
              rangeFill: Midnight.primary.withValues(alpha: 0.22),
              track: Midnight.cardHigh,
            ),
            size: Size(box.maxWidth, 56),
          ),
        ),
        );
      },
    );
      },
    );
  }
}

class RecordingRulerPainter extends CustomPainter {
  RecordingRulerPainter({
    required this.blocks,
    required this.playhead,
    required this.heat,
    required this.motions,
    required this.bookmarks,
    required this.range,
    required this.dayStart,
    required this.bar,
    required this.motion,
    required this.bookmark,
    required this.play,
    required this.rangeFill,
    required this.track,
    this.compact = false,
  });

  final List<VodBlock> blocks;
  final double playhead;
  final List<(double, double)> heat;
  final List<double> motions;
  final List<double> bookmarks;
  final (int, int)? range;
  final int dayStart;
  final Color bar;
  final Color motion;
  final Color bookmark;
  final Color play;
  final Color rangeFill;
  final Color track;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final top = compact ? 8.0 : 16.0;
    final bottom = compact ? size.height - 6 : size.height - 10;
    final r = RRect.fromLTRBR(0, top, size.width, bottom, const Radius.circular(6));
    canvas.drawRRect(r, Paint()..color = track);
    double x(double t) => t.clamp(0.0, 1.0) * size.width;
    for (final b in blocks) {
      final left = x(b.startSec / 86400);
      final right = x(b.endSec / 86400);
      if (right - left < 1) continue;
      canvas.drawRRect(
        RRect.fromLTRBR(left, top + 2, right, bottom - 2, const Radius.circular(3)),
        Paint()..color = bar,
      );
    }
    final bucketW = (60 / 86400 * size.width).clamp(1.0, 6.0);
    for (final h in heat) {
      if (h.$2 <= 0) continue;
      canvas.drawRect(
        Rect.fromLTWH(x(h.$1), top + 2, bucketW, bottom - top - 4),
        Paint()..color = motion.withValues(alpha: (0.12 + h.$2 * 0.78).clamp(0.12, 0.9)),
      );
    }
    if (range != null) {
      final a = x((range!.$1 - dayStart) / 86400);
      final b = x((range!.$2 - dayStart) / 86400);
      canvas.drawRRect(
        RRect.fromLTRBR(a, top, b, bottom, const Radius.circular(6)),
        Paint()..color = rangeFill,
      );
    }
    for (final t in motions) {
      canvas.drawCircle(Offset(x(t), top + 6), 3, Paint()..color = motion);
    }
    for (final t in bookmarks) {
      final px = x(t);
      canvas.drawRect(Rect.fromCenter(center: Offset(px, (top + bottom) / 2), width: 2, height: bottom - top), Paint()..color = bookmark);
    }
    final px = x(playhead);
    canvas.drawLine(Offset(px, compact ? 2 : 8), Offset(px, size.height - 2), Paint()..color = play..strokeWidth = 2);
    if (!compact) canvas.drawCircle(Offset(px, 8), 4, Paint()..color = play);
  }

  @override
  bool shouldRepaint(covariant RecordingRulerPainter old) =>
      old.playhead != playhead ||
      old.blocks != blocks ||
      old.range != range ||
      old.heat.length != heat.length ||
      old.motions.length != motions.length;
}
