import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../playback/stream_debug.dart';
import '../state/app_state.dart';
import '../theme.dart';

Future<void> showStreamDebugDialog(
  BuildContext context, {
  required String playerKey,
  required String cameraName,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => StreamDebugDialog(playerKey: playerKey, cameraName: cameraName),
  );
}

class StreamDebugDialog extends StatefulWidget {
  const StreamDebugDialog({super.key, required this.playerKey, required this.cameraName});

  final String playerKey;
  final String cameraName;

  @override
  State<StreamDebugDialog> createState() => _StreamDebugDialogState();
}

class _StreamDebugDialogState extends State<StreamDebugDialog> {
  String _filter = 'all';

  String _clock(DateTime at) {
    final h = at.hour.toString().padLeft(2, '0');
    final m = at.minute.toString().padLeft(2, '0');
    final s = at.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Color _levelColor(StreamDebugLevel level) {
    switch (level) {
      case StreamDebugLevel.high:
        return Midnight.error;
      case StreamDebugLevel.warning:
        return Midnight.warning;
      case StreamDebugLevel.info:
        return Midnight.secondary;
    }
  }

  Widget _statusPill(StreamDebugStatus status) {
    final active = status == StreamDebugStatus.active;
    final color = active ? Midnight.green : Midnight.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(streamDebugStatusLabel(status), style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _filterChip(String id, String label, int count, Color badge) {
    final on = _filter == id;
    return Expanded(
      child: Material(
        color: on ? Midnight.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: () => setState(() => _filter = id),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label, style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: badge.withValues(alpha: 0.22), shape: BoxShape.circle),
                  child: Text('$count', style: TextStyle(color: badge, fontSize: 10, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rowIcon(StreamDebugEntry e) {
    switch (e.kind) {
      case StreamDebugKind.connecting:
        return SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: Midnight.muted),
        );
      case StreamDebugKind.ok:
        return Icon(Icons.check_circle, size: 16, color: Midnight.green);
      case StreamDebugKind.warn:
        return Icon(
          e.level == StreamDebugLevel.high ? Icons.error : Icons.warning_amber_rounded,
          size: 16,
          color: _levelColor(e.level),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final all = s.streamDebugFor(widget.playerKey);
    final logs = filterStreamDebug(all, _filter);
    final counts = streamDebugCounts(all);
    final status = streamDebugStatusFor(all);
    final size = MediaQuery.sizeOf(context);
    final maxW = (size.width - 64).clamp(320.0, 920.0);
    final maxH = (size.height - 96).clamp(280.0, 820.0);
    final dialogW = (size.width * 0.48).clamp(520.0, 920.0).clamp(320.0, maxW);
    final dialogH = (size.height * 0.62).clamp(420.0, 820.0).clamp(280.0, maxH);
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      title: Row(
        children: [
          Expanded(
            child: Text('Stream debugger · ${widget.cameraName}', overflow: TextOverflow.ellipsis),
          ),
          _statusPill(status),
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogW,
        height: dialogH,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Plain-language notes about this camera’s connection. Not a network capture.',
              style: TextStyle(color: Midnight.muted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            DecoratedBox(
              decoration: BoxDecoration(
                color: Midnight.lowest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Midnight.line),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    _filterChip('all', 'All', counts.all, Midnight.secondary),
                    _filterChip('warning', 'Warning', counts.warning, Midnight.warning),
                    _filterChip('high', 'High alert', counts.high, Midnight.error),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: logs.isEmpty
                  ? Center(
                      child: Text(
                        'No stream events yet for this camera.',
                        style: TextStyle(color: Midnight.muted),
                      ),
                    )
                  : ListView.separated(
                      primary: false,
                      itemCount: logs.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: Midnight.line),
                      itemBuilder: (ctx, i) {
                        final e = logs[i];
                        final color = _levelColor(e.level);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 58,
                                child: Text(_clock(e.at), style: TextStyle(color: Midnight.muted, fontSize: 11)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  streamDebugLevelLabel(e.level),
                                  style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(e.message, style: const TextStyle(fontSize: 13)),
                              ),
                              const SizedBox(width: 6),
                              _rowIcon(e),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            Text('Log updated real-time', style: TextStyle(color: Midnight.muted, fontSize: 11)),
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton.icon(
          onPressed: () async {
            final text = formatStreamDebugCopy(all);
            await Clipboard.setData(ClipboardData(text: text.isEmpty ? 'No stream events yet for this camera.' : text));
          },
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copy Logs'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
