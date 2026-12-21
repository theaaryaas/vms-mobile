import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import 'settings_widgets.dart';

class SettingsExportsTab extends StatelessWidget {
  const SettingsExportsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Playback & exports', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('Download location', style: TextStyle(color: Midnight.muted, fontSize: 12)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.exportDir.isEmpty ? 'Documents / BitVivid / Exports (default)' : s.exportDir,
                  style: mono(size: 11, color: Midnight.text),
                ),
              ),
              OutlinedButton(
                onPressed: () async {
                  final dir = await getDirectoryPath(confirmButtonText: 'Select');
                  if (dir == null) return;
                  s.setExportDir(dir);
                },
                child: const Text('Browse'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Simultaneous exports: ${s.exportMaxJobs} (1–4)', style: const TextStyle(fontSize: 13)),
          Slider(
            min: 1,
            max: 4,
            divisions: 3,
            value: s.exportMaxJobs.toDouble(),
            onChanged: (v) => s.setExportMaxJobs(v.round()),
          ),
          Text('Parallel segment downloads per export: ${s.exportSegParallel} (1–8)', style: const TextStyle(fontSize: 13)),
          Slider(
            min: 1,
            max: 8,
            divisions: 7,
            value: s.exportSegParallel.toDouble(),
            onChanged: (v) => s.setExportSegParallel(v.round()),
          ),
        ],
      ),
    );
  }
}
