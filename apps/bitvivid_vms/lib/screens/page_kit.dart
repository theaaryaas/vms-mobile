import 'package:material_ui/material_ui.dart';

import '../theme.dart';

const kPageCardRadius = 12.0;
const kPageControlRadius = 8.0;
const kPageControlHeight = 38.0;
const kDetailsWidth = 360.0;
const kStackDetailsAt = 1180.0;

String pad2(int n) => n.toString().padLeft(2, '0');

DateTime? parseWhen(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  return DateTime.tryParse(t)?.toLocal();
}

String formatFriendlyWhen(String raw, {DateTime? now, bool seconds = false}) {
  final d = parseWhen(raw);
  if (d == null) return raw.trim().isEmpty ? '—' : raw.trim();
  return formatFriendlyDateTime(d, now: now, seconds: seconds);
}

String formatFriendlyDateTime(DateTime d, {DateTime? now, bool seconds = false}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  final clock = seconds ? '${pad2(d.hour)}:${pad2(d.minute)}:${pad2(d.second)}' : '${pad2(d.hour)}:${pad2(d.minute)}';
  if (day == today) return 'Today, $clock';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday, $clock';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[(d.month - 1).clamp(0, 11)]} ${d.year} $clock';
}

String dayLabel(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  if (day == today) return 'Today';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
  return '${pad2(d.day)}/${pad2(d.month)}/${d.year}';
}

String clockHms(DateTime d) => '${pad2(d.hour)}:${pad2(d.minute)}:${pad2(d.second)}';

String formatBytes(int n) {
  if (n < 1024) return '$n B';
  if (n < 1024 * 1024) {
    final kb = n / 1024;
    return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
  }
  if (n < 1024 * 1024 * 1024) return '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(n / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

double todayElapsedFraction([DateTime? now]) {
  final n = now ?? DateTime.now();
  return ((n.hour * 3600) + (n.minute * 60) + n.second) / 86400;
}

class TodayStatusBar extends StatelessWidget {
  const TodayStatusBar({super.key, required this.online, this.now});
  final bool online;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final elapsed = todayElapsedFraction(now).clamp(0.02, 0.98);
    final remain = 1 - elapsed;
    return SizedBox(
      height: 22,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Row(
          children: [
            Expanded(
              flex: (elapsed * 1000).round().clamp(1, 999),
              child: ColoredBox(color: online ? Midnight.green : Midnight.error),
            ),
            Expanded(
              flex: (remain * 1000).round().clamp(1, 999),
              child: const CustomPaint(painter: _StripePainter(), child: ColoredBox(color: Colors.transparent)),
            ),
          ],
        ),
      ),
    );
  }
}

class _StripePainter extends CustomPainter {
  const _StripePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Midnight.cardHigh);
    final paint = Paint()
      ..color = Midnight.line
      ..strokeWidth = 1.5;
    const step = 6.0;
    for (var x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

enum BadgeTone { success, error, warning, accent, muted, critical }

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, this.tone = BadgeTone.accent});
  final String label;
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    late final Color fg;
    late final Color bg;
    switch (tone) {
      case BadgeTone.success:
        fg = Midnight.green;
        bg = Midnight.successContainer;
      case BadgeTone.error:
        fg = Midnight.error;
        bg = Midnight.errorContainer;
      case BadgeTone.warning:
        fg = Midnight.warning;
        bg = Midnight.tertiaryContainer;
      case BadgeTone.critical:
        fg = Midnight.error;
        bg = Midnight.errorContainer;
      case BadgeTone.muted:
        fg = Midnight.muted;
        bg = Midnight.cardHigh;
      case BadgeTone.accent:
        fg = Midnight.primary;
        bg = Midnight.primaryContainer;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

class IconActionButton extends StatefulWidget {
  const IconActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.danger = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  State<IconActionButton> createState() => _IconActionButtonState();
}

class _IconActionButtonState extends State<IconActionButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final danger = widget.danger && _hover && enabled;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Tooltip(
        message: widget.tooltip,
        child: Material(
          color: danger
              ? Midnight.errorContainer
              : (_hover && enabled ? Midnight.hoverFill : Colors.transparent),
          borderRadius: BorderRadius.circular(kPageControlRadius),
          child: InkWell(
            onTap: widget.onPressed,
            borderRadius: BorderRadius.circular(kPageControlRadius),
            child: SizedBox(
              width: 34,
              height: 34,
              child: Icon(
                widget.icon,
                size: 18,
                color: !enabled
                    ? Midnight.muted.withValues(alpha: 0.45)
                    : (danger ? Midnight.error : Midnight.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.breadcrumb,
    required this.title,
    this.intro,
    this.trailing,
    this.live = false,
  });

  final String breadcrumb;
  final String title;
  final String? intro;
  final Widget? trailing;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(breadcrumb, style: TextStyle(fontSize: 13, color: Midnight.muted)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
                      ),
                      if (live) ...[
                        const SizedBox(width: 10),
                        const _LivePill(),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (trailing != null) Flexible(child: Align(alignment: Alignment.topRight, child: trailing!)),
          ],
        ),
        if (intro != null) ...[
          const SizedBox(height: 4),
          Text(intro!, style: TextStyle(fontSize: 13, color: Midnight.muted)),
        ],
      ],
    );
  }
}

