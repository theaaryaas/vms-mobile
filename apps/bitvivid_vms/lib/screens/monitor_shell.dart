import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../api/models.dart';
import '../playback/playback_logic.dart';
import '../playback/stream_policy.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/cascade_menu.dart';
import '../widgets/liquid_nav.dart';
import '../widgets/live_player.dart';
import '../widgets/stream_debug_dialog.dart';
import '../widgets/playback_speed_menu.dart';
import '../widgets/seek_hover.dart';
import '../widgets/hover_tip.dart';
import '../widgets/video_transport_bar.dart';
import '../widgets/ptz_panel.dart';
import '../widgets/site_picker.dart';
import '../widgets/update_toast.dart';
import '../widgets/app_seg_bar.dart';
import '../widgets/vms_drag.dart';
import 'alerts_page.dart';
import 'devices_page.dart';
import 'downloads_page.dart';
import 'layout_dialog.dart';
import 'playback/playback_timeline.dart';
import 'playback/recording_day_picker.dart';
import 'reports_page.dart';
import 'section_pages.dart';
import 'settings_page.dart';
import 'sites_page.dart';
import 'theme_preview_guard.dart';

class MonitorShell extends StatelessWidget {
  const MonitorShell({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final Widget main = switch (s.page) {
      AppState.pageSites => const SitesPage(),
      AppState.pageSettings => const SettingsPage(),
      AppState.pageAlerts => const AlertsPage(),
      AppState.pageMaps => const GisMapPage(),
      AppState.pageDevices => const DevicesPage(),
      AppState.pagePlayback => const PlaybackPage(),
      AppState.pageDownloads => const DownloadsPage(),
      AppState.pageReports => const ReportsPage(),
      _ => Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: s.focusedTile != null,
              child: Column(
                children: [
                  const Expanded(child: _Workspace()),
                  if (s.showTimeline) const _TimelineDock(),
                ],
              ),
            ),
            if (s.focusedTile != null) const _TileFullscreen(),
          ],
        ),
    };
    return CallbackShortcuts(
      bindings: {
        if (s.page == AppState.pageMonitor) ...{
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => s.moveSelection(-1, 0),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => s.moveSelection(1, 0),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => s.moveSelection(0, -1),
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => s.moveSelection(0, 1),
          const SingleActivator(LogicalKeyboardKey.keyF): () {
            s.focusedTile = s.focusedTile == null ? s.selectedTile : null;
            s.bump();
          },
          const SingleActivator(LogicalKeyboardKey.keyS): () => s.snapshotTile(s.selectedTile),
          const SingleActivator(LogicalKeyboardKey.keyI): () => s.instantPlayback(s.selectedTile),
          const SingleActivator(LogicalKeyboardKey.keyB): () => s.addBookmark(),
          const SingleActivator(LogicalKeyboardKey.keyR): () => s.playServerRecording(s.selectedTile),
          const SingleActivator(LogicalKeyboardKey.keyA): () => s.cycleAspect(),
          const SingleActivator(LogicalKeyboardKey.keyM): () => s.setTileStream(s.selectedTile, 'main'),
          const SingleActivator(LogicalKeyboardKey.keyU): () => s.setTileStream(s.selectedTile, 'sub'),
          const SingleActivator(LogicalKeyboardKey.keyL): () => s.toggleLite(),
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (s.page == AppState.pagePlayback && s.focusedPlayback) {
            s.focusedPlayback = false;
            s.bump();
            return;
          }
          s.focusedTile = null;
          s.bump();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
      backgroundColor: Midnight.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _NavRail(),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [
                  for (final c in previous) Positioned.fill(child: c),
                  if (current != null) Positioned.fill(child: current),
                ],
              ),
              transitionBuilder: (child, anim) {
                final offset = Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero).animate(anim);
                return FadeTransition(opacity: anim, child: SlideTransition(position: offset, child: child));
              },
              child: KeyedSubtree(key: ValueKey(s.page), child: main),
            ),
          ),
        ],
          ),
          const UpdateToastOverlay(),
        ],
      ),
        ),
      ),
    );
  }
}

class MonitorToolbar extends StatelessWidget {
  const MonitorToolbar({super.key});

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'[\s._-]+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'OP';
    if (parts.length == 1) {
      final p = parts.first;
      return (p.length >= 2 ? p.substring(0, 2) : p).toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    Widget drag(Widget child) {
      return DragToMoveArea(
        child: GestureDetector(
          onDoubleTap: () async {
            if (await windowManager.isMaximized()) {
              await windowManager.unmaximize();
            } else {
              await windowManager.maximize();
            }
          },
          behavior: HitTestBehavior.translucent,
          child: child,
        ),
      );
    }

    return Row(
      children: [
        drag(
          const Padding(
            padding: EdgeInsets.only(right: 10),
            child: BrandLogo(height: 18),
          ),
        ),
        drag(Container(width: 1, height: 22, color: Midnight.line)),
        const SizedBox(width: 6),
        const SiteWallPicker(),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(child: drag(const SizedBox.expand())),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: SizedBox(
                    height: 32,
                    child: TextField(
                      onChanged: (v) {
                        s.treeFilter = v;
                        s.bump();
                      },
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Find name or IP',
                        hintStyle: TextStyle(color: Midnight.muted, fontSize: 13),
                        prefixIcon: Icon(Icons.search, size: 18, color: Midnight.muted),
                        prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 32),
                        filled: true,
                        fillColor: Midnight.lowest,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: Midnight.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: Midnight.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide(color: Midnight.primary),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const _HeaderMetrics(),
        const SizedBox(width: 8),
        drag(Container(width: 1, height: 22, color: Midnight.line)),
        const SizedBox(width: 8),
        drag(
        MenuAnchor(
          menuChildren: [
            MenuItemButton(
              onPressed: () => s.setPage(AppState.pageSettings),
              child: const Text('Settings'),
            ),
            MenuItemButton(
              onPressed: () => s.setPage(AppState.pageSites),
              child: const Text('Sites'),
            ),
            const Divider(height: 8),
            MenuItemButton(
              onPressed: s.lockLocal,
              child: const Text('Lock'),
            ),
            MenuItemButton(
              onPressed: s.signOut,
              child: const Text('Sign out'),
            ),
          ],
          builder: (context, controller, _) {
            return HoverTip(
              message: s.userName,
              child: InkWell(
                onTap: () => controller.isOpen ? controller.close() : controller.open(),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: Midnight.primary,
                        child: Text(
                          _initials(s.userName),
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Midnight.onPrimary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 110),
                        child: Text(
                          s.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Icon(Icons.keyboard_arrow_down, size: 18, color: Midnight.muted),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        ),
        const SizedBox(width: 8),
        drag(Container(width: 1, height: 22, color: Midnight.line)),
      ],
    );
  }
}

class _HeaderMetrics extends StatelessWidget {
  const _HeaderMetrics();

  static Color _tone(double pct) {
    if (pct >= 85) return Midnight.error;
    if (pct >= 65) return Midnight.warning;
    return Midnight.green;
  }

  static String _pct(double v) => '${v.round()}%';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final gpu = s.gpuPct;
    final netMBps = s.netMbps / 8;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MetricPill(label: 'CPU', value: _pct(s.cpuPct), color: _tone(s.cpuPct)),
          const SizedBox(width: 4),
          _MetricPill(label: 'GPU', value: gpu == null ? '—' : _pct(gpu), color: gpu == null ? Midnight.muted : _tone(gpu)),
          const SizedBox(width: 4),
          _MetricPill(label: 'RAM', value: _pct(s.ramPct), color: _tone(s.ramPct)),
          const SizedBox(width: 4),
          _MetricPill(
            label: 'NET',
            value: netMBps >= 10 ? '${netMBps.round()}' : netMBps.toStringAsFixed(1),
            unit: 'MB/s',
            color: s.netMbps >= 80 ? Midnight.warning : Midnight.green,
          ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({required this.label, required this.value, required this.color, this.unit});

  final String label;
  final String value;
  final String? unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Midnight.lowest,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Midnight.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Midnight.muted)),
          const SizedBox(width: 4),
          Text(value, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Midnight.text)),
          if (unit != null) ...[
            const SizedBox(width: 2),
            Text(unit!, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: Midnight.muted)),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Midnight.side,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Midnight.line),
      ),
      child: child,
    );
  }
}

