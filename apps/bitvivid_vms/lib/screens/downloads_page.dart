import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/site_store.dart';
import '../playback/playback_logic.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'downloads_widgets.dart';
import 'reports_controls.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  bool _allSites = true;
  final Set<String> _siteIds = {};
  final _search = TextEditingController();
  String _tab = 'all';
  String? _selectedId;
  int _page = 1;
  int _pageSize = kTablePageSize;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Set<String> _effectiveSiteIds(List<SavedSite> sites) {
    if (_allSites) return {for (final site in sites) site.id};
    return {for (final site in sites) if (_siteIds.contains(site.id)) site.id};
  }

  void _setSites(Set<String> next, List<SavedSite> sites) {
    setState(() {
      _siteIds
        ..clear()
        ..addAll(next);
      _allSites = sites.isNotEmpty && next.length == sites.length;
      _page = 1;
    });
  }

  void _snackUndo({required String message, required VoidCallback undo, required VoidCallback commit}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger
        .showSnackBar(
          SnackBar(
            content: Text(message, style: const TextStyle(fontSize: 13)),
            action: SnackBarAction(label: 'Undo', onPressed: undo),
          ),
        )
        .closed
        .then((reason) {
          if (reason != SnackBarClosedReason.action) commit();
        });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sites = s.wallSiteList;
    final selectedIds = _effectiveSiteIds(sites);
    final allOn = sites.isNotEmpty && selectedIds.length == sites.length;
    final jobs = s.exportJobs;
    final filtered = [
      for (final job in jobs)
        if (exportMatchesSite(job, allSites: _allSites, siteIds: selectedIds, sitesEmpty: sites.isEmpty))
          if (exportMatchesSearch(job, _search.text))
            if (exportTabMatches(job, _tab)) job,
    ];
    final page = clampTablePage(_page, filtered.length, _pageSize);
    final paged = tablePageSlice(filtered, page, _pageSize);
    final selectedId = (_selectedId != null && filtered.any((j) => j.id == _selectedId))
        ? _selectedId
        : (filtered.isEmpty ? null : filtered.first.id);
    ExportJob? selected;
    for (final j in filtered) {
      if (j.id == selectedId) selected = j;
    }
    final exporting = jobs.where((j) => j.status == 'running').length;
    final paused = jobs.where((j) => j.status == 'paused').length;
    final queued = jobs.where((j) => j.status == 'queued').length;
    final completed = jobs.where((j) => j.status == 'done').toList();
    final failed = jobs.where((j) => j.status == 'failed' || j.status == 'cancelled').length;
    var mbps = 0.0;
    for (final j in jobs) {
      if (j.status == 'running') mbps += j.speedBps / (1024 * 1024);
    }
    var completedBytes = 0;
    for (final j in completed) {
      completedBytes += j.bytesTotal > 0 ? j.bytesTotal : j.bytesDone;
    }
    String nextName = '';
    for (final j in jobs.reversed) {
      if (j.status == 'queued') {
        nextName = j.fileName;
        break;
      }
    }
    final jobWord = exportJobsPhrase(jobs.length);
    final activeWord = exporting == 1 ? '1 active' : '$exporting active';

    return Scaffold(
      backgroundColor: Midnight.bg,
      body: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final stackDetails = w < 1180;
          final showFormat = w > 1440 || (w >= 900 && w < 1181);
          final compact = w < 640;
          final list = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _toolbar(sites, selectedIds, allOn, jobs),
              const SizedBox(height: 10),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Midnight.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Midnight.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            jobs.isEmpty
                                ? 'No exports yet. Use New export on Playback.'
                                : 'No exports match these filters.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: Midnight.muted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: paged.length,
                          separatorBuilder: (_, __) => Divider(height: 1, color: Midnight.line),
                          itemBuilder: (context, i) {
                            final job = paged[i];
                            return ExportRow(
                              job: job,
                              selected: job.id == selectedId,
                              showFormat: showFormat,
                              compact: compact,
                              onTap: () => setState(() => _selectedId = job.id),
                              onOpenFolder: job.path.isEmpty ? null : () => openExportFolder(job.path),
                              onDelete: () => _delete(s, [job.id], 'Export removed'),
                              onCancel: () => _cancel(s, job),
                              onRetry: () => s.retryExport(job.id),
                              onPause: () => s.pauseExport(job.id),
                              onResume: () => s.resumeExport(job.id),
                            );
                          },
                        ),
                ),
              ),
              ReportPager(
                page: page,
                pages: tablePageCount(filtered.length, _pageSize),
                total: filtered.length,
                from: filtered.isEmpty ? 0 : (page - 1) * _pageSize + 1,
                to: ((page - 1) * _pageSize + paged.length).clamp(0, filtered.length),
                unit: 'exports',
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
          final details = ExportDetailsPanel(
            job: selected,
            operatorName: s.userName,
            onOpenFolder: selected == null || selected.path.isEmpty ? null : () => openExportFolder(selected!.path),
            onDelete: selected == null ? null : () => _delete(s, [selected!.id], 'Export removed'),
            onCancel: selected == null ? null : () => _cancel(s, selected!),
            onRetry: selected == null ? null : () => s.retryExport(selected!.id),
            onPause: selected == null ? null : () => s.pauseExport(selected!.id),
            onResume: selected == null ? null : () => s.resumeExport(selected!.id),
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Investigation · Video evidence', style: TextStyle(fontSize: 13, color: Midnight.muted)),
                          const SizedBox(height: 4),
                          const Text('Downloads', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    Flexible(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(color: Midnight.primaryContainer, borderRadius: BorderRadius.circular(20)),
                            child: Text('$jobWord · $activeWord', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Midnight.onPrimaryContainer)),
                          ),
                          OutlinedButton.icon(
                            onPressed: completed.isEmpty ? null : () => _delete(s, [for (final j in completed) j.id], 'Cleared completed exports'),
                            icon: const Icon(Icons.done_all, size: 16),
                            label: const Text('Clear completed'),
                          ),
                          OutlinedButton.icon(
                            onPressed: s.refreshExportSizes,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('Refresh'),
                          ),
                          FilledButton.icon(
                            onPressed: () => s.setPage(AppState.pagePlayback),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('New export'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Text('Exported video clips across connected sites.', style: TextStyle(fontSize: 13, color: Midnight.muted)),
                const SizedBox(height: 14),
                SummaryStrip(
                  exporting: exporting + paused,
                  mbps: mbps,
                  queued: queued,
                  nextName: nextName,
                  completed: completed.length,
                  completedBytes: completedBytes,
                  failed: failed,
                  storageBytes: completedBytes,
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: stackDetails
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

  Widget _toolbar(List<SavedSite> sites, Set<String> selectedIds, bool allOn, List<ExportJob> jobs) {
    int n(String tab) => jobs.where((j) => exportTabMatches(j, tab)).length;
    Widget tab(String id, String label) {
      final on = _tab == id;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Material(
          color: on ? Midnight.primaryContainer : Midnight.lowest,
          elevation: on ? 2 : 0,
          shadowColor: Colors.black26,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: () => setState(() {
              _tab = id;
              _page = 1;
            }),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Text(
                '$label ${n(id)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: on ? Midnight.onPrimaryContainer : Midnight.text,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
      children: [
        tab('all', 'All'),
        tab('exporting', 'Exporting'),
        tab('queued', 'Queued'),
        tab('completed', 'Completed'),
        tab('failed', 'Failed'),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: ReportMultiSelect<String>(
            label: '',
            hint: 'Site',
            allLabel: 'All',
            values: selectedIds,
            items: [for (final site in sites) site.id],
            name: (id) {
              for (final site in sites) {
                if (site.id == id) return site.name;
              }
              return id;
            },
            extraHeader: sites.isEmpty
                ? null
                : InkWell(
                    onTap: () {
                      if (allOn) {
                        _setSites({}, sites);
                      } else {
                        _setSites({for (final site in sites) site.id}, sites);
                      }
                    },
                    child: SizedBox(
                      height: 36,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            ReportCheck(on: allOn),
                            const SizedBox(width: 8),
                            const Text('All', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ),
            onChanged: (next) => _setSites(next, sites),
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
              decoration: reportSearchDecoration('File, camera or case ID'),
            ),
          ),
        ),
      ],
    ),
    );
  }

  void _delete(AppState s, List<String> ids, String message) {
    if (ids.isEmpty) return;
    s.trashExports(ids);
    _snackUndo(message: message, undo: s.restoreTrashedExports, commit: s.commitTrashedExports);
  }

  void _cancel(AppState s, ExportJob job) {
    s.cancelExport(job.id);
    _snackUndo(
      message: 'Export cancelled',
      undo: () => s.undoCancelExport(job.id),
      commit: () {},
    );
  }
}
