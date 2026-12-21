import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../api/site_store.dart';
import '../playback/playback_logic.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'page_kit.dart';
import 'reports_controls.dart';

class DevicesPage extends StatefulWidget {
  const DevicesPage({super.key});

  @visibleForTesting
  static int debugBuildCount = 0;

  @override
  State<DevicesPage> createState() => _DevicesPageState();
}

enum _DeviceCol { camera, site, status, lastActivity, location }

class _DevicesPageState extends State<DevicesPage> {
  final _search = TextEditingController();
  String _tab = 'all';
  String _view = 'list';
  String _siteId = '';
  String _group = '';
  _DeviceCol _sortCol = _DeviceCol.status;
  bool _sortAsc = true;
  int _page = 1;
  int _pageSize = kTablePageSize;
  String? _selectedKey;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int _activityStamp(Camera c) {
    if (c.lastActivity.trim().isEmpty) return 0;
    return DateTime.tryParse(c.lastActivity)?.millisecondsSinceEpoch ?? 1;
  }

  int _compare(Camera a, Camera b) {
    var r = 0;
    switch (_sortCol) {
      case _DeviceCol.camera:
        r = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      case _DeviceCol.site:
        r = a.siteName.toLowerCase().compareTo(b.siteName.toLowerCase());
      case _DeviceCol.status:
        r = (a.isOff ? 1 : 0).compareTo(b.isOff ? 1 : 0);
      case _DeviceCol.lastActivity:
        r = _activityStamp(a).compareTo(_activityStamp(b));
      case _DeviceCol.location:
        r = (a.location ?? '').toLowerCase().compareTo((b.location ?? '').toLowerCase());
    }
    if (r == 0) r = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return _sortAsc ? r : -r;
  }

  void _sortBy(_DeviceCol col) {
    setState(() {
      if (_sortCol == col) {
        _sortAsc = !_sortAsc;
      } else {
        _sortCol = col;
        _sortAsc = true;
      }
    });
  }

  bool _matches(Camera c, String q) => cameraMatchesSearch(c, q);

