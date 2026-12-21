import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

const kReportFieldHeight = 36.0;
const kReportRadius = 8.0;
const kTablePageSize = 25;
const kTablePageSizes = [10, 25, 50, 100];

int tablePageCount(int total, int pageSize) {
  if (total <= 0 || pageSize <= 0) return 1;
  return ((total + pageSize - 1) ~/ pageSize).clamp(1, 99999);
}

int clampTablePage(int page, int total, int pageSize) => page.clamp(1, tablePageCount(total, pageSize));

List<T> tablePageSlice<T>(List<T> items, int page, int pageSize) {
  if (items.isEmpty || pageSize <= 0) return <T>[];
  final p = clampTablePage(page, items.length, pageSize);
  final start = (p - 1) * pageSize;
  if (start >= items.length) return <T>[];
  final end = (start + pageSize).clamp(0, items.length);
  return items.sublist(start, end);
}

String reportYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String reportWhen(String raw) {
  if (raw.trim().isEmpty) return '—';
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  final l = d.toLocal();
  return '${reportYmd(l)} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

class ReportFieldLabel extends StatelessWidget {
  const ReportFieldLabel(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Midnight.muted)),
    );
  }
}

class ReportCheck extends StatelessWidget {
  const ReportCheck({super.key, required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: on ? Midnight.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: on ? Midnight.primary : Midnight.line),
      ),
      child: on ? Icon(Icons.check, size: 12, color: Midnight.onPrimary) : null,
    );
  }
}

InputDecoration reportSearchDecoration(String hint) {
  return InputDecoration(
    isDense: true,
    hintText: hint,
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
  );
}

class ReportDropButton extends StatelessWidget {
  const ReportDropButton({
    super.key,
    required this.text,
    required this.open,
    this.enabled = true,
    this.leading,
  });

  final String text;
  final bool open;
  final bool enabled;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: kReportFieldHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Midnight.lowest,
        borderRadius: BorderRadius.circular(kReportRadius),
        border: Border.all(color: open ? Midnight.primary : Midnight.line),
      ),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: enabled ? Midnight.text : Midnight.muted,
              ),
            ),
          ),
          Icon(
            open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
            size: 18,
            color: Midnight.muted,
          ),
        ],
      ),
    );
  }
}

class ReportMenuPanel extends StatelessWidget {
  const ReportMenuPanel({super.key, required this.width, required this.child});
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: SizedBox(
        width: width,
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
          child: ClipRRect(borderRadius: BorderRadius.circular(12), child: child),
        ),
      ),
    );
  }
}

class ReportOverlayField extends StatefulWidget {
  const ReportOverlayField({
    super.key,
    required this.button,
    required this.menuBuilder,
    this.enabled = true,
    this.menuAbove = false,
  });

  final Widget Function(bool open) button;
  final Widget Function(BuildContext context, VoidCallback close, double width) menuBuilder;
  final bool enabled;
  final bool menuAbove;

  @override
  State<ReportOverlayField> createState() => _ReportOverlayFieldState();
}

class _ReportOverlayFieldState extends State<ReportOverlayField> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();

  bool get open => _portal.isShowing;

  void close() {
    if (_portal.isShowing) _portal.hide();
    if (mounted) setState(() {});
  }

  void _toggle() {
    if (!widget.enabled) return;
    if (_portal.isShowing) {
      close();
      return;
    }
    _portal.show();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (ctx) {
          final box = context.findRenderObject() as RenderBox?;
          final width = (box?.size.width ?? 280).clamp(80.0, 520.0);
          final above = widget.menuAbove;
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: close,
                  child: const SizedBox.expand(),
                ),
              ),
              CompositedTransformFollower(
                link: _link,
                showWhenUnlinked: false,
                targetAnchor: above ? Alignment.topLeft : Alignment.bottomLeft,
                followerAnchor: above ? Alignment.bottomLeft : Alignment.topLeft,
                offset: Offset(0, above ? -6 : 6),
                child: CallbackShortcuts(
                  bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
                  child: FocusScope(
                    child: ReportMenuPanel(
                      width: width,
                      child: widget.menuBuilder(ctx, close, width),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.enabled ? _toggle : null,
            borderRadius: BorderRadius.circular(kReportRadius),
            child: widget.button(open),
          ),
        ),
      ),
    );
  }
}

