import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/alert_logic.dart';
import '../api/models.dart';
import '../api/site_store.dart';
import '../playback/playback_logic.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'page_kit.dart';
import 'reports_controls.dart';

class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key});

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  final _search = TextEditingController();
  String _tab = 'all';
  String _siteId = '';
  String? _selectedKey;
  int _page = 1;
  int _pageSize = kTablePageSize;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _isOffline(AlertGroup g) {
    if (g.isSite) return true;
    final t = '${g.title} ${g.body} ${g.headline}'.toLowerCase();
    return t.contains('offline') || t.contains('health') || t.contains('video loss') || t.contains('no signal');
  }

  bool _isPerson(AlertGroup g) {
    final t = '${g.title} ${g.body}'.toLowerCase();
    return t.contains('person') || t.contains('human') || t.contains('people');
  }

  double? _confidence(AlertGroup g) {
    final m = RegExp(r'(\d+(?:\.\d+)?)\s*%').firstMatch(g.body);
    if (m == null) return null;
    final v = double.tryParse(m.group(1)!);
    if (v == null) return null;
    return (v > 1 ? v / 100 : v).clamp(0.0, 1.0);
  }

  DateTime? _when(AlertGroup g) {
    final parsed = parseWhen(g.time);
    if (parsed != null) return parsed;
    final n = int.tryParse(g.time.trim());
    if (n == null) return null;
    if (n > 1000000000000) return DateTime.fromMillisecondsSinceEpoch(n).toLocal();
    if (n > 1000000000) return DateTime.fromMillisecondsSinceEpoch(n * 1000).toLocal();
    return null;
  }

  String _timeLabel(AlertGroup g) {
    final d = _when(g);
    if (d != null) return clockHms(d);
    final t = g.time.trim();
    if (RegExp(r'^\d{1,2}:\d{2}').hasMatch(t)) return t;
    return '—';
  }

  String _day(AlertGroup g) {
    final d = _when(g);
    if (d == null) return '';
    return dayLabel(d);
  }

  Camera? _cameraFor(AppState s, AlertGroup g) {
    Camera? named;
    for (final c in s.cameras) {
      if (g.camera.isNotEmpty && c.name.toLowerCase() == g.camera.toLowerCase()) {
        if (g.siteName.isEmpty || c.siteName.toLowerCase() == g.siteName.toLowerCase()) return c;
        named ??= c;
      }
    }
    return named;
  }

  String _rowSubtitle(AppState s, AlertGroup g) {
    final cam = _cameraFor(s, g);
    final loc = (cam?.location ?? '').trim();
    final parts = <String>[
      if (g.camera.trim().isNotEmpty) g.camera.trim(),
      if (g.siteName.trim().isNotEmpty) g.siteName.trim(),
      if (loc.isNotEmpty) loc,
    ];
    if (parts.isEmpty) return g.body;
    return parts.join(' · ');
  }

  List<AlertGroup> _filter(AppState s) {
    final q = _search.text.trim().toLowerCase();
    final sites = s.wallSiteList;
    String siteName = '';
    for (final site in sites) {
      if (site.id == _siteId) siteName = site.name;
    }
    return [
      for (final g in s.displayedAlertGroups)
        if (_siteId.isEmpty || g.siteName == siteName || (_cameraFor(s, g)?.siteId == _siteId))
          if (q.isEmpty ||
              g.headline.toLowerCase().contains(q) ||
              g.camera.toLowerCase().contains(q) ||
              g.siteName.toLowerCase().contains(q) ||
              (g.body.toLowerCase().contains(q)) ||
              (_cameraFor(s, g)?.location ?? '').toLowerCase().contains(q))
            if (_tab == 'all' ||
                (_tab == 'person' && _isPerson(g)) ||
                (_tab == 'offline' && _isOffline(g)) ||
                (_tab == 'unread' && g.unread))
              g,
    ];
  }

  Future<void> _exportClip(AppState s, AlertGroup g) async {
    final cam = _cameraFor(s, g);
    if (cam == null) {
      showKitSnack(context, 'No camera matched this alert.');
      return;
    }
    final at = _when(g) ?? DateTime.now();
    var start = at.subtract(const Duration(seconds: 30)).millisecondsSinceEpoch ~/ 1000;
    var end = at.add(const Duration(seconds: 30)).millisecondsSinceEpoch ~/ 1000;
    if (end - start > exportMaxSec) {
      end = start + exportMaxSec;
    }
    if (end <= start) end = start + 1;
    await s.enqueueExportForCamera(
      cam,
      startUnix: start,
      endUnix: end,
      name: '${cam.name}_${g.headline.replaceAll(' ', '_')}',
    );
    if (!mounted) return;
    showKitSnack(context, 'Clip queued · ${cam.name}');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final groups = _filter(s);
    final page = clampTablePage(_page, groups.length, _pageSize);
    final paged = tablePageSlice(groups, page, _pageSize);
    final unread = s.displayedAlertGroups.where((g) => g.unread).length;
    final unreadCams = {
      for (final g in s.displayedAlertGroups)
        if (g.unread && g.camera.trim().isNotEmpty) g.camera,
    }.length;
    final selectedKey = (_selectedKey != null && groups.any((g) => g.key == _selectedKey))
        ? _selectedKey
        : (groups.isEmpty ? null : groups.first.key);
    AlertGroup? selected;
    for (final g in groups) {
      if (g.key == selectedKey) selected = g;
    }
    final soundOn = s.notifySound != 'off';
    final sites = s.wallSiteList;
    final personN = s.displayedAlertGroups.where(_isPerson).length;
    final offlineN = s.displayedAlertGroups.where(_isOffline).length;

    return Scaffold(
      backgroundColor: Midnight.bg,
      body: LayoutBuilder(
        builder: (context, box) {
          final stack = box.maxWidth < kStackDetailsAt;
          final list = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _toolbar(sites, s.displayedAlertGroups.length, personN, offlineN, unread),
              const SizedBox(height: 10),
              Expanded(
                child: KitCard(
                  child: groups.isEmpty
                      ? Center(
                          child: Text(
                            s.displayedAlertGroups.isEmpty ? 'No alerts yet.' : 'No alerts match these filters.',
                            style: TextStyle(fontSize: 13, color: Midnight.muted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: paged.length,
                          separatorBuilder: (_, __) => Divider(height: 1, color: Midnight.line),
                          itemBuilder: (context, i) {
                            final g = paged[i];
                            return _AlertRow(
                              group: g,
                              selected: g.key == selectedKey,
                              subtitle: _rowSubtitle(s, g),
                              time: _timeLabel(g),
                              day: _day(g),
                              person: _isPerson(g),
                              offline: _isOffline(g),
                              confidence: _confidence(g),
                              onTap: () => setState(() => _selectedKey = g.key),
                            );
                          },
                        ),
                ),
              ),
              ReportPager(
                page: page,
                pages: tablePageCount(groups.length, _pageSize),
                total: groups.length,
                from: groups.isEmpty ? 0 : (page - 1) * _pageSize + 1,
                to: ((page - 1) * _pageSize + paged.length).clamp(0, groups.length),
                unit: 'alerts',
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
          final detailsGroup = selected;
          final detailsCam = detailsGroup == null ? null : _cameraFor(s, detailsGroup);
          final details = DetailsPanel(
            width: stack ? box.maxWidth : kDetailsWidth,
            empty: 'Select an alert to see details.',
            child: detailsGroup == null
                ? null
                : _AlertDetails(
                    group: detailsGroup,
                    subtitle: _rowSubtitle(s, detailsGroup),
                    person: _isPerson(detailsGroup),
                    offline: _isOffline(detailsGroup),
                    when: _when(detailsGroup),
                    cameraIp: detailsCam == null ? '' : cameraDisplayIp(detailsCam),
                    onAck: detailsGroup.unread ? () => s.acknowledgeAlert(detailsGroup.key) : null,
                    onLive: detailsCam == null ? null : () => s.openLiveView(detailsCam),
                    onExport: detailsCam == null ? null : () => _exportClip(s, detailsGroup),
                  ),
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  breadcrumb: 'Live events',
                  title: 'Alerts',
                  live: true,
                  intro: unread == 0
                      ? 'All caught up'
                      : '$unread unread across ${unreadCams == 0 ? 'connected cameras' : '$unreadCams camera${unreadCams == 1 ? '' : 's'}'}',
                  trailing: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      IconActionButton(
                        icon: soundOn ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
                        tooltip: soundOn ? 'Sound on' : 'Sound off',
                        onPressed: () {
                          s.toggleNotifySound();
                          if (s.notifySound != 'off') {
                            SystemSound.play(SystemSoundType.click);
                          }
                        },
                      ),
                      if (unread > 0)
                        OutlinedButton(
                          onPressed: s.markAllAlertsRead,
                          child: const Text('Mark all read'),
                        ),
                    ],
                  ),
                ),
                if (s.alertsSyncError.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(s.alertsSyncError, style: TextStyle(fontSize: 13, color: Midnight.error)),
                ],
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

  Widget _toolbar(List<SavedSite> sites, int all, int person, int offline, int unread) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          SegmentedControl(
            value: _tab,
            tabs: [
              KitSegTab('all', 'All', count: all),
              KitSegTab('person', 'Person', count: person),
              KitSegTab('offline', 'Offline', count: offline),
              KitSegTab('unread', 'Unread', count: unread),
            ],
            onChanged: (v) => setState(() {
              _tab = v;
              _page = 1;
            }),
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
              onChanged: (v) => setState(() {
                _siteId = v;
                _page = 1;
              }),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 240,
            child: SizedBox(
              height: 36,
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() => _page = 1),
                style: const TextStyle(fontSize: 13),
                decoration: reportSearchDecoration('Camera or location'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({
    required this.group,
    required this.selected,
    required this.subtitle,
    required this.time,
    required this.day,
    required this.person,
    required this.offline,
    required this.confidence,
    required this.onTap,
  });

  final AlertGroup group;
  final bool selected;
  final String subtitle;
  final String time;
  final String day;
  final bool person;
  final bool offline;
  final double? confidence;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = !group.unread;
    return Material(
      color: selected ? Midnight.primaryContainer : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: group.unread ? Midnight.primary : Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              CameraThumbnail(width: 112, person: person, offline: offline),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            group.headline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: muted ? Midnight.muted : Midnight.text,
                            ),
                          ),
                        ),
                        if (group.count > 1) ...[
                          const SizedBox(width: 6),
                          Text('×${group.count}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Midnight.muted)),
                        ],
                        if (offline) ...[
                          const SizedBox(width: 6),
                          const StatusBadge(label: 'Critical', tone: BadgeTone.critical),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: Midnight.muted),
                    ),
                    if (confidence != null) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: confidence,
                          minHeight: 4,
                          backgroundColor: Midnight.lowest,
                          color: Midnight.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(time, style: mono(size: 13, color: Midnight.text, weight: FontWeight.w600)),
                  if (day.isNotEmpty) Text(day, style: TextStyle(fontSize: 12, color: Midnight.muted)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertDetails extends StatelessWidget {
  const _AlertDetails({
    required this.group,
    required this.subtitle,
    required this.person,
    required this.offline,
    required this.when,
    this.cameraIp = '',
    required this.onAck,
    required this.onLive,
    required this.onExport,
  });

  final AlertGroup group;
  final String subtitle;
  final bool person;
  final bool offline;
  final DateTime? when;
  final String cameraIp;
  final VoidCallback? onAck;
  final VoidCallback? onLive;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    return ListView(
      primary: false,
      padding: const EdgeInsets.all(14),
      children: [
        LayoutBuilder(
          builder: (context, box) => CameraThumbnail(width: box.maxWidth, person: person, offline: offline, name: group.camera),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: Text(group.headline, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            StatusBadge(
              label: group.unread ? 'Unread' : 'Acknowledged',
              tone: group.unread ? BadgeTone.accent : BadgeTone.muted,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(subtitle, style: TextStyle(fontSize: 13, color: Midnight.muted)),
        const SizedBox(height: 12),
        _kv('Camera', group.camera.isEmpty ? '—' : group.camera),
        if (cameraIp.isNotEmpty) _kv('Host IP', cameraIp),
        _kv('Site', group.siteName.isEmpty ? '—' : group.siteName),
        _kv('Count', '${group.count}'),
        _kv('Time', when == null ? '—' : formatFriendlyDateTime(when!, seconds: true)),
        if (group.body.trim().isNotEmpty) _kv('Detail', group.body),
        if (person) ...[
          const SizedBox(height: 8),
          Text('Detections in this group: ${group.count}', style: TextStyle(fontSize: 13, color: Midnight.muted)),
        ],
        if (offline) ...[
          const SizedBox(height: 10),
          Text('What to check', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Midnight.muted)),
          const SizedBox(height: 4),
          Text(
            'Confirm the camera is powered, the path to the recorder is up, and this site is still connected.',
            style: TextStyle(fontSize: 13, color: Midnight.muted),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: onAck,
              child: const Text('Acknowledge'),
            ),
            OutlinedButton.icon(
              onPressed: onLive,
              icon: const Icon(Icons.live_tv_outlined, size: 16),
              label: const Text('Open live view'),
            ),
            OutlinedButton.icon(
              onPressed: onExport,
              icon: const Icon(Icons.file_download_outlined, size: 16),
              label: const Text('Export clip'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 88, child: Text(k, style: TextStyle(fontSize: 12, color: Midnight.muted))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