  void _setFilter(VoidCallback update) {
    setState(() {
      update();
      _page = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    DevicesPage.debugBuildCount++;
    final camerasAll = context.select<AppState, List<Camera>>((s) => s.cameras);
    final sites = context.select<AppState, List<SavedSite>>((s) => s.wallSiteList);
    final busy = context.select<AppState, bool>((s) => s.reportStatusBusy);
    final streamLabel = context.select<AppState, String>((s) => s.streamSourceLabel);
    final q = _search.text.trim();
    final scoped = [
      for (final c in camerasAll)
        if (sites.isEmpty || _siteId.isEmpty || c.siteId == _siteId)
          if (_group.isEmpty || (c.groupName ?? '') == _group) c,
    ];
    final onlineN = scoped.where((c) => !c.isOff).length;
    final offline = [for (final c in scoped) if (c.isOff) c];
    final filtered = [
      for (final c in scoped)
        if (_matches(c, q))
          if (_tab == 'all' ||
              (_tab == 'online' && !c.isOff) ||
              (_tab == 'offline' && c.isOff) ||
              (_tab == 'ptz' && c.isPtz))
            c,
    ]..sort(_compare);
    final groups = <String>{
      for (final c in camerasAll)
        if ((c.groupName ?? '').trim().isNotEmpty) c.groupName!,
    }.toList()
      ..sort();
    final ptzN = scoped.where((c) => c.isPtz).length;
    final firstOff = offline.isEmpty ? null : offline.first;
    final pct = scoped.isEmpty ? 0 : ((onlineN / scoped.length) * 100).round();
    final siteCount = {
      for (final c in scoped)
        if (c.siteId.isNotEmpty) c.siteId,
    }.length;
    final selectedKey = (_selectedKey != null && filtered.any((c) => c.playerKey == _selectedKey))
        ? _selectedKey
        : (filtered.isEmpty ? null : filtered.first.playerKey);
    Camera? selected;
    for (final c in filtered) {
      if (c.playerKey == selectedKey) selected = c;
    }
    final page = clampTablePage(_page, filtered.length, _pageSize);
    final paged = tablePageSlice(filtered, page, _pageSize);

    return Scaffold(
      backgroundColor: Midnight.bg,
      body: LayoutBuilder(
        builder: (context, box) {
          final stack = box.maxWidth < kStackDetailsAt;
          final hideLocPtz = (stack ? box.maxWidth : box.maxWidth - kDetailsWidth - 12) < 1000;
          final list = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _toolbar(sites, groups, onlineN, offline.length, scoped.length, ptzN),
              const SizedBox(height: 10),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          camerasAll.isEmpty ? 'No cameras loaded.' : 'No cameras match these filters.',
                          style: TextStyle(fontSize: 13, color: Midnight.muted),
                        ),
                      )
                    : (_view == 'grid'
                        ? _grid(paged, selectedKey)
                        : _list(paged, hideLocPtz, selectedKey)),
              ),
              ReportPager(
                page: page,
                pages: tablePageCount(filtered.length, _pageSize),
                total: filtered.length,
                from: filtered.isEmpty ? 0 : (page - 1) * _pageSize + 1,
                to: ((page - 1) * _pageSize + paged.length).clamp(0, filtered.length),
                unit: 'cameras',
                onPage: (p) => setState(() => _page = p),
                pageSize: _pageSize,
                pageSizes: kTablePageSizes,
                onPageSize: (n) => setState(() {
                  _pageSize = n;
                  _page = 1;
                }),
              ),
            ],
          );
          final details = DetailsPanel(
            width: stack ? box.maxWidth : kDetailsWidth,
            empty: 'Select a camera to see details.',
            child: selected == null ? null : _DeviceDetails(camera: selected),
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  breadcrumb: 'Configuration · Devices',
                  title: 'Devices',
                  intro: 'This page is read-only. Camera credentials are never shown.',
                  trailing: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SegmentedControl(
                        value: _view,
                        tabs: const [KitSegTab('list', 'List'), KitSegTab('grid', 'Grid')],
                        onChanged: (v) => setState(() => _view = v),
                      ),
                      OutlinedButton.icon(
                        onPressed: busy ? null : () => context.read<AppState>().refreshReportStatus(),
                        icon: busy
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.refresh, size: 16),
                        label: const Text('Refresh'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SummaryStrip(
                  cells: [
                    SummaryCell(label: 'Cameras', value: '${scoped.length}', sub: siteCount <= 1 ? '1 site' : '$siteCount sites'),
                    SummaryCell(label: 'Online', value: '$onlineN', sub: '$pct%', valueColor: Midnight.green),
                    SummaryCell(
                      label: 'Offline',
                      value: '${offline.length}',
                      sub: firstOff == null ? 'None' : '${firstOff.name} · ${formatFriendlyWhen(firstOff.lastActivity)}',
                      valueColor: offline.isEmpty ? null : Midnight.error,
                    ),
                    SummaryCell(label: 'PTZ', value: '$ptzN', sub: ptzN == 1 ? 'PTZ camera' : 'PTZ cameras'),
                    SummaryCell(label: 'Default stream', value: streamLabel, sub: 'Live wall · Settings'),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: stack
                      ? Column(
                          children: [
                            Expanded(flex: 3, child: list),
                            const SizedBox(height: 12),
                            SizedBox(height: 360, child: details),
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: list),
                            const SizedBox(width: 12),
                            details,
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _toolbar(List<SavedSite> sites, List<String> groups, int online, int offline, int all, int ptz) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          SegmentedControl(
            value: _tab,
            tabs: [
              KitSegTab('all', 'All', count: all),
              KitSegTab('online', 'Online', count: online),
              KitSegTab('offline', 'Offline', count: offline),
              KitSegTab('ptz', 'PTZ', count: ptz),
            ],
            onChanged: (v) => _setFilter(() => _tab = v),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 200,
            child: ReportSingleSelect<String>(
              label: '',
              hint: 'Site',
              value: _siteId,
              items: ['', for (final site in sites) site.id],
              name: (id) {
                if (id.isEmpty) return 'All sites';
                for (final site in sites) {
                  if (site.id == id) return site.name;
                }
                return id;
              },
              onChanged: (v) => _setFilter(() => _siteId = v),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 180,
            child: ReportSingleSelect<String>(
              label: '',
              hint: 'Group',
              value: _group,
              items: ['', ...groups],
              name: (v) => v.isEmpty ? 'All groups' : v,
              onChanged: (v) => _setFilter(() => _group = v),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 240,
            child: SizedBox(
              height: 36,
              child: TextField(
                controller: _search,
                onChanged: (_) => _setFilter(() {}),
                style: const TextStyle(fontSize: 13),
                decoration: reportSearchDecoration('Name, IP or ID'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(List<Camera> cameras, bool hideLocPtz, String? selectedKey) {
    return KitCard(
      child: Column(
        children: [
          ColoredBox(
            color: Midnight.cardHigh,
            child: ReportTableHeader(
              children: [
                ReportHeaderCell(
                  'Camera',
                  flex: 4,
                  onSort: () => _sortBy(_DeviceCol.camera),
                  sortAsc: _sortCol == _DeviceCol.camera ? _sortAsc : null,
                ),
                ReportHeaderCell(
                  'Site',
                  flex: 2,
                  onSort: () => _sortBy(_DeviceCol.site),
                  sortAsc: _sortCol == _DeviceCol.site ? _sortAsc : null,
                ),
                ReportHeaderCell(
                  'Status',
                  flex: 2,
                  onSort: () => _sortBy(_DeviceCol.status),
                  sortAsc: _sortCol == _DeviceCol.status ? _sortAsc : null,
                ),
                ReportHeaderCell(
                  'Last activity',
                  flex: 2,
                  onSort: () => _sortBy(_DeviceCol.lastActivity),
                  sortAsc: _sortCol == _DeviceCol.lastActivity ? _sortAsc : null,
                ),
                if (!hideLocPtz)
                  ReportHeaderCell(
                    'Location',
                    flex: 2,
                    onSort: () => _sortBy(_DeviceCol.location),
                    sortAsc: _sortCol == _DeviceCol.location ? _sortAsc : null,
                  ),
                if (!hideLocPtz) const ReportHeaderCell('PTZ', width: 56),
                const ReportHeaderCell('Streams', flex: 2),
                const ReportHeaderCell('', width: 42),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              itemCount: cameras.length,
              separatorBuilder: (_, __) => Divider(height: 1, color: Midnight.line),
              itemBuilder: (context, i) {
                final c = cameras[i];
                return _DeviceListRow(
                  camera: c,
                  hideLocPtz: hideLocPtz,
                  selected: c.playerKey == selectedKey,
                  onTap: () => setState(() => _selectedKey = c.playerKey),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _grid(List<Camera> cameras, String? selectedKey) {
    return LayoutBuilder(
      builder: (context, box) {
        final n = (box.maxWidth / 220).floor().clamp(1, 8);
        return GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: n,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.88,
          ),
          itemCount: cameras.length,
          itemBuilder: (context, i) {
            final c = cameras[i];
            return _DeviceGridTile(
              camera: c,
              selected: c.playerKey == selectedKey,
              onTap: () => setState(() => _selectedKey = c.playerKey),
            );
          },
        );
      },
    );
  }
}

class _DeviceListRow extends StatelessWidget {
  const _DeviceListRow({
    required this.camera,
    required this.hideLocPtz,
    required this.selected,
    required this.onTap,
  });
  final Camera camera;
  final bool hideLocPtz;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = camera;
    final gps = c.lat == null ? '' : '${c.lat}, ${c.lng}';
    return Material(
      color: selected ? Midnight.primaryContainer : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Row(
              children: [
                CameraThumbnail(width: 72, compact: true, offline: c.isOff),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      Text(
                        'ID ${c.id}${c.groupName == null || c.groupName!.isEmpty ? '' : ' · ${c.groupName}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: Midnight.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ReportCell(c.siteName.isEmpty ? '—' : c.siteName, flex: 2),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(
                label: c.isOff ? 'Offline' : 'Online',
                tone: c.isOff ? BadgeTone.error : BadgeTone.success,
              ),
            ),
          ),
          ReportCell(formatFriendlyWhen(c.lastActivity), flex: 2),
          if (!hideLocPtz)
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text((c.location ?? '').trim().isEmpty ? '—' : c.location!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  if (gps.isNotEmpty) Text(gps, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Midnight.muted)),
                ],
              ),
            ),
          if (!hideLocPtz) SizedBox(width: 56, child: Text(c.isPtz ? 'Yes' : 'No', style: const TextStyle(fontSize: 12))),
          Expanded(flex: 2, child: _StreamChips(camera: c)),
          SizedBox(
            width: 42,
            child: IconActionButton(
              icon: Icons.live_tv_outlined,
              tooltip: 'Open live view',
              onPressed: () => context.read<AppState>().openLiveView(c),
            ),
          ),
        ],
      ),
        ),
      ),
    );
  }
}

class _DeviceGridTile extends StatelessWidget {
  const _DeviceGridTile({required this.camera, required this.selected, required this.onTap});
  final Camera camera;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = camera;
    return Material(
      color: Midnight.card,
      borderRadius: BorderRadius.circular(kPageCardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(kPageCardRadius),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(kPageCardRadius),
            border: Border.all(color: selected ? Midnight.primary : Midnight.line),
          ),
          clipBehavior: Clip.antiAlias,
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    return CameraThumbnail(
                      width: box.maxWidth,
                      live: !c.isOff,
                      offline: c.isOff,
                      name: c.name,
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              Text(
                [c.siteName, c.location ?? ''].where((e) => e.trim().isNotEmpty).join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: Midnight.muted),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  StatusBadge(label: c.isOff ? 'Offline' : 'Online', tone: c.isOff ? BadgeTone.error : BadgeTone.success),
                  const SizedBox(width: 6),
                  Expanded(child: _StreamChips(camera: c)),
                  IconActionButton(
                    icon: Icons.live_tv_outlined,
                    tooltip: 'Open live view',
                    onPressed: () => context.read<AppState>().openLiveView(c),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StreamChips extends StatelessWidget {
  const _StreamChips({required this.camera});
  final Camera camera;

  @override
  Widget build(BuildContext context) {
    final labels = <String>[
      if (camera.rtspMain != null) 'Main',
      if (camera.rtspSub != null) 'Sub',
    ];
    if (labels.isEmpty) return Text('—', style: TextStyle(fontSize: 12, color: Midnight.muted));
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final l in labels)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: Midnight.lowest, borderRadius: BorderRadius.circular(99), border: Border.all(color: Midnight.line)),
            child: Text(l, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
          ),
      ],
    );
  }
}

class _DeviceDetails extends StatelessWidget {
  const _DeviceDetails({required this.camera});
  final Camera camera;

  @override
  Widget build(BuildContext context) {
    final c = camera;
    final gps = c.lat == null ? '—' : '${c.lat}, ${c.lng}';
    final streams = [
      if (c.rtspMain != null) 'Main',
      if (c.rtspSub != null) 'Sub',
    ];
    final options = cameraOptionsLabel(c);
    final rtspMain = sanitizeRtspForDisplay(c.rtspMain);
    final rtspSub = sanitizeRtspForDisplay(c.rtspSub);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Row(
            children: [
              Icon(Icons.videocam_outlined, size: 18, color: Midnight.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              StatusBadge(
                label: c.isOff ? 'Offline' : 'Online',
                tone: c.isOff ? BadgeTone.error : BadgeTone.success,
              ),
            ],
          ),
        ),
        Divider(height: 1, color: Midnight.line),
        Expanded(
          child: ListView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            children: [
              _section('Basic information'),
              _kv('ID', '${c.id}'),
              _kv('Site', c.siteName.isEmpty ? '—' : c.siteName),
              _kv('Group', (c.groupName ?? '').trim().isEmpty ? '—' : c.groupName!),
              _kv('Location', (c.location ?? '').trim().isEmpty ? '—' : c.location!),
              _kv('Last activity', formatFriendlyWhen(c.lastActivity)),
              _kv('Criticality', _dash(c.criticality)),
              _kv('PTZ', c.isPtz ? 'Yes' : 'No'),
              _kv('GPS', gps),
              _section('Stream & connection'),
              _kv('Streams', streams.isEmpty ? '—' : streams.join(' · ')),
              _kv('RTSP Main', rtspMain.isEmpty ? '—' : rtspMain, lines: 4, copy: rtspMain),
              _kv('RTSP Sub', rtspSub.isEmpty ? '—' : rtspSub, lines: 4, copy: rtspSub),
              _kv('Camera port', _dash(c.cameraPort)),
              _kv('Host IP', cameraDisplayIp(c).isEmpty ? '—' : cameraDisplayIp(c)),
              _kv('Description', _dash(c.description), lines: 3),
              _section('Credentials & system'),
              _kv('Username', _dash(cameraDisplayUsername(c))),
              _kv('Password', cameraAdminPasswordLabel(c)),
              _kv('Recording URL', _dash(c.recordingUrl)),
              _kv('Options', options.isEmpty ? '—' : options),
              _kv('Recording FPS', _dash(c.recordingFps)),
              _kv('Snapshot URI', _dash(c.snapshotUri), lines: 3),
              _kv('5G device', _dash(c.device5gName)),
              _kv('NTP server', _dash(c.ntpServer)),
              _kv('DNS server', _dash(c.dnsServer)),
              _kv('Supported streams', _dash(c.supportedStreams), lines: 3),
              _kv('Supported capabilities', _dash(c.supportedCapabilities), lines: 3),
              _kv('Recording bandwidth', _dash(c.recordingBandwidth)),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Midnight.line))),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: FilledButton.icon(
            onPressed: c.isOff ? null : () => context.read<AppState>().openLiveView(c),
            icon: const Icon(Icons.live_tv_outlined, size: 16),
            label: const Text('Open live view'),
          ),
        ),
      ],
    );
  }

  String _dash(String? v) {
    final s = (v ?? '').trim();
    return s.isEmpty ? '—' : s;
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Midnight.muted)),
    );
  }

  Widget _kv(String k, String v, {int lines = 2, String copy = ''}) {
    final canCopy = copy.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 128, child: Text(k, style: TextStyle(fontSize: 13, color: Midnight.muted))),
          Expanded(
            child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600), maxLines: lines, overflow: TextOverflow.ellipsis),
          ),
          if (canCopy)
            IconActionButton(
              icon: Icons.copy,
              tooltip: 'Copy',
              onPressed: () => Clipboard.setData(ClipboardData(text: copy)),
            ),
        ],
      ),
    );
  }
}
