import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/site_store.dart';
import '../state/app_state.dart';
import '../theme.dart';

class SiteWallPicker extends StatefulWidget {
  const SiteWallPicker({super.key});

  @override
  State<SiteWallPicker> createState() => _SiteWallPickerState();
}

class _SiteWallPickerState extends State<SiteWallPicker> {
  static const _panelWidth = 300.0;
  static const _rowHeight = 40.0;
  static const _maxVisible = 4;

  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _close() {
    _search.clear();
    _searchFocus.unfocus();
    if (_portal.isShowing) _portal.hide();
    if (mounted) setState(() {});
  }

  void _toggle() {
    if (_portal.isShowing) {
      _close();
      return;
    }
    _portal.show();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  List<SavedSite> _filtered(AppState s) {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final site in s.savedSites)
        if (q.isEmpty ||
            site.name.toLowerCase().contains(q) ||
            site.api.toLowerCase().contains(q) ||
            site.user.toLowerCase().contains(q))
          site,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (ctx) => _overlay(s),
        child: Tooltip(
          message: 'Sites on this wall',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _toggle,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: Midnight.green, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(
                        s.siteLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Icon(
                      _portal.isShowing ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      size: 18,
                      color: Midnight.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlay(AppState s) {
    final sites = _filtered(s);
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _close,
            child: const SizedBox.expand(),
          ),
        ),
        CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomLeft,
          followerAnchor: Alignment.topLeft,
          offset: const Offset(0, 6),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _close,
            },
            child: FocusScope(
              child: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: _panelWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Midnight.card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Midnight.line),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: Midnight.dark ? 0.28 : 0.12),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                            child: SizedBox(
                              height: 32,
                              child: TextField(
                                controller: _search,
                                focusNode: _searchFocus,
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(fontSize: 13),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: 'Search sites',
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
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxHeight: _rowHeight * _maxVisible + (_maxVisible - 1),
                            ),
                            child: sites.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                                    child: Text(
                                      'No matching sites',
                                      style: TextStyle(color: Midnight.muted, fontSize: 12),
                                    ),
                                  )
                                : ListView.separated(
                                    shrinkWrap: true,
                                    padding: EdgeInsets.zero,
                                    itemCount: sites.length,
                                    separatorBuilder: (_, __) => Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      child: Divider(height: 1, color: Midnight.line),
                                    ),
                                    itemBuilder: (context, i) => SizedBox(
                                      height: _rowHeight,
                                      child: _SiteRow(site: sites[i]),
                                    ),
                                  ),
                          ),
                          Divider(height: 1, color: Midnight.line),
                          InkWell(
                            onTap: () {
                              _close();
                              s.setPage(AppState.pageSites);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              child: Row(
                                children: [
                                  Icon(Icons.domain_add_outlined, size: 16, color: Midnight.muted),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Manage sites',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Midnight.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SiteRow extends StatelessWidget {
  const _SiteRow({required this.site});
  final SavedSite site;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final onWall = s.isWallSite(site.id);
    final ok = s.siteStatusOk(site);
    final label = s.siteStatusLabel(site);
    return Material(
      color: onWall ? Midnight.primaryContainer : Colors.transparent,
      child: InkWell(
        onTap: () => s.toggleWallSite(site.id),
        hoverColor: Midnight.hoverFill,
        splashColor: Midnight.primary.withValues(alpha: 0.18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              _Check(on: onWall),
              const SizedBox(width: 8),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: ok ? Midnight.green : Midnight.error,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  site.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: onWall ? Midnight.onPrimaryContainer : Midnight.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: ok ? Midnight.successContainer : Midnight.errorContainer,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: ok ? Midnight.onSuccessContainer : Midnight.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: on ? Midnight.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: on ? Midnight.primary : Midnight.line),
      ),
      child: on
          ? Icon(Icons.check, size: 12, color: Midnight.onPrimary)
          : null,
    );
  }
}