class _NavRail extends StatefulWidget {
  const _NavRail();

  @override
  State<_NavRail> createState() => _NavRailState();
}

class _NavRailState extends State<_NavRail> {
  final _trackKey = GlobalKey();
  final _itemKeys = <int, GlobalKey>{};
  Rect? _rect;
  int? _blobPage;
  var _measureQueued = false;

  GlobalKey _keyFor(int page) => _itemKeys.putIfAbsent(page, GlobalKey.new);

  void _queueMeasure() {
    if (_measureQueued) return;
    _measureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureQueued = false;
      if (!mounted) return;
      final page = context.read<AppState>().page;
      final key = _itemKeys[page];
      if (key == null) return;
      final next = rectInAncestor(_trackKey, key);
      if (next == null) return;
      if (next == _rect && page == _blobPage) return;
      setState(() {
        _rect = next;
        _blobPage = page;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    _queueMeasure();

    Widget item(IconData icon, String label, int page, {int badge = 0, bool dot = false, VoidCallback? onDoubleTap}) {
      final on = s.page == page;
      final color = on ? Midnight.onPrimaryContainer : Midnight.muted;
      return InkWell(
        onTap: () async {
          if (s.page == AppState.pageSettings && page != AppState.pageSettings) {
            if (!await confirmLeaveThemePreview(context)) return;
          }
          s.setPage(page);
        },
        onDoubleTap: onDoubleTap,
        borderRadius: BorderRadius.circular(12),
        hoverColor: Midnight.hoverFill,
        splashColor: Midnight.primary.withValues(alpha: 0.22),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: KeyedSubtree(
            key: _keyFor(page),
            child: SizedBox(
              width: 64,
              height: 52,
              child: Stack(
                children: [
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 22, color: color),
                        const SizedBox(height: 4),
                        Text(
                          label,
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
                        ),
                      ],
                    ),
                  ),
                  if (on)
                    Positioned(
                      right: 8,
                      top: 6,
                      child: Row(
                        children: [
                          Container(width: 4, height: 4, color: Colors.white.withValues(alpha: 0.85)),
                          const SizedBox(width: 2),
                          Container(width: 4, height: 4, color: Colors.white.withValues(alpha: 0.55)),
                        ],
                      ),
                    ),
                  if (dot && !on)
                    const Positioned(
                      right: 12,
                      top: 8,
                      child: SizedBox(
                        width: 8,
                        height: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: Color(0xFFFF5A54), shape: BoxShape.circle),
                        ),
                      ),
                    )
                  else if (badge > 0)
                    Positioned(
                      right: 10,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(color: Midnight.errorContainer, borderRadius: BorderRadius.circular(99)),
                        child: Text(
                          badge > 99 ? '99+' : '$badge',
                          style: TextStyle(fontSize: 9, color: Midnight.onErrorContainer),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 72,
      color: Midnight.chrome,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Stack(
        key: _trackKey,
        clipBehavior: Clip.none,
        children: [
          LiquidBlob(
            rect: _rect,
            selectionKey: _blobPage,
            color: Midnight.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          Column(
            children: [
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (_) {
                    _queueMeasure();
                    return false;
                  },
                  child: ListView(
                    primary: false,
                    padding: EdgeInsets.zero,
                    children: [
                      item(Icons.grid_view, 'Monitor', AppState.pageMonitor, onDoubleTap: () {
                        s.showSidebar = !s.showSidebar;
                        s.bump();
                      }),
                      item(Icons.history, 'Playback', AppState.pagePlayback),
                      item(Icons.download_outlined, 'Downloads', AppState.pageDownloads, badge: s.exportJobs.where((j) => j.status == 'running' || j.status == 'queued').length),
                      item(Icons.notifications_active_outlined, 'Alerts', AppState.pageAlerts, dot: s.unread > 0),
                      item(Icons.map_outlined, 'GIS', AppState.pageMaps),
                      item(Icons.dns_outlined, 'Devices', AppState.pageDevices),
                      item(Icons.domain_add_outlined, 'Sites', AppState.pageSites),
                      item(Icons.assessment_outlined, 'Reports', AppState.pageReports),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                child: Divider(height: 1, color: Midnight.line),
              ),
              item(Icons.tune, 'Settings', AppState.pageSettings),
            ],
          ),
        ],
      ),
    );
  }
}

class _Workspace extends StatelessWidget {
  const _Workspace();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final label = event.logicalKey.keyLabel;
        if (RegExp(r'^[0-9]$').hasMatch(label)) {
          s.idBuffer += label;
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter) {
          s.pickCameraById(s.idBuffer);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.showSidebar) const _CameraDrawer(),
        Expanded(
          child: Column(
            children: [
              const _MonitorHeader(),
              const Expanded(child: Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: _WallGrid())),
            ],
          ),
        ),
        if (s.showPtz) const PtzPanel(),
      ],
      ),
    );
  }
}

class _CameraDrawer extends StatefulWidget {
  const _CameraDrawer();

  @override
  State<_CameraDrawer> createState() => _CameraDrawerState();
}

class _CameraDrawerState extends State<_CameraDrawer> {
  final _viewsScroll = ScrollController();

