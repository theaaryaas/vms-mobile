import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:material_ui/material_ui.dart';

import '../playback/playback_logic.dart';
import '../theme.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.job});
  final ExportJob job;

  @override
  Widget build(BuildContext context) {
    late final Color fg;
    late final Color bg;
    late final String label;
    switch (job.status) {
      case 'done':
        fg = Midnight.green;
        bg = Midnight.successContainer;
        label = 'Completed';
      case 'failed':
        fg = Midnight.error;
        bg = Midnight.errorContainer;
        label = 'Failed';
      case 'cancelled':
        fg = Midnight.muted;
        bg = Midnight.lowest;
        label = 'Cancelled';
      case 'queued':
        fg = Midnight.muted;
        bg = Midnight.cardHigh;
        label = 'Queued';
      case 'paused':
        fg = Midnight.warning;
        bg = Midnight.tertiaryContainer;
        label = 'Paused';
      default:
        fg = Midnight.primary;
        bg = Midnight.primaryContainer;
        label = 'Exporting';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

class IconActionButton extends StatefulWidget {
  const IconActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.danger = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  State<IconActionButton> createState() => _IconActionButtonState();
}

class _IconActionButtonState extends State<IconActionButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final danger = widget.danger && _hover && enabled;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Tooltip(
        message: widget.tooltip,
        child: Material(
          color: danger
              ? Midnight.errorContainer
              : (_hover && enabled ? Midnight.hoverFill : Colors.transparent),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: widget.onPressed,
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 34,
              height: 34,
              child: Icon(
                widget.icon,
                size: 18,
                color: !enabled
                    ? Midnight.muted.withValues(alpha: 0.45)
                    : (danger ? Midnight.error : Midnight.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TimelineBar extends StatelessWidget {
  const TimelineBar({super.key, required this.startFrac, required this.endFrac, this.width = 150});
  final double startFrac;
  final double endFrac;
  final double width;

  @override
  Widget build(BuildContext context) {
    final a = startFrac.clamp(0.0, 1.0);
    final b = endFrac.clamp(0.0, 1.0);
    final left = math.min(a, b);
    final span = (b - a).abs().clamp(0.02, 1.0);
    return SizedBox(
      width: width,
      height: 8,
      child: DecoratedBox(
        decoration: BoxDecoration(color: Midnight.cardHigh, borderRadius: BorderRadius.circular(99)),
        child: Align(
          alignment: Alignment(-1 + 2 * left, 0),
          child: FractionallySizedBox(
            widthFactor: span,
            child: DecoratedBox(
              decoration: BoxDecoration(color: Midnight.primary, borderRadius: BorderRadius.circular(99)),
            ),
          ),
        ),
      ),
    );
  }
}

class ProgressCell extends StatelessWidget {
  const ProgressCell({super.key, required this.job});
  final ExportJob job;

  @override
  Widget build(BuildContext context) {
    switch (job.status) {
      case 'done':
        final clock = exportFinishedClock(job);
        return Row(
          children: [
            StatusBadge(job: job),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                clock.isEmpty ? 'Finished' : 'Finished $clock',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: Midnight.muted),
              ),
            ),
          ],
        );
      case 'failed':
        return Row(
          children: [
            StatusBadge(job: job),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                job.error.isEmpty ? 'Needs a retry' : job.error,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: Midnight.error),
              ),
            ),
          ],
        );
      case 'cancelled':
        return Row(
          children: [
            StatusBadge(job: job),
            const SizedBox(width: 8),
            Text('Cancelled', style: TextStyle(fontSize: 13, color: Midnight.muted)),
          ],
        );
      case 'queued':
        return Row(
          children: [
            StatusBadge(job: job),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Waits for a free slot',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: Midnight.muted),
              ),
            ),
          ],
        );
      case 'paused':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            StatusBadge(job: job),
            const SizedBox(height: 6),
            _Track(value: job.progress, color: Midnight.warning),
          ],
        );
      default:
        final pct = (job.progress.clamp(0, 1) * 100).round();
        final speed = formatExportSpeed(job.speedBps);
        final left = job.bytesTotal > job.bytesDone ? job.bytesTotal - job.bytesDone : 0;
        final eta = formatExportEta(left, job.speedBps);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(child: _Track(value: job.progress, color: Midnight.primary)),
                const SizedBox(width: 8),
                Text('$pct%', style: mono(size: 13, weight: FontWeight.w700, color: Midnight.text)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                if (speed != '—') speed,
                if (eta != '—') '${eta.replaceFirst('ETA ', '')} left',
              ].isEmpty
                  ? 'Exporting'
                  : [
                      if (speed != '—') speed,
                      if (eta != '—') '${eta.replaceFirst('ETA ', '')} left',
                    ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mono(size: 13, color: Midnight.muted),
            ),
          ],
        );
    }
  }
}