class ReportSingleSelect<T> extends StatefulWidget {
  const ReportSingleSelect({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.name,
    required this.onChanged,
    this.enabled = true,
    this.searchable = false,
    this.hint = 'Select',
    this.menuAbove = false,
  });

  final String label;
  final T? value;
  final List<T> items;
  final String Function(T) name;
  final ValueChanged<T> onChanged;
  final bool enabled;
  final bool searchable;
  final String hint;
  final bool menuAbove;

  @override
  State<ReportSingleSelect<T>> createState() => _ReportSingleSelectState<T>();
}

class _ReportSingleSelectState<T> extends State<ReportSingleSelect<T>> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.value == null ? widget.hint : widget.name(widget.value as T);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReportFieldLabel(widget.label),
        ReportOverlayField(
          enabled: widget.enabled,
          menuAbove: widget.menuAbove,
          button: (open) => ReportDropButton(text: label, open: open, enabled: widget.enabled),
          menuBuilder: (ctx, close, width) {
            final q = _search.text.trim().toLowerCase();
            final items = [
              for (final v in widget.items)
                if (!widget.searchable || q.isEmpty || widget.name(v).toLowerCase().contains(q)) v,
            ];
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.searchable)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                    child: SizedBox(
                      height: 32,
                      child: TextField(
                        controller: _search,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 13),
                        decoration: reportSearchDecoration('Search'),
                      ),
                    ),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                          child: Text('No matches', style: TextStyle(color: Midnight.muted, fontSize: 12)),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          itemCount: items.length,
                          itemBuilder: (context, i) {
                            final v = items[i];
                            final selected = widget.value == v;
                            return InkWell(
                              onTap: () {
                                widget.onChanged(v);
                                _search.clear();
                                close();
                              },
                              child: Container(
                                height: 36,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                color: selected ? Midnight.primaryContainer : null,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  widget.name(v),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                    color: selected ? Midnight.onPrimaryContainer : Midnight.text,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class ReportMultiSelect<T> extends StatefulWidget {
  const ReportMultiSelect({
    super.key,
    required this.label,
    required this.values,
    required this.items,
    required this.name,
    required this.onChanged,
    this.enabled = true,
    this.searchable = true,
    this.hint = 'Select',
    this.allLabel = 'All',
    this.leading,
    this.extraHeader,
  });

  final String label;
  final Set<T> values;
  final List<T> items;
  final String Function(T) name;
  final ValueChanged<Set<T>> onChanged;
  final bool enabled;
  final bool searchable;
  final String hint;
  final String allLabel;
  final Widget? leading;
  final Widget? extraHeader;

  @override
  State<ReportMultiSelect<T>> createState() => _ReportMultiSelectState<T>();
}

class _ReportMultiSelectState<T> extends State<ReportMultiSelect<T>> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _closedText {
    if (widget.items.isEmpty) return widget.hint;
    if (widget.values.isEmpty) return widget.hint;
    if (widget.values.length == widget.items.length) return widget.allLabel;
    if (widget.values.length == 1) {
      final v = widget.values.first;
      return widget.name(v);
    }
    return '${widget.values.length} selected';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReportFieldLabel(widget.label),
        ReportOverlayField(
          enabled: widget.enabled,
          button: (open) => ReportDropButton(text: _closedText, open: open, enabled: widget.enabled, leading: widget.leading),
          menuBuilder: (ctx, close, width) {
            final q = _search.text.trim().toLowerCase();
            final items = [
              for (final v in widget.items)
                if (q.isEmpty || widget.name(v).toLowerCase().contains(q)) v,
            ];
            final allOn = widget.items.isNotEmpty && widget.values.length == widget.items.length;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.searchable)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                    child: SizedBox(
                      height: 32,
                      child: TextField(
                        controller: _search,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 13),
                        decoration: reportSearchDecoration('Search'),
                      ),
                    ),
                  ),
                if (widget.extraHeader != null) widget.extraHeader!,
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                          child: Text('No matches', style: TextStyle(color: Midnight.muted, fontSize: 12)),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          itemCount: items.length,
                          itemBuilder: (context, i) {
                            final v = items[i];
                            final on = widget.values.contains(v);
                            return InkWell(
                              onTap: () {
                                final next = {...widget.values};
                                if (on) {
                                  next.remove(v);
                                } else {
                                  next.add(v);
                                }
                                widget.onChanged(next);
                                setState(() {});
                              },
                              child: SizedBox(
                                height: 36,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  child: Row(
                                    children: [
                                      ReportCheck(on: on),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          widget.name(v),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                Divider(height: 1, color: Midnight.line),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: widget.items.isEmpty
                            ? null
                            : () {
                                widget.onChanged({...widget.items});
                                setState(() {});
                              },
                        child: Text(allOn ? 'All selected' : 'Select all'),
                      ),
                      TextButton(
                        onPressed: widget.values.isEmpty
                            ? null
                            : () {
                                widget.onChanged({});
                                setState(() {});
                              },
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class ReportDateField extends StatelessWidget {
  const ReportDateField({super.key, required this.label, required this.value, required this.onPick, this.enabled = true});

  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onPick;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReportFieldLabel(label),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: !enabled
                ? null
                : () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: value,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) onPick(picked);
                  },
            borderRadius: BorderRadius.circular(kReportRadius),
            child: Container(
              height: kReportFieldHeight,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Midnight.lowest,
                borderRadius: BorderRadius.circular(kReportRadius),
                border: Border.all(color: Midnight.line),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(reportYmd(value), style: const TextStyle(fontSize: 13))),
                  Icon(Icons.calendar_today_outlined, size: 16, color: Midnight.muted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class ReportTableShell extends StatelessWidget {
  const ReportTableShell({super.key, required this.header, required this.rows, this.expand = false, this.emptyLabel});

  final Widget header;
  final List<Widget> rows;
  final bool expand;
  final String? emptyLabel;

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
        child: Text(
          emptyLabel ?? 'No records for this selection.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Midnight.muted, fontSize: 13),
        ),
      ),
    );
  }

  Widget _body() {
    if (rows.isEmpty) return _empty();
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++)
          ColoredBox(
            color: i.isOdd ? Midnight.lowest.withValues(alpha: Midnight.dark ? 0.35 : 0.45) : Colors.transparent,
            child: rows[i],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Midnight.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Midnight.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(color: Midnight.cardHigh, child: header),
          if (expand)
            Expanded(
              child: rows.isEmpty
                  ? _empty()
                  : ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: rows.length,
                      itemBuilder: (context, i) => ColoredBox(
                        color: i.isOdd ? Midnight.lowest.withValues(alpha: Midnight.dark ? 0.35 : 0.45) : Colors.transparent,
                        child: rows[i],
                      ),
                    ),
            )
          else
            _body(),
        ],
      ),
    );
  }
}

class ReportTableHeader extends StatelessWidget {
  const ReportTableHeader({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Midnight.line))),
      child: Row(children: children),
    );
  }
}