  @override
  void dispose() {
    _viewsScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = s.treeFilter.toLowerCase();
    return Container(
      width: 220,
      color: Midnight.side,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSegBar(
            labels: const ['Tree', 'Views'],
            selectedIndex: s.treeTab ? 0 : 1,
            onSelected: (i) {
              s.treeTab = i == 0;
              s.bump();
            },
          ),
          const SizedBox(height: 8),
          TextField(
            onChanged: (v) {
              s.treeFilter = v;
              s.bump();
            },
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Filter name or IP...',
              prefixIcon: const Icon(Icons.filter_list, size: 16),
              filled: true,
              fillColor: Midnight.lowest,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Midnight.line)),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _Ghost(icon: Icons.auto_awesome_mosaic, label: 'Auto', onTap: s.autoLayout)),
            const SizedBox(width: 6),
            Expanded(child: _Ghost(icon: Icons.grid_view, label: 'Fill', onTap: s.fillWall)),
            const SizedBox(width: 6),
            Expanded(child: _Ghost(icon: Icons.layers_clear, label: 'Clear', onTap: s.clearWall)),
          ]),
          const SizedBox(height: 8),
          AppSegBar(
            labels: const ['Server Tree', 'Custom'],
            selectedIndex: s.serverTree ? 0 : 1,
            onSelected: (i) {
              s.serverTree = i == 0;
              s.bump();
            },
          ),
          const SizedBox(height: 8),
          Expanded(
            child: s.treeTab
                ? (s.serverTree ? _ServerTree(q: q) : _CustomTree(q: q))
                : Material(
                    color: Midnight.side,
                    child: Scrollbar(
                      controller: _viewsScroll,
                      thumbVisibility: true,
                      child: ListView(
                    controller: _viewsScroll,
                    primary: false,
                    padding: const EdgeInsets.only(right: 10),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text('Server views', style: TextStyle(color: Midnight.muted, fontSize: 11)),
                      ),
                      for (final v in s.views)
                        Material(
                          color: Midnight.side,
                          child: ListTile(
                          dense: true,
                          hoverColor: Midnight.hoverFill,
                          title: Text(v.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          subtitle: Text(v.summary.isEmpty ? 'Server' : v.summary, style: TextStyle(color: Midnight.muted, fontSize: 11)),
                          onTap: () {
                            s.openView(v);
                            s.fillWall();
                          },
                        ),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text('Local views', style: TextStyle(color: Midnight.muted, fontSize: 11)),
                      ),
                      for (final v in s.localViews)
                        Material(
                          color: Midnight.side,
                          child: ListTile(
                          dense: true,
                          hoverColor: Midnight.hoverFill,
                          title: Text(v.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          subtitle: Text(v.summary, style: TextStyle(color: Midnight.muted, fontSize: 11)),
                          onTap: () => s.openView(v),
                        ),
                        ),
                    ],
                  ),
                    ),
                  ),
          ),
          Divider(height: 12, color: Midnight.line),
          Text(
            '${s.liveUnique.length} live · ${s.allUnique.length} total',
            style: mono(color: Midnight.muted, size: 10),
          ),
          const SizedBox(height: 2),
          Text('Type ID + Enter to add', style: TextStyle(color: Midnight.muted, fontSize: 10)),
        ],
      ),
    );
  }

}

List<(String, int)> _locations(AppState s, {String? siteId}) {
  final map = <String, int>{};
  for (final g in s.groups.where((g) => siteId == null || g.siteId == siteId)) {
    final loc = g.location ?? 'Site';
    map[loc] = (map[loc] ?? 0) + s.camerasInGroup(g).length;
  }
  if (map.isEmpty && siteId == null) map['Site'] = s.allUnique.length;
  return map.entries.map((e) => (e.key, e.value)).toList();
}

class _ServerTree extends StatefulWidget {
  const _ServerTree({required this.q});
  final String q;

  @override
  State<_ServerTree> createState() => _ServerTreeState();
}

class _ServerTreeState extends State<_ServerTree> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = widget.q;
    final sites = s.wallSiteList;
    return Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: ListView(
      controller: _scroll,
      primary: false,
      padding: const EdgeInsets.only(right: 10),
      children: [
        for (final site in sites) ...[
          _LocHeader(
            loc: site.name,
            count: s.cameras.where((c) => c.siteId == site.id).length,
            expanded: q.isNotEmpty || s.expandedSites.contains(site.id),
            cameras: s.cameras.where((c) => c.siteId == site.id).toList(),
            onTap: () => s.toggleSiteFolder(site.id),
          ),
          if (q.isNotEmpty || s.expandedSites.contains(site.id))
            for (final loc in _locations(s, siteId: site.id))
              if (loc.$2 > 0) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: _LocHeader(
                    loc: loc.$1,
                    count: loc.$2,
                    expanded: q.isNotEmpty || s.expandedLocations.contains('${site.id}|${loc.$1}'),
                    cameras: s.camerasInLocation(loc.$1, siteId: site.id),
                    onTap: () => s.toggleLocation('${site.id}|${loc.$1}'),
                  ),
                ),
                if (q.isNotEmpty || s.expandedLocations.contains('${site.id}|${loc.$1}'))
                  for (final g in s.groups.where((g) => g.siteId == site.id && (g.location ?? 'Site') == loc.$1))
                    if (s.camerasInGroup(g).isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: _GroupHeader(
                          name: g.name,
                          expanded: q.isNotEmpty || s.expandedGroups.contains(g.key),
                          cameras: s.camerasInGroup(g),
                          onTap: () => s.toggleGroup(g.key),
                        ),
                      ),
                      if (q.isNotEmpty || s.expandedGroups.contains(g.key))
                        for (final c in s.camerasInGroup(g))
                          if (q.isEmpty || cameraMatchesSearch(c, q) || site.name.toLowerCase().contains(q.toLowerCase()))
                            _CamRow(cam: c, selected: s.tiles.any((t) => t.camera?.playerKey == c.playerKey)),
                    ],
              ],
        ],
      ],
    ),
    );
  }
}

class _CustomTree extends StatefulWidget {
  const _CustomTree({required this.q});
  final String q;

  @override
  State<_CustomTree> createState() => _CustomTreeState();
}

class _CustomTreeState extends State<_CustomTree> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = widget.q;
    final groups = s.orderedGroups.where((g) {
      final cams = s.camerasInGroup(g);
      if (cams.isEmpty) return false;
      if (q.isEmpty) return true;
      return cams.any((c) => cameraMatchesSearch(c, q));
    }).toList();
    return Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: ReorderableListView.builder(
        padding: const EdgeInsets.only(right: 10),
        scrollController: _scroll,
        primary: false,
        itemCount: groups.length,
        onReorderItem: (oldIndex, newIndex) => s.reorderCustomGroup(oldIndex, newIndex),
        itemBuilder: (context, i) {
          final g = groups[i];
          final cams = [
            for (final c in s.camerasInGroup(g))
              if (q.isEmpty || cameraMatchesSearch(c, q)) c,
          ];
          final expanded = q.isNotEmpty || s.expandedGroups.contains(g.key);
          return Column(
            key: ValueKey(g.key),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _GroupHeader(
                name: g.siteName.isEmpty ? g.name : '${g.siteName} · ${g.name}',
                expanded: expanded,
                cameras: cams,
                onTap: () => s.toggleGroup(g.key),
              ),
              if (expanded)
                for (final c in cams)
                  _CamRow(cam: c, selected: s.tiles.any((t) => t.camera?.playerKey == c.playerKey)),
            ],
          );
        },
      ),
    );
  }
}