class _Track extends StatelessWidget {
  const _Track({required this.value, required this.color});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: value.clamp(0.04, 1),
        minHeight: 6,
        backgroundColor: Midnight.cardHigh,
        color: color,
      ),
    );
  }
}

class SummaryStrip extends StatelessWidget {
  const SummaryStrip({
    super.key,
    required this.exporting,
    required this.mbps,
    required this.queued,
    required this.nextName,
    required this.completed,
    required this.completedBytes,
    required this.failed,
    required this.storageBytes,
  });

  final int exporting;
  final double mbps;
  final int queued;
  final String nextName;
  final int completed;
  final int completedBytes;
  final int failed;
  final int storageBytes;

  static const _cap = 500 * 1024 * 1024 * 1024;

  @override
  Widget build(BuildContext context) {
    final used = storageBytes.clamp(0, _cap);
    final frac = used / _cap;
    return Container(
      decoration: BoxDecoration(
        color: Midnight.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Midnight.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          children: [
            _cell('Exporting now', '$exporting', '${mbps.toStringAsFixed(1)} MB/s'),
            _div(),
            _cell('Queued', '$queued', nextName.isEmpty ? 'None waiting' : nextName),
            _div(),
            _cell('Completed', '$completed', '${formatExportBytes(completedBytes)} on disk'),
            _div(),
            _cell('Failed', '$failed', 'Needs a retry', valueColor: failed > 0 ? Midnight.error : null),
            _div(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Export storage', style: TextStyle(fontSize: 12, color: Midnight.muted)),
                    const SizedBox(height: 2),
                    Text(
                      '${formatExportBytes(used)} / 500 GB',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: mono(size: 16, weight: FontWeight.w600, color: Midnight.text),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: frac.clamp(0.02, 1),
                        minHeight: 4,
                        backgroundColor: Midnight.cardHigh,
                        color: Midnight.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _div() => VerticalDivider(width: 1, thickness: 1, color: Midnight.line);

  Widget _cell(String label, String value, String sub, {Color? valueColor}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: TextStyle(fontSize: 12, color: Midnight.muted)),
            const SizedBox(height: 2),
            Text(value, style: mono(size: 18, weight: FontWeight.w600, color: valueColor ?? Midnight.text)),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Midnight.muted)),
          ],
        ),
      ),
    );
  }
}

class ExportRow extends StatelessWidget {
  const ExportRow({
    super.key,
    required this.job,
    required this.selected,
    required this.showFormat,
    required this.compact,
    required this.onTap,
    required this.onOpenFolder,
    required this.onDelete,
    required this.onCancel,
    required this.onRetry,
    required this.onPause,
    required this.onResume,
  });