class ReportHeaderCell extends StatelessWidget {
  const ReportHeaderCell(
    this.label, {
    super.key,
    this.flex = 1,
    this.width,
    this.onSort,
    this.sortAsc,
  });

  final String label;
  final int flex;
  final double? width;
  final VoidCallback? onSort;
  final bool? sortAsc;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      children: [
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ),
        if (onSort != null && sortAsc != null) ...[
          const SizedBox(width: 2),
          Icon(
            sortAsc! ? Icons.arrow_upward : Icons.arrow_downward,
            size: 12,
            color: Midnight.primary,
          ),
        ],
      ],
    );
    final body = onSort == null
        ? child
        : InkWell(
            onTap: onSort,
            child: child,
          );
    if (width != null) return SizedBox(width: width, child: body);
    return Expanded(flex: flex, child: body);
  }
}

class ReportCell extends StatelessWidget {
  const ReportCell(this.text, {super.key, this.flex = 1, this.width, this.color, this.weight});
  final String text;
  final int flex;
  final double? width;
  final Color? color;
  final FontWeight? weight;

  @override
  Widget build(BuildContext context) {
    final child = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12, color: color ?? Midnight.text, fontWeight: weight),
    );
    if (width != null) return SizedBox(width: width, child: child);
    return Expanded(flex: flex, child: child);
  }
}