class _LivePill extends StatefulWidget {
  const _LivePill();

  @override
  State<_LivePill> createState() => _LivePillState();
}

class _LivePillState extends State<_LivePill> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: Midnight.successContainer, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
            child: Container(width: 7, height: 7, decoration: BoxDecoration(color: Midnight.green, shape: BoxShape.circle)),
          ),
          const SizedBox(width: 6),
          Text('Live', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Midnight.green)),
        ],
      ),
    );
  }
}

class KitSegTab {
  const KitSegTab(this.id, this.label, {this.count});
  final String id;
  final String label;
  final int? count;
}

class SegmentedControl extends StatelessWidget {
  const SegmentedControl({super.key, required this.value, required this.tabs, required this.onChanged});
  final String value;
  final List<KitSegTab> tabs;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final t in tabs)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Material(
                color: value == t.id ? Midnight.primaryContainer : Midnight.lowest,
                elevation: value == t.id ? 2 : 0,
                shadowColor: Colors.black26,
                borderRadius: BorderRadius.circular(kPageControlRadius),
                child: InkWell(
                  onTap: () => onChanged(t.id),
                  borderRadius: BorderRadius.circular(kPageControlRadius),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    child: Text(
                      t.count == null ? t.label : '${t.label} ${t.count}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: value == t.id ? Midnight.onPrimaryContainer : Midnight.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SummaryCell {
  const SummaryCell({required this.label, required this.value, this.sub = '', this.valueColor});
  final String label;
  final String value;
  final String sub;
  final Color? valueColor;
}

class SummaryStrip extends StatelessWidget {
  const SummaryStrip({super.key, required this.cells});
  final List<SummaryCell> cells;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Midnight.card,
        borderRadius: BorderRadius.circular(kPageCardRadius),
        border: Border.all(color: Midnight.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < cells.length; i++) ...[
              if (i > 0) VerticalDivider(width: 1, thickness: 1, color: Midnight.line),
              Expanded(child: _cell(cells[i])),
            ],
          ],
        ),
      ),
    );
  }

  Widget _cell(SummaryCell c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(c.label, style: TextStyle(fontSize: 12, color: Midnight.muted)),
          const SizedBox(height: 2),
          Text(c.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(size: 18, weight: FontWeight.w600, color: c.valueColor ?? Midnight.text)),
          if (c.sub.isNotEmpty)
            Text(c.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Midnight.muted)),
        ],
      ),
    );
  }
}

class CameraThumbnail extends StatelessWidget {
  const CameraThumbnail({
    super.key,
    this.width = 112,
    this.offline = false,
    this.live = false,
    this.name = '',
    this.compact = false,
    this.person = false,
  });

  final double width;
  final bool offline;
  final bool live;
  final String name;
  final bool compact;
  final bool person;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: person ? Border.all(color: Midnight.warning, width: 2) : null,
          ),
          child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: Midnight.tile),
              Center(
                child: Icon(
                  person ? Icons.person_outline : Icons.videocam_outlined,
                  color: Midnight.muted.withValues(alpha: 0.7),
                  size: compact ? 18 : 28,
                ),
              ),
              if (name.isNotEmpty)
                Positioned(
                  left: 6,
                  top: 6,
                  child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(size: 13, color: Colors.white)),
                ),
              if (live && !offline)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Row(
                    children: [
                      Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFFFF5A54), shape: BoxShape.circle)),
                      const SizedBox(width: 4),
                      Text('LIVE', style: mono(size: 13, color: Colors.white, weight: FontWeight.w700)),
                    ],
                  ),
                ),
              if (offline)
                ColoredBox(
                  color: Colors.black.withValues(alpha: 0.55),
                  child: Center(
                    child: Text(compact ? 'Off' : 'No signal', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                  ),
                ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class DetailsPanel extends StatelessWidget {
  const DetailsPanel({super.key, required this.child, this.width = kDetailsWidth, this.empty});
  final Widget? child;
  final double width;
  final String? empty;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: Midnight.card,
        borderRadius: BorderRadius.circular(kPageCardRadius),
        border: Border.all(color: Midnight.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: child ??
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                empty ?? 'Select a row to see details.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Midnight.muted),
              ),
            ),
          ),
    );
  }
}

class KitCard extends StatelessWidget {
  const KitCard({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Midnight.card,
        borderRadius: BorderRadius.circular(kPageCardRadius),
        border: Border.all(color: Midnight.line),
      ),
      clipBehavior: Clip.antiAlias,
      padding: padding,
      child: child,
    );
  }
}

void showUndoSnack(BuildContext context, {required String message, VoidCallback? undo, VoidCallback? commit}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger
      .showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(fontSize: 13)),
          action: undo == null ? null : SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      )
      .closed
      .then((reason) {
        if (reason != SnackBarClosedReason.action) commit?.call();
      });
}

void showKitSnack(BuildContext context, String message, {String? actionLabel, VoidCallback? onAction}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message, style: const TextStyle(fontSize: 13)),
      action: actionLabel == null || onAction == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction),
    ),
  );
}
