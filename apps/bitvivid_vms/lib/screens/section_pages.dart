import 'dart:io';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/app_seg_bar.dart';

export 'playback/playback_page.dart';

class GisMapPage extends StatefulWidget {
  const GisMapPage({super.key});

  @override
  State<GisMapPage> createState() => _GisMapPageState();
}

class _GisMapPageState extends State<GisMapPage> {
  final MapController _map = MapController();

  LatLng _pos(Camera c) {
    if (c.lat != null && c.lng != null) return LatLng(c.lat!, c.lng!);
    final h = c.id.hashCode;
    return LatLng(28.61 + (h % 240) / 800, 77.21 + ((h ~/ 7) % 240) / 800);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = s.mapQuery.toLowerCase();
    final cams = s.allUnique.where((c) {
      if (q.isNotEmpty && !c.name.toLowerCase().contains(q) && !(c.location ?? '').toLowerCase().contains(q)) {
        return false;
      }
      switch (s.mapLayer) {
        case 'offline':
          return c.isOff;
        case 'online':
          return !c.isOff;
        default:
          return true;
      }
    }).toList();
    final points = cams.map(_pos).toList();
    return ColoredBox(
      color: Midnight.bg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Text('Operations map', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              SizedBox(
                width: 200,
                child: TextField(
                  onChanged: (v) {
                    s.mapQuery = v;
                    s.bump();
                  },
                  decoration: const InputDecoration(isDense: true, hintText: 'Search fleet / site'),
                ),
              ),
              AppSegBar(
                expanded: false,
                labels: const ['online', 'offline', 'all'],
                selectedIndex: s.mapLayer == 'online'
                    ? 0
                    : s.mapLayer == 'offline'
                        ? 1
                        : 2,
                onSelected: (i) {
                  s.mapLayer = const ['online', 'offline', 'partial'][i];
                  s.bump();
                },
              ),
              AppSegBar(
                expanded: false,
                labels: const ['Streets', 'Satellite'],
                selectedIndex: s.mapSatellite ? 1 : 0,
                onSelected: (i) {
                  s.mapSatellite = i == 1;
                  s.bump();
                },
              ),
              FilledButton.tonal(
                onPressed: () {
                  if (points.isEmpty) return;
                  _map.fitCamera(CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(36)));
                  s.mapAutofit = true;
                  s.bump();
                },
                child: const Text('Autofit'),
              ),
            ]),
            const SizedBox(height: 8),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: points.isEmpty ? const LatLng(28.61, 77.21) : points.first,
                    initialZoom: 11,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: s.mapSatellite
                          ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                          : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'bitvivid.vms',
                    ),
                    MarkerLayer(
                      markers: [
                        for (final c in cams)
                          Marker(
                            point: _pos(c),
                            width: 40,
                            height: 40,
                            child: Tooltip(
                              message: '${c.siteName.isEmpty ? c.name : '${c.siteName} · ${c.name}'} · ${c.isOff ? 'offline' : 'live'}',
                              child: Icon(Icons.videocam, color: c.isOff ? Midnight.error : Midnight.green),
                            ),
                          ),
                      ],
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
}

class ClientStatsPage extends StatelessWidget {
  const ClientStatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final mb = (s.rssBytes / (1024 * 1024)).toStringAsFixed(1);
    return ColoredBox(
      color: Midnight.bg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Client resources', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('This workstation · ${Platform.operatingSystem}', style: TextStyle(color: Midnight.muted)),
            const SizedBox(height: 20),
            _stat('Memory (RSS)', '$mb MB'),
            _stat('Live players', '${s.liveCount}'),
            _stat('Cameras loaded', '${s.cameras.length}'),
            _stat('Wall pages', '${s.wallPage} / ${s.wallPages}'),
            const SizedBox(height: 12),
            Text(
              'CPU, GPU and disk I/O are shown in the OS resource monitor. This panel tracks the BitVivid client process.',
              style: TextStyle(color: Midnight.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        SizedBox(width: 180, child: Text(k, style: TextStyle(color: Midnight.muted))),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      ]),
    );
  }
}