List<int?> reportPageItems(int page, int pages) {
  if (pages <= 7) return [for (var i = 1; i <= pages; i++) i];
  final items = <int?>{1, pages, page, page - 1, page + 1};
  final sorted = items.where((e) => e != null && e >= 1 && e <= pages).cast<int>().toList()..sort();
  final out = <int?>[];
  var prev = 0;
  for (final n in sorted) {
    if (prev != 0 && n - prev > 1) out.add(null);
    out.add(n);
    prev = n;
  }
  return out;
}

class ReportPager extends StatelessWidget {
  const ReportPager({
    super.key,
    required this.page,
    required this.pages,
    required this.total,
    required this.from,
    required this.to,
    required this.unit,
    required this.onPage,
    this.pageSize,
    this.pageSizes,
    this.onPageSize,
  });

  final int page;
  final int pages;
  final int total;
  final int from;
  final int to;
  final String unit;
  final ValueChanged<int> onPage;
  final int? pageSize;
  final List<int>? pageSizes;
  final ValueChanged<int>? onPageSize;

  @override
  Widget build(BuildContext context) {
    final safePages = pages < 1 ? 1 : pages;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
      child: Row(
        children: [
          Text(
            total == 0 ? 'Showing 0 $unit' : 'Showing $from–$to of $total $unit',
            style: TextStyle(color: Midnight.muted, fontSize: 12),
          ),
          const Spacer(),
          if (pageSize != null && pageSizes != null && onPageSize != null) ...[
            Text('Rows per page', style: TextStyle(color: Midnight.muted, fontSize: 12)),
            const SizedBox(width: 8),
            SizedBox(
              width: 88,
              child: ReportSingleSelect<int>(
                label: '',
                value: pageSize,
                items: pageSizes!,
                name: (v) => '$v',
                onChanged: onPageSize!,
                menuAbove: true,
              ),
            ),
            const SizedBox(width: 12),
          ],
          _PageBtn(icon: Icons.chevron_left, enabled: page > 1, onTap: () => onPage(page - 1)),
          const SizedBox(width: 4),
          for (final item in reportPageItems(page, safePages))
            if (item == null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('…', style: TextStyle(color: Midnight.muted, fontSize: 12)),
              )
            else
              _PageNum(n: item, current: item == page, onTap: () => onPage(item)),
          const SizedBox(width: 4),
          _PageBtn(icon: Icons.chevron_right, enabled: page < safePages, onTap: () => onPage(page + 1)),
        ],
      ),
    );
  }
}

class _PageBtn extends StatelessWidget {
  const _PageBtn({required this.icon, required this.enabled, required this.onTap});
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 28,
        height: 28,
        child: Icon(icon, size: 18, color: enabled ? Midnight.text : Midnight.muted),
      ),
    );
  }
}

class _PageNum extends StatelessWidget {
  const _PageNum({required this.n, required this.current, required this.onTap});
  final int n;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: current ? Midnight.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: current ? Midnight.primary : Colors.transparent),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$n',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: current ? Midnight.onPrimaryContainer : Midnight.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