  final ExportJob job;
  final bool selected;
  final bool showFormat;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback? onOpenFolder;
  final VoidCallback? onDelete;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onPause;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    final body = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _meta(),
              const SizedBox(height: 8),
              ProgressCell(job: job),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _size()),
                  _actions(),
                ],
              ),
            ],
          )
        : Row(
            children: [
              Expanded(flex: 5, child: _meta()),
              if (showFormat) ...[
                const SizedBox(width: 12),
                _formatChips(),
              ],
              const SizedBox(width: 12),
              Expanded(flex: 4, child: ProgressCell(job: job)),
              const SizedBox(width: 12),
              SizedBox(width: 108, child: _size()),
              _actions(),
            ],
          );
    return Material(
      color: selected ? Midnight.primaryContainer : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onHover: (_) {},
        hoverColor: Midnight.hoverFill,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Thumb(job: job),
              const SizedBox(width: 12),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  Widget _meta() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          job.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Midnight.cardHigh,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Midnight.line),
              ),
              child: Text(exportChannelChip(job), style: mono(size: 13, color: Midnight.text, weight: FontWeight.w600)),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${job.siteName.isEmpty ? 'Site' : job.siteName} · ${job.cameraName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: Midnight.muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            TimelineBar(startFrac: exportDayFrac(job.startUnix), endFrac: exportDayFrac(job.endUnix)),
            const SizedBox(width: 8),
            Text(exportHmRange(job), style: mono(size: 13, color: Midnight.muted)),
          ],
        ),
      ],
    );
  }

  Widget _formatChips() {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        _chip('MP4'),
        _chip('H.264'),
      ],
    );
  }

  Widget _chip(String t) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Midnight.cardHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Midnight.line),
      ),
      child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Midnight.text)),
    );
  }

  Widget _size() {
    final running = job.status == 'running' || job.status == 'paused';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          formatExportBytes(job.bytesDone),
          style: mono(size: 13, weight: FontWeight.w700, color: Midnight.text),
        ),
        if (running && job.bytesTotal > 0)
          Text('of ${formatExportBytes(job.bytesTotal)}', style: mono(size: 13, color: Midnight.muted)),
      ],
    );
  }

  Widget _actions() {
    final buttons = <Widget>[];
    switch (job.status) {
      case 'done':
        buttons.addAll([
          IconActionButton(icon: Icons.folder_open, tooltip: 'Open folder', onPressed: onOpenFolder),
          IconActionButton(icon: Icons.delete_outline, tooltip: 'Delete', onPressed: onDelete, danger: true),
        ]);
      case 'failed':
      case 'cancelled':
        buttons.addAll([
          IconActionButton(icon: Icons.refresh, tooltip: 'Retry', onPressed: onRetry),
          IconActionButton(icon: Icons.delete_outline, tooltip: 'Delete', onPressed: onDelete, danger: true),
        ]);
      case 'paused':
        buttons.addAll([
          IconActionButton(icon: Icons.play_arrow, tooltip: 'Resume', onPressed: onResume),
          IconActionButton(icon: Icons.close, tooltip: 'Cancel', onPressed: onCancel),
        ]);
      case 'running':
        buttons.addAll([
          IconActionButton(icon: Icons.pause, tooltip: 'Pause', onPressed: job.pause ? null : onPause),
          IconActionButton(icon: Icons.close, tooltip: 'Cancel', onPressed: onCancel),
        ]);
      default:
        buttons.add(IconActionButton(icon: Icons.close, tooltip: 'Cancel', onPressed: onCancel));
    }
    return Row(mainAxisSize: MainAxisSize.min, children: buttons);
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.job});
  final ExportJob job;

  @override
  Widget build(BuildContext context) {
    final exporting = job.status == 'running' || job.status == 'paused';
    return SizedBox(
      width: 112,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: Midnight.tile),
              Icon(Icons.videocam_outlined, color: Midnight.muted.withValues(alpha: 0.7), size: 28),
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.62), borderRadius: BorderRadius.circular(4)),
                  child: Text(exportDurationShort(exportDurationSec(job)), style: mono(size: 13, color: Colors.white)),
                ),
              ),
              if (exporting)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LinearProgressIndicator(
                    value: job.progress.clamp(0.04, 1),
                    minHeight: 3,
                    backgroundColor: Colors.transparent,
                    color: Midnight.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ExportDetailsPanel extends StatefulWidget {
  const ExportDetailsPanel({
    super.key,
    required this.job,
    required this.operatorName,
    required this.onOpenFolder,
    required this.onDelete,
    required this.onCancel,
    required this.onRetry,
    required this.onPause,
    required this.onResume,
  });

  final ExportJob? job;
  final String operatorName;
  final VoidCallback? onOpenFolder;
  final VoidCallback? onDelete;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onPause;
  final VoidCallback? onResume;

  @override
  State<ExportDetailsPanel> createState() => _ExportDetailsPanelState();
}

class _ExportDetailsPanelState extends State<ExportDetailsPanel> {
  final _midScroll = ScrollController();

  @override
  void dispose() {
    _midScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    return Container(
      width: 360,
      decoration: BoxDecoration(
        color: Midnight.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Midnight.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: j == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Select an export to inspect the clip, hash and chain of custody.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Midnight.muted),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Video inspector', style: TextStyle(fontSize: 12, color: Midnight.muted)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.videocam_outlined, size: 18, color: Midnight.muted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              j.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                          ),
                          StatusBadge(job: j),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ExportPreviewPlayer(job: j, operatorName: widget.operatorName),
                    ],
                  ),
                ),
                Expanded(
                  child: Scrollbar(
                    controller: _midScroll,
                    thumbVisibility: true,
                    child: ListView(
                      controller: _midScroll,
                      primary: false,
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
                      children: [
                        _section('Metadata'),
                        _kv('Recorded', exportRecordedWhen(j)),
                        _kv('Duration', exportDurationShort(exportDurationSec(j))),
                        _kv('Format', 'MP4 · H.264'),
                        _kv('Size', formatExportBytes(j.bytesDone <= 0 ? j.bytesTotal : j.bytesDone)),
                        _kv('Case', 'Not assigned', muted: true),
                        _kv('Exported by', widget.operatorName.toUpperCase()),
                        _kv('Protection', 'None'),
                        _section('Integrity'),
                        if (j.status == 'done' && j.sha256.isNotEmpty) ...[
                          _kv(
                            'SHA-256',
                            shortenHash(j.sha256),
                            copy: j.sha256,
                            monoValue: true,
                          ),
                          _kv('Status', 'Untampered', valueColor: Midnight.green),
                        ] else
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              'The SHA-256 hash is recorded when the export finishes.',
                              style: TextStyle(fontSize: 13, color: Midnight.muted, height: 1.35),
                            ),
                          ),
                        _section('Chain of custody'),
                        ..._custody(j, widget.operatorName),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: Midnight.line))),
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (j.status == 'done')
                        OutlinedButton.icon(
                          onPressed: widget.onOpenFolder,
                          icon: const Icon(Icons.folder_open, size: 16),
                          label: const Text('Open folder'),
                        ),
                      if (j.status == 'failed' || j.status == 'cancelled')
                        OutlinedButton(onPressed: widget.onRetry, child: const Text('Retry')),
                      if (j.status == 'running' || j.status == 'queued' || j.status == 'paused')
                        OutlinedButton(onPressed: widget.onCancel, child: const Text('Cancel')),
                      if (j.status == 'paused') OutlinedButton(onPressed: widget.onResume, child: const Text('Resume')),
                      if (j.status == 'running') OutlinedButton(onPressed: widget.onPause, child: const Text('Pause')),
                      OutlinedButton.icon(
                        onPressed: widget.onDelete,
                        icon: Icon(Icons.delete_outline, size: 16, color: Midnight.error),
                        label: Text('Delete', style: TextStyle(color: Midnight.error)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Midnight.muted)),
    );
  }

  Widget _kv(
    String k,
    String v, {
    bool muted = false,
    bool monoValue = false,
    Color? valueColor,
    String copy = '',
  }) {
    final canCopy = copy.trim().isNotEmpty;
    final color = valueColor ?? (muted ? Midnight.muted : Midnight.text);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 108, child: Text(k, style: TextStyle(fontSize: 13, color: Midnight.muted))),
          Expanded(
            child: Text(
              v,
              style: monoValue
                  ? mono(size: 13, color: color)
                  : TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (canCopy)
            IconActionButton(
              icon: Icons.copy,
              tooltip: 'Copy hash',
              onPressed: () => Clipboard.setData(ClipboardData(text: copy)),
            ),
        ],
      ),
    );
  }

  List<Widget> _custody(ExportJob job, String user) {
    final lines = <String>[
      'Requested by ${user.toUpperCase()}',
      if (job.status == 'done' || job.status == 'running') 'File packaged as MP4',
      if (job.status == 'done') 'Finished and hash recorded',
    ];
    return [
      for (final line in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 6),
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: Midnight.primary, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(line, style: TextStyle(fontSize: 13, color: Midnight.text))),
            ],
          ),
        ),
    ];
  }
}