class _LocHeader extends StatelessWidget {
  const _LocHeader({
    required this.loc,
    required this.count,
    required this.expanded,
    required this.onTap,
    required this.cameras,
  });
  final String loc;
  final int count;
  final bool expanded;
  final VoidCallback onTap;
  final List<Camera> cameras;
  @override
  Widget build(BuildContext context) {
    final row = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(children: [
          Icon(expanded ? Icons.expand_more : Icons.chevron_right, size: 16, color: Midnight.muted),
          const SizedBox(width: 6),
          Icon(Icons.location_on, size: 16, color: Midnight.secondary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              loc,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          const SizedBox(width: 6),
          Text('$count cams', style: mono(color: Midnight.muted, size: 10)),
        ]),
      ),
    );
    return Draggable<CameraBatch>(
      data: CameraBatch(cameras),
      feedback: _dragChip('$loc · ${cameras.length} live'),
      onDragEnd: (d) {
        if (!d.wasAccepted) dropCamerasOnLiteWindows(cameras);
      },
      child: row,
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.name,
    required this.expanded,
    required this.onTap,
    required this.cameras,
  });
  final String name;
  final bool expanded;
  final VoidCallback onTap;
  final List<Camera> cameras;
  @override
  Widget build(BuildContext context) {
    final row = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 2, 4),
        child: Row(children: [
          Icon(expanded ? Icons.expand_more : Icons.chevron_right, size: 16, color: Midnight.muted),
          const SizedBox(width: 4),
          Icon(expanded ? Icons.folder_open : Icons.folder, size: 16, color: Midnight.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ]),
      ),
    );
    return Draggable<CameraBatch>(
      data: CameraBatch(cameras),
      feedback: _dragChip('$name · ${cameras.length} live'),
      onDragEnd: (d) {
        if (!d.wasAccepted) dropCamerasOnLiteWindows(cameras);
      },
      child: row,
    );
  }
}

Widget _dragChip(String label) {
  return Material(
    color: Colors.transparent,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: Midnight.cardHigh, borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
  );
}

class _CamRow extends StatelessWidget {
  const _CamRow({required this.cam, required this.selected});
  final Camera cam;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Draggable<CameraBatch>(
      data: CameraBatch(cam.isOff ? const [] : [cam]),
      feedback: _dragChip(cam.isOff ? '${cam.name} · offline' : cam.name),
      onDragEnd: (d) {
        if (!d.wasAccepted) dropCamerasOnLiteWindows(cam.isOff ? const [] : [cam]);
      },
      child: InkWell(
        onTap: cam.isOff ? null : () => context.read<AppState>().dropCamera(-1, cam),
        hoverColor: Midnight.hoverFill,
        splashColor: Midnight.primary.withValues(alpha: 0.18),
        child: Container(
          margin: const EdgeInsets.only(left: 18, bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? Midnight.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: selected ? Border.all(color: Midnight.primary.withValues(alpha: 0.45)) : null,
          ),
          child: Row(children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: cam.isOff ? Midnight.error : Midnight.green,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text('${cam.id}', style: mono(size: 11, color: selected ? Midnight.onPrimaryContainer : Midnight.primary)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cam.name,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: TextStyle(fontSize: 13, color: selected ? Midnight.onPrimaryContainer : Midnight.text),
                  ),
                  if (cameraDisplayIp(cam).isNotEmpty)
                    Text(
                      cameraDisplayIp(cam),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: mono(
                        size: 10,
                        color: selected ? Midnight.onPrimaryContainer.withValues(alpha: 0.78) : Midnight.muted,
                      ),
                    ),
                ],
              ),
            ),
            if (cam.isPtz) ...[
              const SizedBox(width: 6),
              Text('PTZ', style: mono(color: selected ? Midnight.onPrimaryContainer : Midnight.primary, size: 11)),
            ],
            if (cam.isOff) ...[
              const SizedBox(width: 6),
              Text('OFF', style: mono(color: Midnight.error, size: 11)),
            ],
          ]),
        ),
      ),
    );
  }
}

class _PtzPill extends StatelessWidget {
  const _PtzPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Midnight.primaryContainer,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        'PTZ',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Midnight.onPrimaryContainer,
        ),
      ),
    );
  }
}

