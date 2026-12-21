import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';

class PtzPanel extends StatelessWidget {
  const PtzPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cam = s.selectedCamera;
    return Container(
      width: 272,
      color: Midnight.side,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('PTZ', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Close',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () {
                  s.showPtz = false;
                  s.bump();
                },
              ),
            ],
          ),
          Text(
            cam == null ? 'Select a tile' : cam.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Midnight.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          const Center(child: SizedBox(width: 168, height: 168, child: PtzDpad(compact: true))),
          const SizedBox(height: 14),
          Text('Speed', style: TextStyle(color: Midnight.muted, fontSize: 11, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            children: [
              for (var i = 1; i <= 8; i++)
                InkWell(
                  onTap: () {
                    s.ptzSpeed = i.toDouble();
                    s.bump();
                  },
                  child: Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: s.ptzSpeed.round() == i ? Midnight.primary : Midnight.card,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Midnight.line),
                    ),
                    child: Text(
                      '$i',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: s.ptzSpeed.round() == i ? Midnight.onPrimary : Midnight.text,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _Optic('Zoom −', () => s.sendPtz('zoom_out'))),
              const SizedBox(width: 6),
              Expanded(child: _Optic('Zoom +', () => s.sendPtz('zoom_in'))),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _Optic('Focus −', () => s.sendPtz('focus_out'))),
              const SizedBox(width: 6),
              Expanded(child: _Optic('Focus +', () => s.sendPtz('focus_in'))),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _Optic('Iris −', () => s.sendPtz('iris_close'))),
              const SizedBox(width: 6),
              Expanded(child: _Optic('Iris +', () => s.sendPtz('iris_open'))),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => s.sendPtz('stop'),
            child: const Text('Stop'),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text('Presets', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const Spacer(),
              TextButton(
                onPressed: () {
                  s.ptzPresets.add('P${s.ptzPresets.length + 1}');
                  s.sendPtz('preset_save');
                },
                child: const Text('Save'),
              ),
            ],
          ),
          if (s.ptzPresets.isEmpty)
            Text('None saved for this camera.', style: TextStyle(color: Midnight.muted, fontSize: 12))
          else
            Flexible(
              child: Material(
                color: Midnight.side,
                child: ListView(
                children: [
                  for (var i = 0; i < s.ptzPresets.length; i++)
                    Material(
                      color: Midnight.side,
                      child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      hoverColor: Midnight.hoverFill,
                      title: Text(s.ptzPresets[i], style: const TextStyle(fontSize: 13)),
                      onTap: () => s.sendPtz('preset_$i'),
                    ),
                    ),
                ],
                ),
              ),
            ),
          if (s.ptzStatus.isNotEmpty)
            Text(s.ptzStatus, maxLines: 2, overflow: TextOverflow.ellipsis, style: mono(size: 11)),
        ],
      ),
    );
  }
}

class PtzOverlay extends StatelessWidget {
  const PtzOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    return IgnorePointer(
      ignoring: false,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Midnight.chrome.withValues(alpha: 0.38),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white24),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 132,
                height: 132,
                child: PtzDpad(glass: true, compact: true),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _GlassBtn(Icons.remove, () => s.sendPtz('zoom_out')),
                  const SizedBox(width: 6),
                  const Text('Zoom', style: TextStyle(color: Colors.white70, fontSize: 11)),
                  const SizedBox(width: 6),
                  _GlassBtn(Icons.add, () => s.sendPtz('zoom_in')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassBtn extends StatelessWidget {
  const _GlassBtn(this.icon, this.onTap);
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: Colors.black38,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24),
        ),
        child: Icon(icon, size: 16, color: Colors.white),
      ),
    );
  }
}

class PtzDpad extends StatelessWidget {
  const PtzDpad({super.key, this.glass = false, this.compact = false});
  final bool glass;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    Widget key(IconData icon, String action) {
      return InkWell(
        onTap: () => s.sendPtz(action),
        borderRadius: BorderRadius.circular(8),
        child: Ink(
          decoration: BoxDecoration(
            color: glass ? Colors.black26 : Midnight.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: glass ? Colors.white24 : Midnight.line),
          ),
          child: Center(
            child: Icon(icon, size: compact ? 16 : 20, color: glass ? Colors.white : Midnight.text),
          ),
        ),
      );
    }

    return GridView.count(
      crossAxisCount: 3,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: compact ? 4 : 6,
      crossAxisSpacing: compact ? 4 : 6,
      children: [
        key(Icons.north_west, 'upleft'),
        key(Icons.north, 'up'),
        key(Icons.north_east, 'upright'),
        key(Icons.west, 'left'),
        key(Icons.home_outlined, 'home'),
        key(Icons.east, 'right'),
        key(Icons.south_west, 'downleft'),
        key(Icons.south, 'down'),
        key(Icons.south_east, 'downright'),
      ],
    );
  }
}

class _Optic extends StatelessWidget {
  const _Optic(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(vertical: 10),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }
}