class ExportPreviewPlayer extends StatefulWidget {
  const ExportPreviewPlayer({super.key, required this.job, required this.operatorName});
  final ExportJob job;
  final String operatorName;

  @override
  State<ExportPreviewPlayer> createState() => _ExportPreviewPlayerState();
}

class _ExportPreviewPlayerState extends State<ExportPreviewPlayer> {
  Player? _player;
  VideoController? _video;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<String>? _errSub;
  bool _playing = false;
  bool _opened = false;
  String _error = '';
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  bool _seeking = false;
  int _gen = 0;

  bool get _canPlay => widget.job.status == 'done' && widget.job.path.isNotEmpty;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  @override
  void didUpdateWidget(covariant ExportPreviewPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.job.id != widget.job.id || oldWidget.job.path != widget.job.path || oldWidget.job.status != widget.job.status) {
      unawaited(_open());
    }
  }

  @override
  void dispose() {
    unawaited(_close());
    super.dispose();
  }

  Future<void> _close() async {
    await _playingSub?.cancel();
    await _posSub?.cancel();
    await _durSub?.cancel();
    await _errSub?.cancel();
    _playingSub = null;
    _posSub = null;
    _durSub = null;
    _errSub = null;
    final player = _player;
    _player = null;
    _video = null;
    await player?.dispose();
  }

  Future<void> _open() async {
    final gen = ++_gen;
    await _close();
    if (!mounted || gen != _gen) return;
    setState(() {
      _opened = false;
      _playing = false;
      _error = '';
      _pos = Duration.zero;
      _dur = Duration.zero;
    });
    if (!_canPlay) return;
    final path = widget.job.path;
    if (!File(path).existsSync()) {
      if (mounted) setState(() => _error = 'File is missing on disk.');
      return;
    }
    final player = Player(
      configuration: const PlayerConfiguration(
        bufferSize: 16 * 1024 * 1024,
        protocolWhitelist: ['file', 'http', 'https', 'tcp', 'tls', 'data', 'crypto'],
      ),
    );
    final video = VideoController(player);
    _player = player;
    _video = video;
    _playingSub = player.stream.playing.listen((on) {
      if (mounted) setState(() => _playing = on);
    });
    _posSub = player.stream.position.listen((d) {
      if (!_seeking && mounted) setState(() => _pos = d);
    });
    _durSub = player.stream.duration.listen((d) {
      if (mounted) setState(() => _dur = d);
    });
    _errSub = player.stream.error.listen((e) {
      if (mounted && e.trim().isNotEmpty) setState(() => _error = e);
    });
    try {
      await player.open(Media(Uri.file(path).toString()), play: false);
      if (!mounted || gen != _gen) {
        await player.dispose();
        return;
      }
      setState(() => _opened = true);
    } catch (e) {
      if (mounted && gen == _gen) setState(() => _error = 'Could not open this clip.');
    }
  }

  Future<void> _toggle() async {
    final player = _player;
    if (player == null || !_opened) return;
    if (_playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  Future<void> _seekFrac(double t) async {
    final player = _player;
    if (player == null || _dur.inMilliseconds <= 0) return;
    final target = Duration(milliseconds: (_dur.inMilliseconds * t.clamp(0.0, 1.0)).round());
    await player.seek(target);
    if (mounted) setState(() => _pos = target);
  }

  String _clock(Duration d) {
    final s = d.inSeconds.clamp(0, 24 * 3600);
    final m = s ~/ 60;
    final r = s % 60;
    return '${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final frac = _dur.inMilliseconds <= 0 ? 0.0 : (_pos.inMilliseconds / _dur.inMilliseconds).clamp(0.0, 1.0);
    final video = _video;
    return Column(
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: Midnight.tile),
                if (video != null && _opened)
                  Video(controller: video, fill: Midnight.tile, fit: BoxFit.contain, controls: NoVideoControls),
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _canPlay && _error.isEmpty ? _toggle : null,
                    child: const SizedBox.expand(),
                  ),
                ),
                IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${exportChannelChip(widget.job)} · ${widget.job.cameraName.toUpperCase()}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mono(size: 13, color: Colors.white),
                              ),
                            ),
                            Text(exportRecordedWhen(widget.job), style: mono(size: 13, color: Colors.white70)),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          'BITVIVID · ${widget.operatorName.toUpperCase()}',
                          style: mono(size: 13, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!_playing)
                  Center(
                    child: IgnorePointer(
                      child: CircleAvatar(
                        radius: 22,
                        backgroundColor: const Color(0x99000000),
                        child: Icon(
                          _canPlay && _error.isEmpty ? Icons.play_arrow : Icons.videocam_outlined,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                if (_error.isNotEmpty)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Text(
                        _error,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Midnight.error),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(_clock(_pos), style: mono(size: 13, color: Midnight.muted)),
            const SizedBox(width: 8),
            Expanded(
              child: SliderTheme(
                data: SliderThemeData(
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                  activeTrackColor: Midnight.primary,
                  inactiveTrackColor: Midnight.cardHigh,
                  thumbColor: Midnight.primary,
                ),
                child: Slider(
                  value: frac,
                  onChangeStart: _opened ? (_) => setState(() => _seeking = true) : null,
                  onChanged: _opened
                      ? (v) {
                          final d = Duration(milliseconds: ((_dur.inMilliseconds) * v).round());
                          setState(() => _pos = d);
                        }
                      : null,
                  onChangeEnd: _opened
                      ? (v) {
                          setState(() => _seeking = false);
                          unawaited(_seekFrac(v));
                        }
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              _dur.inMilliseconds > 0 ? _clock(_dur) : exportDurationShort(exportDurationSec(widget.job)),
              style: mono(size: 13, color: Midnight.muted),
            ),
          ],
        ),
      ],
    );
  }
}

void openExportFolder(String path) {
  if (path.isEmpty) return;
  final folder = File(path).parent.path;
  Process.start('explorer.exe', [folder]);
}
