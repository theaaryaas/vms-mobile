import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../playback/playback_logic.dart';
import '../../state/app_state.dart';
import '../../theme.dart';

Future<void> showExportDialog(BuildContext context) async {
  final s = context.read<AppState>();
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  var preset = s.playbackRange != null ? 0 : 1;
  final name = TextEditingController(text: s.playbackCam?.name ?? 'export');
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSt) {
          (int, int) rangeFor(int p) {
            if (p == 0 && s.playbackRange != null) return s.playbackRange!;
            final hours = switch (p) {
              1 => 1,
              2 => 4,
              3 => 8,
              4 => 12,
              5 => 24,
              _ => 1,
            };
            return (now - hours * 3600, now);
          }

          return AlertDialog(
            title: const Text('Export'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Midnight.primaryContainer.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(
                        'You can export up to $exportMaxHours hours at a time. Longer clips are queued as recording segment downloads and merged on this PC.',
                        style: TextStyle(color: Midnight.text, fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final item in [
                    (0, 'Selected range'),
                    (1, 'Last Hour'),
                    (2, 'Last 4 Hours'),
                    (3, 'Last 8 Hours'),
                    (4, 'Last 12 Hours'),
                    (5, 'Last 24 Hours'),
                  ])
                    RadioListTile<int>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.$2),
                      value: item.$1,
                      groupValue: preset,
                      onChanged: item.$1 == 0 && s.playbackRange == null
                          ? null
                          : (v) => setSt(() => preset = v ?? preset),
                    ),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Name the Export', isDense: true),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  final r = rangeFor(preset);
                  Navigator.pop(ctx);
                  s.enqueueExport(startUnix: r.$1, endUnix: r.$2, name: name.text);
                },
                child: const Text('Export'),
              ),
            ],
          );
        },
      );
    },
  );
  name.dispose();
}
