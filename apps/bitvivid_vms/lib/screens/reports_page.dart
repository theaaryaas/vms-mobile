import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../api/site_store.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'page_kit.dart';
import 'reports_controls.dart';

const _fileTypes = ['xlsx', 'csv', 'pdf'];

const _reportTypes = [
  ('', 'Default'),
  ('inventory', 'Inventory'),
  ('health_summary', 'Health summary'),
];

const _columnDefs = [
  ('name', 'Name', 'camera_name'),
  ('id', 'ID', 'id'),
  ('group', 'Group', 'group'),
  ('status', 'Status', 'status'),
  ('last_activity', 'Last activity', 'last_activity'),
  ('location', 'Location', 'location'),
  ('ptz', 'PTZ', 'ptz'),
  ('gps', 'GPS', 'gps'),
  ('streams', 'Streams', 'streams'),
];

class _LocalExport {
  _LocalExport({
    required this.name,
    required this.kind,
    required this.siteName,
    required this.fileType,
    this.size,
    this.busy = false,
    DateTime? created,
  }) : created = created ?? DateTime.now();

  final String name;
  final String kind;
  final String siteName;
  final String fileType;
  final int? size;
  final bool busy;
  final DateTime created;
}

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  String? _activitySiteId;
  String? _activityCameraKey;
  DateTime _activityDate = DateTime.now();
  String _activityFileType = 'xlsx';
  String? _reportSiteId;
  String _reportFileType = 'xlsx';
  String _reportType = '';
  final Set<String> _columns = {for (final c in _columnDefs) c.$1};
  String _historySiteId = '';
  int _historyPage = 1;
  int _historyPageSize = kTablePageSize;
  _LocalExport? _pending;
  final List<_LocalExport> _recent = [];
  final Map<String, int> _sizesByName = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppState>().refreshReportStatus();
    });
  }

  String _colValue(Camera c, String id) {
    switch (id) {
      case 'name':
        return c.name;
      case 'id':
        return '${c.id}';
      case 'group':
        return c.groupName ?? '—';
      case 'status':
        return c.isOff ? 'Offline' : 'Online';
      case 'last_activity':
        return formatFriendlyWhen(c.lastActivity);
      case 'location':
        return (c.location ?? '').trim().isEmpty ? '—' : c.location!;
      case 'ptz':
        return c.isPtz ? 'Yes' : 'No';
      case 'gps':
        return c.lat == null ? '—' : '${c.lat}, ${c.lng}';
      case 'streams':
        return [
          if (c.rtspMain != null) 'Main',
          if (c.rtspSub != null) 'Sub',
        ].join(' · ');
      default:
        return '—';
    }
  }

  String _fileBadge(String name, String kind, String fileType) {
    final n = name.toLowerCase();
    if (n.endsWith('.xlsx') || fileType == 'xlsx') return 'XLSX';
    if (n.endsWith('.csv') || fileType == 'csv') return 'CSV';
    if (n.endsWith('.pdf') || fileType == 'pdf') return 'PDF';
    final k = kind.trim();
    return k.isEmpty ? 'FILE' : k.toUpperCase();
  }

  Future<void> _generate({
    required String name,
    required String kind,
    required String siteName,
    required String fileType,
    required Future<int?> Function() run,
  }) async {
    setState(() {
      _pending = _LocalExport(name: name, kind: kind, siteName: siteName, fileType: fileType, busy: true);
    });
    final size = await run();
    if (!mounted) return;
    final status = context.read<AppState>().cameraReportStatus;
    setState(() {
      _pending = null;
      if (size != null) {
        _sizesByName[name] = size;
        _recent.insert(
          0,
          _LocalExport(name: name, kind: kind, siteName: siteName, fileType: fileType, size: size),
        );
      }
    });
    if (size != null) {
      final s = context.read<AppState>();
      showKitSnack(
        context,
        status.startsWith('Saved ') ? status : 'Saved $name',
        actionLabel: s.lastSavedReportPath.isEmpty ? null : 'Open folder',
        onAction: s.lastSavedReportPath.isEmpty ? null : s.openLastReportFolder,
      );
    } else if (status.isNotEmpty) {
      showKitSnack(context, status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sites = s.wallSiteList;
    final connected = [for (final site in sites) if (s.sessions.containsKey(site.id)) site];

    SavedSite? activitySite;
    for (final site in connected) {
      if (site.id == _activitySiteId) {
        activitySite = site;
        break;
      }
    }
    activitySite ??= connected.isEmpty ? null : connected.first;

    final activityCams = [
      for (final c in s.cameras)
        if (activitySite != null && c.siteId == activitySite.id) c,
    ];
    Camera? activityCamera;
    for (final c in activityCams) {
      if (c.playerKey == _activityCameraKey) {
        activityCamera = c;
        break;
      }
    }
    activityCamera ??= activityCams.isEmpty ? null : activityCams.first;

    SavedSite? reportSite;
    for (final site in connected) {
      if (site.id == _reportSiteId) {
        reportSite = site;
        break;
      }
    }
    reportSite ??= connected.isEmpty ? null : connected.first;

    final selectedCols = [for (final c in _columnDefs) if (_columns.contains(c.$1)) c];
    final previewCams = [
      for (final c in s.cameras)
        if (reportSite != null && c.siteId == reportSite.id) c,
    ].take(3).toList();

    final serverExports = [
      for (final e in s.cameraReportExports)
        if (_historySiteId.isEmpty || e.siteId == _historySiteId) e,
    ];
    String historySiteName = '';
    for (final site in sites) {
      if (site.id == _historySiteId) historySiteName = site.name;
    }
    final recentVisible = [
      for (final r in _recent)
        if (_historySiteId.isEmpty || r.siteName == historySiteName)
          if (!serverExports.any((e) => e.name == r.name)) r,
    ];

    return Scaffold(
      backgroundColor: Midnight.bg,
      body: LayoutBuilder(
        builder: (context, box) {
          final stackBuilders = box.maxWidth < 800;
          return Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  breadcrumb: 'Analytics · Reports',
                  title: 'Reports',
                  intro: 'Camera activity and inventory reports for connected sites. Files save to this PC.',
                  trailing: OutlinedButton.icon(
                    onPressed: s.reportStatusBusy ? null : s.refreshReportStatus,
                    icon: s.reportStatusBusy
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.refresh, size: 16),
                    label: const Text('Refresh'),
                  ),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: sites.isEmpty
                      ? Center(child: Text('Connect a VMS site to see reports.', style: TextStyle(color: Midnight.muted)))
                      : ListView(
                          children: [
                            if (stackBuilders) ...[
                              _activityCard(s, connected, activitySite, activityCams, activityCamera),
                              const SizedBox(height: 12),
                              _cameraReportCard(s, connected, reportSite, selectedCols, previewCams),
                            ] else
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: _activityCard(s, connected, activitySite, activityCams, activityCamera)),
                                  const SizedBox(width: 12),
                                  Expanded(child: _cameraReportCard(s, connected, reportSite, selectedCols, previewCams)),
                                ],
                              ),
                            const SizedBox(height: 22),
                            _history(s, sites, serverExports, recentVisible),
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

  Widget _activityCard(
    AppState s,
    List<SavedSite> connected,
    SavedSite? site,
    List<Camera> cams,
    Camera? camera,
  ) {
    final online = camera != null && !camera.isOff;
    return KitCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Midnight.primaryContainer, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.timeline, color: Midnight.primary, size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Activity', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ],
          ),
          Text('Uptime for one camera on one day.', style: TextStyle(fontSize: 13, color: Midnight.muted)),
          const SizedBox(height: 12),
          if (connected.isEmpty)
            Text('Connect a site to generate.', style: TextStyle(color: Midnight.muted, fontSize: 13))
          else ...[
            ReportSingleSelect<String>(
              label: '',
              hint: 'Site',
              searchable: true,
              value: site?.id,
              items: [for (final x in connected) x.id],
              name: (id) {
                for (final x in connected) {
                  if (x.id == id) return x.name;
                }
                return id;
              },
              onChanged: (v) => setState(() {
                _activitySiteId = v;
                _activityCameraKey = null;
              }),
            ),
            const SizedBox(height: 8),
            ReportSingleSelect<String>(
              label: '',
              hint: 'Camera',
              searchable: true,
              enabled: cams.isNotEmpty,
              value: camera?.playerKey,
              items: [for (final c in cams) c.playerKey],
              name: (key) {
                for (final c in cams) {
                  if (c.playerKey == key) return c.name;
                }
                return key;
              },
              onChanged: (v) => setState(() => _activityCameraKey = v),
            ),
            const SizedBox(height: 8),
            ReportDateField(
              label: '',
              value: _activityDate,
              onPick: (d) => setState(() => _activityDate = d),
            ),
            const SizedBox(height: 8),
            SegmentedControl(
              value: _activityFileType,
              tabs: [for (final t in _fileTypes) KitSegTab(t, t.toUpperCase())],
              onChanged: (v) => setState(() => _activityFileType = v),
            ),
            const SizedBox(height: 12),
            Text('Today so far', style: TextStyle(fontSize: 12, color: Midnight.muted)),
            const SizedBox(height: 6),
            TodayStatusBar(online: online),
            const SizedBox(height: 6),
            Text(
              camera == null ? 'Select a camera' : (online ? 'Online now' : 'Offline now'),
              style: TextStyle(fontSize: 13, color: Midnight.muted),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: s.reportStatusBusy || camera == null
                    ? null
                    : () => _generate(
                          name: '${camera.name} activity ${reportYmd(_activityDate)}.$_activityFileType',
                          kind: 'Activity',
                          siteName: camera.siteName,
                          fileType: _activityFileType,
                          run: () => s.downloadCameraActivityReport(
                            siteId: camera.siteId,
                            cameraName: camera.name,
                            date: reportYmd(_activityDate),
                            fileType: _activityFileType,
                          ),
                        ),
                icon: const Icon(Icons.play_arrow, size: 16),
                label: Text('Generate ${_activityFileType.toUpperCase()}'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cameraReportCard(
    AppState s,
    List<SavedSite> connected,
    SavedSite? site,
    List<(String, String, String)> selectedCols,
    List<Camera> previewCams,
  ) {
    return KitCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Midnight.primaryContainer, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.table_chart_outlined, color: Midnight.primary, size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Camera report', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ],
          ),
          Text('Inventory of cameras on one site.', style: TextStyle(fontSize: 13, color: Midnight.muted)),
          const SizedBox(height: 12),
          if (connected.isEmpty)
            Text('Connect a site to generate.', style: TextStyle(color: Midnight.muted, fontSize: 13))
          else ...[
            ReportSingleSelect<String>(
              label: '',
              hint: 'Site',
              searchable: true,
              value: site?.id,
              items: [for (final x in connected) x.id],
              name: (id) {
                for (final x in connected) {
                  if (x.id == id) return x.name;
                }
                return id;
              },
              onChanged: (v) => setState(() => _reportSiteId = v),
            ),
            const SizedBox(height: 8),
            ReportSingleSelect<String>(
              label: '',
              hint: 'Report type',
              value: _reportType,
              items: [for (final t in _reportTypes) t.$1],
              name: (v) {
                for (final t in _reportTypes) {
                  if (t.$1 == v) return t.$2;
                }
                return v;
              },
              onChanged: (v) => setState(() => _reportType = v),
            ),
            const SizedBox(height: 8),
            SegmentedControl(
              value: _reportFileType,
              tabs: [for (final t in _fileTypes) KitSegTab(t, t.toUpperCase())],
              onChanged: (v) => setState(() => _reportFileType = v),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('Columns', style: TextStyle(fontSize: 12, color: Midnight.muted)),
                const Spacer(),
                Text('${_columns.length} of 9', style: TextStyle(fontSize: 12, color: Midnight.muted)),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              children: [
                for (final col in _columnDefs)
                  _chip(col.$1, col.$2, _columns.contains(col.$1), () {
                    setState(() {
                      if (_columns.contains(col.$1)) {
                        if (_columns.length <= 1) return;
                        _columns.remove(col.$1);
                      } else {
                        _columns.add(col.$1);
                      }
                    });
                  }),
              ],
            ),
            const SizedBox(height: 10),
            Text('Preview', style: TextStyle(fontSize: 12, color: Midnight.muted)),
            const SizedBox(height: 6),
            _previewTable(selectedCols, previewCams),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: s.reportStatusBusy || site == null
                    ? null
                    : () => _generate(
                          name: '${site.name} ${_reportType.isEmpty ? 'report' : _reportType}.$_reportFileType',
                          kind: _reportType.isEmpty ? 'Camera report' : _reportTypes.firstWhere((t) => t.$1 == _reportType).$2,
                          siteName: site.name,
                          fileType: _reportFileType,
                          run: () => s.downloadDetailedCameraReport(
                            siteId: site.id,
                            fileType: _reportFileType,
                            reportType: _reportType,
                            columns: selectedCols.map((c) => c.$3).join(','),
                          ),
                        ),
                icon: const Icon(Icons.play_arrow, size: 16),
                label: Text('Generate ${_reportFileType.toUpperCase()}'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(String id, String label, bool on, VoidCallback toggle) {
    return Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 6),
      child: Material(
        color: on ? Midnight.primaryContainer : Midnight.lowest,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          onTap: toggle,
          borderRadius: BorderRadius.circular(99),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: on ? Midnight.onPrimaryContainer : Midnight.text,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _previewTable(List<(String, String, String)> cols, List<Camera> cams) {
    if (cols.isEmpty) return const SizedBox.shrink();
    Widget cell(String t, {bool head = false}) {
      return SizedBox(
        width: 120,
        child: Text(
          t.isEmpty ? '—' : t,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: head ? FontWeight.w700 : FontWeight.w500,
            color: head ? Midnight.muted : Midnight.text,
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Midnight.lowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Midnight.line),
      ),
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [for (final c in cols) cell(c.$2, head: true)]),
            const SizedBox(height: 6),
            if (cams.isEmpty)
              Text('No cameras on this site.', style: TextStyle(fontSize: 12, color: Midnight.muted))
            else
              for (final cam in cams)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [for (final c in cols) cell(_colValue(cam, c.$1))]),
                ),
          ],
        ),
      ),
    );
  }

  Widget _history(AppState s, List<SavedSite> sites, List<CameraReportExport> server, List<_LocalExport> recent) {
    final historySites = [
      ('', 'All'),
      for (final site in sites) (site.id, site.name),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Export history', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            SizedBox(
              width: 220,
              child: ReportSingleSelect<String>(
                label: '',
                hint: 'Site',
                value: _historySiteId,
                items: [for (final x in historySites) x.$1],
                name: (id) {
                  for (final x in historySites) {
                    if (x.$1 == id) return x.$2;
                  }
                  return id;
                },
                onChanged: (v) => setState(() {
                  _historySiteId = v;
                  _historyPage = 1;
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Builder(
          builder: (context) {
            final rows = <Widget>[
              if (_pending != null) _pendingRow(_pending!),
              for (final r in recent) _localRow(r),
              for (final e in server) _serverRow(s, e),
            ];
            final page = clampTablePage(_historyPage, rows.length, _historyPageSize);
            final paged = tablePageSlice(rows, page, _historyPageSize);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ReportTableShell(
                  emptyLabel: 'No reports for this site.',
                  header: const ReportTableHeader(
                    children: [
                      ReportHeaderCell('Report', flex: 4),
                      ReportHeaderCell('Site', flex: 2),
                      ReportHeaderCell('Created', flex: 2),
                      ReportHeaderCell('Size', width: 88),
                      ReportHeaderCell('', width: 84),
                    ],
                  ),
                  rows: paged,
                ),
                ReportPager(
                  page: page,
                  pages: tablePageCount(rows.length, _historyPageSize),
                  total: rows.length,
                  from: rows.isEmpty ? 0 : (page - 1) * _historyPageSize + 1,
                  to: ((page - 1) * _historyPageSize + paged.length).clamp(0, rows.length),
                  unit: 'reports',
                  onPage: (p) => setState(() => _historyPage = p),
                  pageSize: _historyPageSize,
                  pageSizes: kTablePageSizes,
                  onPageSize: (n) => setState(() {
                    _historyPageSize = n;
                    _historyPage = 1;
                  }),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _pendingRow(_LocalExport row) {
    return SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Row(
                children: [
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Generating', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Midnight.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ReportCell(row.siteName.isEmpty ? '—' : row.siteName, flex: 2),
            ReportCell('—', flex: 2),
            const SizedBox(width: 88, child: Text('—', style: TextStyle(fontSize: 12))),
            SizedBox(
              width: 84,
              child: TextButton(
                onPressed: () => context.read<AppState>().cancelReportDownload(),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _localRow(_LocalExport row) {
    return SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(flex: 4, child: _reportIdentity(_fileBadge(row.name, row.kind, row.fileType), row.name, row.kind)),
            ReportCell(row.siteName.isEmpty ? '—' : row.siteName, flex: 2),
            ReportCell(formatFriendlyDateTime(row.created), flex: 2),
            SizedBox(
              width: 88,
              child: Text(row.size == null ? '—' : formatBytes(row.size!), style: const TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 84),
          ],
        ),
      ),
    );
  }

  Widget _serverRow(AppState s, CameraReportExport e) {
    final size = _sizesByName[e.name];
    return SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(flex: 4, child: _reportIdentity(_fileBadge(e.name, e.kind, ''), e.name, e.kind.isEmpty ? 'Export' : e.kind)),
            ReportCell(e.siteName.isEmpty ? '—' : e.siteName, flex: 2),
            ReportCell(formatFriendlyWhen(e.created), flex: 2),
            SizedBox(
              width: 88,
              child: Text(size == null ? '—' : formatBytes(size), style: const TextStyle(fontSize: 12)),
            ),
            SizedBox(
              width: 84,
              child: Row(
                children: [
                  IconActionButton(
                    icon: Icons.download_outlined,
                    tooltip: 'Download',
                    onPressed: s.reportStatusBusy
                        ? null
                        : () async {
                            await s.downloadCameraReportExportFile(e);
                            if (!mounted) return;
                            final st = context.read<AppState>();
                            if (st.cameraReportStatus.startsWith('Saved ')) {
                              showKitSnack(
                                context,
                                st.cameraReportStatus,
                                actionLabel: st.lastSavedReportPath.isEmpty ? null : 'Open folder',
                                onAction: st.lastSavedReportPath.isEmpty ? null : st.openLastReportFolder,
                              );
                            } else if (st.cameraReportStatus.isNotEmpty) {
                              showKitSnack(context, st.cameraReportStatus);
                            }
                          },
                  ),
                  IconActionButton(
                    icon: Icons.delete_outline,
                    tooltip: 'Delete',
                    danger: true,
                    onPressed: s.reportStatusBusy ? null : () => s.deleteCameraReportExportFile(e),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reportIdentity(String badge, String name, String muted) {
    return Row(
      children: [
        StatusBadge(label: badge, tone: BadgeTone.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              Text(muted, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Midnight.muted)),
            ],
          ),
        ),
      ],
    );
  }
}