class _Ghost extends StatelessWidget {
  const _Ghost({this.icon, required this.label, required this.onTap});
  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Midnight.card,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        hoverColor: Midnight.hoverFill,
        splashColor: Midnight.primary.withValues(alpha: 0.2),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Midnight.line),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) Icon(icon, size: 14, color: Midnight.text),
              if (icon != null && label.trim().isNotEmpty) const SizedBox(width: 4),
              if (label.trim().isNotEmpty)
                Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Midnight.text)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _MonitorHeader extends StatelessWidget {
  const _MonitorHeader();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: Midnight.line),
                color: Midnight.card,
              ),
              child: Text('${s.liveCount} Live · ${s.vodCount} Playback',
                  style: mono(color: Midnight.muted, size: 11)),
            ),
            const SizedBox(width: 6),
            _Ghost(icon: Icons.playlist_play, label: 'Playback all', onTap: () => s.playWallRecording()),
            const SizedBox(width: 4),
            _Ghost(icon: Icons.videocam, label: 'Live all', onTap: s.resumeAllLive),
            const SizedBox(width: 4),
            _Ghost(
              icon: s.defaultStream == 'sub' ? Icons.hd_outlined : Icons.hd,
              label: s.streamSourceLabel,
              onTap: s.cycleStreamSource,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _Chip(
                        child: Row(children: [
                          InkWell(
                            onTap: () => s.setWallPage(s.wallPage - 1),
                            child: Icon(Icons.chevron_left, size: 16, color: s.wallPage > 1 ? Midnight.text : Midnight.muted),
                          ),
                          Text('${s.wallPage} / ${s.wallPages}', style: mono(size: 11)),
                          InkWell(
                            onTap: () => s.setWallPage(s.wallPage + 1),
                            child: Icon(Icons.chevron_right, size: 16, color: s.wallPage < s.wallPages ? Midnight.text : Midnight.muted),
                          ),
                        ]),
                      ),
                      const SizedBox(width: 6),
                      _Ghost(
                        icon: Icons.grid_view,
                        label: s.layoutLabel,
                        onTap: () => openLayoutDialog(context),
                      ),
                      const SizedBox(width: 6),
                      _Ghost(icon: Icons.filter_none, label: 'New lite window', onTap: s.openLiteWindow),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          backgroundColor: Midnight.primary,
                          foregroundColor: Midnight.onPrimary,
                        ),
                        onPressed: () => s.saveLocalView('View ${s.localViews.length + 1}'),
                        icon: const Icon(Icons.bookmark_add, size: 16),
                        label: const Text('Save View'),
                      ),
                      const SizedBox(width: 6),
                      _Ghost(
                        icon: Icons.control_camera,
                        label: 'PTZ Controls',
                        onTap: () => s.togglePtz(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

}

class _WallGrid extends StatelessWidget {
  const _WallGrid();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cells = s.wallCells;
    final cols = s.layoutCols.clamp(1, 10);
    final rows = s.layoutRows.clamp(1, 10);
    final wallSize = s.wallSize;
    final gap = wallSize > 36 ? 1.0 : wallSize > 16 ? 2.0 : 4.0;
    final compact = wallSize >= 25 || cols >= 5 || rows >= 5;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellW = constraints.maxWidth / cols;
        final cellH = constraints.maxHeight / rows;
        return Stack(
          children: [
            for (var i = 0; i < cells.length; i++)
              Positioned(
                left: cells[i].col * cellW + gap,
                top: cells[i].row * cellH + gap,
                width: (cells[i].colSpan * cellW - gap * 2).clamp(8.0, constraints.maxWidth),
                height: (cells[i].rowSpan * cellH - gap * 2).clamp(8.0, constraints.maxHeight),
                child: _Pane(
                  index: i,
                  compact: compact,
                  tile: i < s.tiles.length ? s.tiles[i] : TileSlot(aspect: s.wallAspect),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Pane extends StatefulWidget {
  const _Pane({required this.index, required this.tile, this.compact = false});
  final int index;
  final TileSlot tile;
  final bool compact;

  @override
  State<_Pane> createState() => _PaneState();
}

class _PaneState extends State<_Pane> {
  String _resolution = '';
  String _protocol = '';
  bool _hover = false;

  int get index => widget.index;
  TileSlot get tile => widget.tile;
  bool get compact => widget.compact;

  Color _streamLevelDot(String level) {
    switch (level) {
      case 'L2':
        return Midnight.green;
      case 'L1':
        return Midnight.tokens.info;
      default:
        return Midnight.warning;
    }
  }

  @override
  void didUpdateWidget(covariant _Pane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tile.camera?.playerKey != tile.camera?.playerKey ||
        oldWidget.tile.source != tile.source ||
        oldWidget.tile.liveGen != tile.liveGen ||
        oldWidget.tile.mode != tile.mode) {
      _resolution = '';
      _protocol = '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    return DragTarget<Object>(
      onAcceptWithDetails: (d) {
        final data = d.data;
        if (data is CameraBatch) s.dropBatch(index, data.cameras);
        if (data is int) s.swapTiles(data, index);
      },
      builder: (_, cand, __) {
        final hover = cand.isNotEmpty;
        if (tile.empty) {
          return Container(
            decoration: BoxDecoration(
              color: Midnight.tile,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: hover ? Midnight.primary : Midnight.line, style: BorderStyle.solid),
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        backgroundColor: Midnight.card,
                        child: Icon(Icons.videocam_outlined, color: Midnight.muted),
                      ),
                      const SizedBox(height: 8),
                      const Text('Drop camera here', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(
                        'Assign from the camera tree for Live or Playback',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Midnight.muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        final vod = tile.mode == 'vod';
        final cam = tile.camera!;
        return MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: CascadeMenuAnchor(
          items: _tileMenuItems(),
          onSelect: _onTileMenu,
          builder: (context, controller, child) {
            return Draggable<int>(
              data: index,
              feedback: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: 160,
                  child: Text(tile.camera?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              child: GestureDetector(
                onTap: () {
                  s.selectedTile = index;
                  s.bump();
                },
                onDoubleTap: () {
                  s.selectedTile = index;
                  s.focusedTile = index;
                  s.bump();
                },
                onSecondaryTapDown: (d) {
                  s.selectedTile = index;
                  s.bump();
                  if (controller.isOpen) controller.close();
                  controller.open(position: d.globalPosition);
                },
                child: child,
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Midnight.tile,
                border: Border.all(color: s.selectedTile == index ? Midnight.primary : Midnight.line),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (tile.camera!.isOff)
                    Center(
                      child: Text('Offline', style: TextStyle(color: Midnight.muted, fontWeight: FontWeight.w600)),
                    )
                  else if (s.clientFor(tile.camera) == null)
                    ColoredBox(color: Midnight.tile)
                  else if (vod && tile.vodOk == false)
                    _VodStatusCard(tile: tile)
                  else if (!vod && tile.notPlaying)
                    _QualityStatusCard(
                      title: 'Not playing',
                      action: 'Retry',
                      onAction: () => s.retryTileQuality(index),
                    )
                  else
                    LivePlayer(
                      key: ValueKey('${tile.camera!.playerKey}-${tile.source}-$vod-${tile.vodStart}-${tile.vodEnd}-${tile.liveGen}-${tile.aspect}'),
                      camera: tile.camera!,
                      stream: tile.source,
                      client: s.clientFor(tile.camera)!,
                      vod: vod,
                      vodStart: tile.vodStart,
                      vodEnd: tile.vodEnd,
                      aspect: tile.aspect,
                      rtspTimeout: Duration(milliseconds: s.rtspFallbackMs),
                      constrained: s.isPlaybackConstrained,
                      debugEnabled: s.streamDebugger,
                      debugNetMbps: () => s.netMbps,
                      debugLiveTiles: () => s.liveWallCount,
                      allowAutoQualitySwitch: !vod && s.cameraStreamOverride[cam.id] == null,
                      onQualityFailed: vod ? null : () => s.onTileQualityFailed(index),
                      onQualityHealthy: vod ? null : () => s.onTileQualityHealthy(index),
                      onDebug: (level, message, health, kind) {
                        final live = tile.camera;
                        if (live == null) return;
                        s.logStreamDebug(
                          playerKey: live.playerKey,
                          cameraName: live.name,
                          level: level,
                          message: message,
                          includeHealth: health,
                          kind: kind,
                        );
                      },
                      compactOverlay: compact,
                      showMetaBadges: false,
                      rate: vod ? s.playbackRate : 1,
                      onStreamMeta: (res, proto) {
                        if (!mounted) return;
                        if (res == _resolution && proto == _protocol) return;
                        setState(() {
                          _resolution = res;
                          _protocol = proto;
                        });
                      },
                    ),
                  if (!vod &&
                      tile.qualityFailed &&
                      s.cameraStreamOverride[tile.camera!.id] != null)
                    _QualityTryOverlay(
                      other: otherLiveQuality(tile.source),
                      onTry: () => s.tryOtherPinnedQuality(index),
                    ),
                  if (vod && !compact && (_hover || s.selectedTile == index))
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 48,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: VideoTransportBar(
                          playerKey: tile.camera!.playerKey,
                          playing: s.timelinePlaying,
                          onPlayPause: s.toggleTimelinePlay,
                          onSkip: (sec) => s.seekTileTimeline(index, (s.playheadForTile(index) + sec / 86400).clamp(0.0, 1.0)),
                          rate: s.playbackRate,
                          onRate: s.setPlaybackRate,
                          onSnapshot: () => s.snapshotTile(index),
                          onFill: () => s.setTileAspect(index, tile.aspect == 'fill' ? '16:9' : 'fill'),
                          onFullscreen: () {
                            s.selectedTile = index;
                            s.focusedTile = index;
                            s.bump();
                          },
                          compact: true,
                          filled: tile.aspect == 'fill',
                          clock: formatDayClock(s.playbackDay, s.playheadForTile(index)),
                        ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 8,
                    right: tile.camera!.isPtz ? 52 : 8,
                    top: 8,
                    child: Row(children: [
                      FeedPill(
                        label: tile.instant ? 'INSTANT' : (vod ? 'RECORDING' : 'LIVE'),
                        background: vod ? Midnight.secondaryContainer : Midnight.successContainer,
                        foreground: vod ? Midnight.onSecondaryContainer : Midnight.onSuccessContainer,
                        compact: compact,
                        leading: vod
                            ? Icon(Icons.history, size: compact ? 10 : 12, color: Midnight.onSecondaryContainer)
                            : Container(
                                width: compact ? 5 : 6,
                                height: compact ? 5 : 6,
                                decoration: BoxDecoration(color: Midnight.green, shape: BoxShape.circle),
                              ),
                      ),
                      if (!vod) ...[
                        const SizedBox(width: 4),
                        HoverTip(
                          message: streamChoiceTooltip(
                            reason: tile.qualityReason,
                            preferred: s.defaultStream,
                            active: tile.source,
                          ),
                          child: FeedPill(
                            label: tile.source == 'sub' ? 'SUB' : 'MAIN',
                            background: Midnight.tertiaryContainer,
                            foreground: Midnight.onTertiaryContainer,
                            compact: compact,
                          ),
                        ),
                      ],
                      if (_resolution.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        FeedPill(
                          label: _resolution,
                          background: Midnight.infoContainer,
                          foreground: Midnight.onInfoContainer,
                          compact: compact,
                          leading: Container(
                            width: compact ? 5 : 6,
                            height: compact ? 5 : 6,
                            decoration: BoxDecoration(
                              color: _streamLevelDot(_resolution),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                      if (_protocol.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        FeedPill(
                          label: _protocol,
                          background: Midnight.tertiaryContainer,
                          foreground: Midnight.onTertiaryContainer,
                          compact: compact,
                        ),
                      ],
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tile.camera!.siteName.isEmpty
                              ? tile.camera!.name
                              : '${tile.camera!.siteName} · ${tile.camera!.name}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: compact ? 11 : 13,
                            shadows: const [Shadow(blurRadius: 8)],
                          ),
                        ),
                      ),
                    ]),
                  ),
                  if (tile.camera!.isPtz)
                    const Positioned(
                      right: 8,
                      top: 8,
                      child: _PtzPill(),
                    ),
                  if (!compact)
                    Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        _hud(
                          tile.source == 'sub' ? Icons.hd_outlined : Icons.hd,
                          onTap: () => s.setTileStream(index, tile.source == 'sub' ? 'main' : 'sub'),
                          tip: streamChoiceTooltip(
                            reason: tile.qualityReason,
                            preferred: s.defaultStream,
                            active: tile.source,
                          ),
                        ),
                        if (vod || tile.instant)
                          _hud(Icons.videocam, onTap: () => s.resumeLive(index), tip: 'Back to live'),
                        if (!vod)
                          _hud(Icons.replay, onTap: () => s.instantPlayback(index), tip: 'Instant (live, up to 1 min)'),
                        _hud(Icons.photo_camera, onTap: () => s.snapshotTile(index), tip: 'Snapshot'),
                        _hud(Icons.bookmark_add, onTap: s.addBookmark, tip: 'Bookmark ±5s'),
                        _hud(Icons.play_circle, onTap: () => s.playServerRecording(index), tip: 'This camera · recording'),
                        _hud(Icons.playlist_play, onTap: () => s.playWallRecording(), tip: 'All cameras · sync recording'),
                        _hud(Icons.aspect_ratio, onTap: () => s.cycleAspect(index), tip: 'Aspect ${tile.aspect}'),
                        if (tile.camera!.isPtz)
                          _hud(Icons.control_camera, onTap: () => s.togglePtz(tile: index), tip: 'PTZ'),
                        _hud(Icons.open_in_full, onTap: () {
                            s.selectedTile = index;
                            s.focusedTile = index;
                            s.bump();
                          }, tip: 'Full screen'),
                        if (s.streamDebugger)
                          _hud(
                            Icons.bug_report,
                            onTap: () => showStreamDebugDialog(
                              context,
                              playerKey: tile.camera!.playerKey,
                              cameraName: tile.camera!.name,
                            ),
                            tip: 'Stream debugger',
                          ),
                        _hud(Icons.close, onTap: () => s.removeFeed(index), tip: 'Remove feed'),
                      ]),
                    ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ),
        );
      },
    );
  }

  List<CascadeItem> _tileMenuItems() {
    final s = context.read<AppState>();
    return [
      CascadeItem(
        label: 'Grid & Streams',
        icon: Icons.grid_view,
        children: [
          CascadeItem(
            label: 'Use default (${s.defaultStream == 'sub' ? 'Sub' : 'Main'})',
            value: 'auto',
            checked: s.cameraStreamOverride[tile.camera?.id] == null,
          ),
          const CascadeItem.separator(),
          CascadeItem(
            label: 'Streams',
            icon: Icons.hd_outlined,
            children: [
              CascadeItem(
                label: 'Main',
                value: 'main',
                checked: s.cameraStreamOverride[tile.camera?.id] == 'main',
              ),
              CascadeItem(
                label: 'Sub',
                value: 'sub',
                checked: s.cameraStreamOverride[tile.camera?.id] == 'sub',
              ),
            ],
          ),
        ],
      ),
      CascadeItem(
        label: 'Playback',
        icon: Icons.play_circle_outline,
        children: [
          const CascadeItem(label: 'Instant Playback', value: 'instant', icon: Icons.replay),
          const CascadeItem(label: 'Back to Live', value: 'live', icon: Icons.videocam_outlined),
          const CascadeItem.separator(),
          CascadeItem(
            label: '24-Hour Recording Playback',
            icon: Icons.history,
            children: const [
              CascadeItem(label: 'This Camera', value: 'record'),
              CascadeItem(label: 'All Cameras (Synchronized)', value: 'recordAll'),
            ],
          ),
        ],
      ),
      const CascadeItem(
        label: 'Capture & Bookmarks',
        icon: Icons.photo_camera_outlined,
        children: [
          CascadeItem(label: 'Snapshot', value: 'snap', icon: Icons.photo_camera),
          CascadeItem(label: 'Bookmark ±5s', value: 'book', icon: Icons.bookmark_add_outlined),
        ],
      ),
      CascadeItem(
        label: 'Aspect Ratio',
        icon: Icons.aspect_ratio,
        children: [
          for (final a in AppState.aspectCycle)
            CascadeItem(label: a, value: 'asp:$a', checked: tile.aspect == a),
        ],
      ),
      const CascadeItem(
        label: 'Feed Controls',
        icon: Icons.tune,
        children: [
          CascadeItem(label: 'Remove Feed', value: 'remove', icon: Icons.close, danger: true),
        ],
      ),
    ];
  }

  void _onTileMenu(String choice) {
    final s = context.read<AppState>();
    if (choice == 'auto') s.followGridStream(index);
    if (choice == 'main' || choice == 'sub') s.setTileStream(index, choice);
    if (choice == 'instant') s.instantPlayback(index);
    if (choice == 'live') s.resumeLive(index);
    if (choice == 'record') s.playServerRecording(index);
    if (choice == 'recordAll') s.playWallRecording();
    if (choice == 'snap') s.snapshotTile(index);
    if (choice == 'book') s.addBookmark();
    if (choice.startsWith('asp:')) s.setTileAspect(index, choice.substring(4));
    if (choice == 'remove') s.removeFeed(index);
  }

  Widget _hud(IconData i, {VoidCallback? onTap, String? tip}) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: HoverTip(
        message: tip ?? '',
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: compact ? 22 : 28,
            height: compact ? 22 : 28,
            decoration: BoxDecoration(
              color: Midnight.chrome.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Midnight.line),
            ),
            child: Icon(i, size: compact ? 12 : 14),
          ),
        ),
      ),
    );
  }
}

class _TileFullscreen extends StatelessWidget {
  const _TileFullscreen();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final i = s.focusedTile ?? 0;
    final tile = i < s.tiles.length ? s.tiles[i] : TileSlot();
    final cam = tile.camera;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          s.focusedTile = null;
          s.bump();
        },
      },
      child: Focus(
        autofocus: true,
        child: GestureDetector(
          onDoubleTap: () {
            s.focusedTile = null;
            s.bump();
          },
          child: ColoredBox(
          color: Midnight.tile,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cam == null)
                const Center(child: Text('No camera'))
              else if (s.clientFor(cam) != null && tile.mode != 'vod' && tile.notPlaying)
                _QualityStatusCard(
                  title: 'Not playing',
                  action: 'Retry',
                  onAction: () => s.retryTileQuality(i),
                )
              else if (s.clientFor(cam) != null)
                LivePlayer(
                  key: ValueKey('fs-${cam.playerKey}-${tile.source}-${tile.mode}-${tile.vodStart}-${tile.aspect}-${tile.liveGen}'),
                  camera: cam,
                  stream: tile.source,
                  client: s.clientFor(cam)!,
                  vod: tile.mode == 'vod',
                  vodStart: tile.vodStart,
                  vodEnd: tile.vodEnd,
                  aspect: tile.aspect,
                  rate: tile.mode == 'vod' ? s.playbackRate : 1,
                  rtspTimeout: Duration(milliseconds: s.rtspFallbackMs),
                  constrained: s.isPlaybackConstrained,
                  debugEnabled: s.streamDebugger,
                  debugNetMbps: () => s.netMbps,
                  debugLiveTiles: () => s.liveWallCount,
                  allowAutoQualitySwitch: tile.mode != 'vod' && s.cameraStreamOverride[cam.id] == null,
                  onQualityFailed: tile.mode == 'vod' ? null : () => s.onTileQualityFailed(i),
                  onQualityHealthy: tile.mode == 'vod' ? null : () => s.onTileQualityHealthy(i),
                  onDebug: (level, message, health, kind) => s.logStreamDebug(
                    playerKey: cam.playerKey,
                    cameraName: cam.name,
                    level: level,
                    message: message,
                    includeHealth: health,
                    kind: kind,
                  ),
                ),
              if (cam != null &&
                  tile.mode != 'vod' &&
                  tile.qualityFailed &&
                  s.cameraStreamOverride[cam.id] != null)
                _QualityTryOverlay(
                  other: otherLiveQuality(tile.source),
                  onTry: () => s.tryOtherPinnedQuality(i),
                ),
              Positioned(
                left: 16,
                right: 16,
                top: 12,
                child: Row(
                  children: [
                    if (cam != null)
                      Expanded(
                        child: Text(
                          cam.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                      )
                    else
                      const Spacer(),
                    if (cam != null && cam.isPtz) ...[
                      const _PtzPill(),
                      const SizedBox(width: 8),
                    ],
                    if (s.streamDebugger && cam != null)
                      HoverTip(
                        message: 'Stream debugger',
                        child: IconButton(
                          onPressed: () => showStreamDebugDialog(
                            context,
                            playerKey: cam.playerKey,
                            cameraName: cam.name,
                          ),
                          icon: const Icon(Icons.bug_report),
                        ),
                      ),
                    HoverTip(
                      message: 'Exit full screen (Esc)',
                      child: IconButton(
                        onPressed: () {
                          s.focusedTile = null;
                          s.bump();
                        },
                        icon: const Icon(Icons.close_fullscreen),
                      ),
                    ),
                  ],
                ),
              ),
              if (cam != null && cam.isPtz)
                const Positioned(
                  right: 24,
                  bottom: 24,
                  child: PtzOverlay(),
                ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _QualityStatusCard extends StatelessWidget {
  const _QualityStatusCard({required this.title, required this.action, required this.onAction});
  final String title;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Midnight.tile,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: TextStyle(color: Midnight.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            FilledButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      ),
    );
  }
}

class _QualityTryOverlay extends StatelessWidget {
  const _QualityTryOverlay({required this.other, required this.onTry});
  final String other;
  final VoidCallback onTry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Midnight.tile.withValues(alpha: 0.55),
      child: Center(
        child: FilledButton(
          onPressed: onTry,
          child: Text(other == 'sub' ? 'Try Sub' : 'Try Main'),
        ),
      ),
    );
  }
}

class _VodStatusCard extends StatelessWidget {
  const _VodStatusCard({required this.tile});
  final TileSlot tile;

  @override
  Widget build(BuildContext context) {
    final checking = tile.vodOk == null;
    return ColoredBox(
      color: Midnight.tile,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Card(
            color: Midnight.card,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(checking ? Icons.hourglass_top : Icons.videocam_off, color: Midnight.warning),
                  const SizedBox(height: 8),
                  Text(
                    checking ? 'Looking up recording' : 'Recording not available',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tile.vodReason.isEmpty
                        ? 'Other cameras on this wall may still have recording for this day.'
                        : tile.vodReason,
                    style: TextStyle(color: Midnight.muted, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineDock extends StatelessWidget {
  const _TimelineDock();

  static const _nameW = 88.0;
  static const _rowH = 26.0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final idxs = s.wallVodIndexes;
    final head = s.playbackSync ? s.timelineT : s.playheadForTile(s.selectedTile);
    final clock = Duration(milliseconds: (head.clamp(0, 1) * 86400 * 1000).round());
    final hh = clock.inHours.toString().padLeft(2, '0');
    final mm = (clock.inMinutes % 60).toString().padLeft(2, '0');
    final ss = (clock.inSeconds % 60).toString().padLeft(2, '0');
    const iconBtn = ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
      minimumSize: WidgetStatePropertyAll(Size(32, 32)),
      maximumSize: WidgetStatePropertyAll(Size(36, 36)),
    );
    return Material(
      color: Midnight.side,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              HoverTip(
                message: 'Back 10s',
                child: IconButton(
                  style: iconBtn,
                  onPressed: () {
                    final t = (head - 10 / 86400).clamp(0.0, 1.0);
                    if (s.playbackSync) {
                      s.seekTimeline(t);
                    } else {
                      s.seekTileTimeline(s.selectedTile, t);
                    }
                  },
                  icon: const Icon(Icons.replay_10, size: 18),
                ),
              ),
              HoverTip(
                message: s.playbackSync
                    ? (s.timelinePlaying ? 'Pause all' : 'Play all')
                    : (s.timelinePlaying ? 'Pause selected' : 'Play selected'),
                child: IconButton(
                  style: iconBtn,
                  onPressed: s.toggleTimelinePlay,
                  icon: Icon(s.timelinePlaying ? Icons.pause : Icons.play_arrow, size: 20),
                ),
              ),
              HoverTip(
                message: 'Forward 10s',
                child: IconButton(
                  style: iconBtn,
                  onPressed: () {
                    final t = (head + 10 / 86400).clamp(0.0, 1.0);
                    if (s.playbackSync) {
                      s.seekTimeline(t);
                    } else {
                      s.seekTileTimeline(s.selectedTile, t);
                    }
                  },
                  icon: const Icon(Icons.forward_10, size: 18),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () async {
                  final d = await showRecordingDayPicker(
                    context: context,
                    selected: s.playbackDay,
                    recordedDays: s.recordingDays,
                  );
                  if (d == null || !context.mounted) return;
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(hour: clock.inHours, minute: clock.inMinutes % 60),
                  );
                  final at = DateTime(d.year, d.month, d.day, t?.hour ?? clock.inHours, t?.minute ?? clock.inMinutes % 60);
                  await s.applyPlaybackDateTime(at);
                },
                icon: const Icon(Icons.event, size: 16),
                label: Text('${formatRecordingDay(s.playbackDay)}  $hh:$mm:$ss', style: mono(size: 12)),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                selected: s.playbackSync,
                label: const Text('Sync'),
                onSelected: (_) => s.togglePlaybackSync(),
              ),
              const SizedBox(width: 6),
              PlaybackSpeedMenu(rate: s.playbackRate, onSelected: s.setPlaybackRate),
              const Spacer(),
              Text('${idxs.length}/$maxWallVodCameras · 14 min recording', style: mono(size: 11)),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: s.resumeAllLive,
                child: const Text('Live'),
              ),
            ]),
            if (idxs.isEmpty)
              _rulerStack(
                s: s,
                cam: s.selectedCamera,
                playhead: s.timelineT,
                slider: true,
                onChanged: s.setTimelineClock,
                onChangeEnd: s.seekTimeline,
              )
            else if (s.playbackSync)
              Stack(
                children: [
                  Column(
                    children: [
                      for (final i in idxs) _camRow(s, i, slider: false),
                    ],
                  ),
                  Positioned(
                    left: _nameW,
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: _transparentSlider(
                      value: s.timelineT,
                      onChanged: s.setTimelineClock,
                      onChangeEnd: s.seekTimeline,
                    ),
                  ),
                ],
              )
            else
              Column(
                children: [
                  for (final i in idxs) _camRow(s, i, slider: true),
                ],
              ),
            Padding(
              padding: const EdgeInsets.only(left: _nameW),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final h in ['00:00', '04:00', '08:00', '12:00', '16:00', '20:00', '24:00'])
                    Text(h, style: mono(size: 9)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _camRow(AppState s, int i, {required bool slider}) {
    final tile = s.tiles[i];
    final cam = tile.camera;
    final t = s.playheadForTile(i);
    return SizedBox(
      height: _rowH,
      child: Row(
        children: [
          SizedBox(
            width: _nameW,
            child: Text(
              cam?.name ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mono(
                size: 10,
                weight: i == s.selectedTile ? FontWeight.w700 : FontWeight.w500,
                color: i == s.selectedTile ? Midnight.text : Midnight.muted,
              ),
            ),
          ),
          Expanded(
            child: _rulerStack(
              s: s,
              cam: cam,
              playhead: t,
              slider: slider,
              onChanged: (v) => s.setTileTimelineClock(i, v),
              onChangeEnd: (v) => s.seekTileTimeline(i, v),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rulerStack({
    required AppState s,
    required Camera? cam,
    required double playhead,
    required bool slider,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return SeekHover(
      day: s.playbackDay,
      child: SizedBox(
      height: _rowH,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: RecordingRulerPainter(
                blocks: cam == null ? s.playbackBlocks : s.wallBlocksFor(cam),
                playhead: playhead,
                heat: cam == null ? s.playbackMotionHeat : s.wallHeatFor(cam),
                motions: const [],
                bookmarks: const [],
                range: null,
                dayStart: dateOnly(s.playbackDay).millisecondsSinceEpoch ~/ 1000,
                bar: Midnight.infoContainer,
                motion: Midnight.warning,
                bookmark: Midnight.primary,
                play: Midnight.warning,
                rangeFill: Midnight.primary.withValues(alpha: 0.22),
                track: Midnight.cardHigh,
                compact: true,
              ),
            ),
          ),
          if (slider)
            _transparentSlider(value: playhead, onChanged: onChanged, onChangeEnd: onChangeEnd),
        ],
      ),
    ),
    );
  }

  Widget _transparentSlider({
    required double value,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return SliderTheme(
      data: SliderThemeData(
        trackHeight: 0.01,
        activeTrackColor: Colors.transparent,
        inactiveTrackColor: Colors.transparent,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayColor: Midnight.primary.withValues(alpha: 0.12),
      ),
      child: Slider(
        padding: EdgeInsets.zero,
        value: value.clamp(0, 1),
        onChanged: onChanged,
        onChangeEnd: onChangeEnd,
      ),
    );
  }
}
