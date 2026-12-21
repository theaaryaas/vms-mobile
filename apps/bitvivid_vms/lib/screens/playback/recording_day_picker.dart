import 'package:material_ui/material_ui.dart';

import '../../playback/playback_logic.dart';
import '../../theme.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _weekdays = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];

Future<DateTime?> showRecordingDayPicker({
  required BuildContext context,
  required DateTime selected,
  required Iterable<DateTime> recordedDays,
  DateTime? firstDate,
  DateTime? lastDate,
}) {
  final first = dateOnly(firstDate ?? recordingPickerFirstDate());
  final last = dateOnly(lastDate ?? recordingPickerLastDate());
  var initial = dateOnly(selected);
  if (initial.isBefore(first)) initial = first;
  if (initial.isAfter(last)) initial = last;
  return showDialog<DateTime>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Midnight.card,
      child: SizedBox(
        width: 292,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: _RecordingDayCalendar(
            selected: initial,
            firstDate: first,
            lastDate: last,
            recordedDays: recordedDays,
          ),
        ),
      ),
    ),
  );
}

class RecordingDayField extends StatelessWidget {
  const RecordingDayField({
    super.key,
    required this.day,
    required this.recordedDays,
    required this.onPicked,
    this.enabled = true,
    this.label = 'Recording Day',
  });

  final DateTime day;
  final Iterable<DateTime> recordedDays;
  final ValueChanged<DateTime> onPicked;
  final bool enabled;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 156,
      child: InkWell(
        onTap: !enabled
            ? null
            : () async {
                final picked = await showRecordingDayPicker(
                  context: context,
                  selected: day,
                  recordedDays: recordedDays,
                );
                if (picked == null) return;
                onPicked(picked);
              },
        borderRadius: BorderRadius.circular(8),
        child: InputDecorator(
          decoration: InputDecoration(
            isDense: true,
            labelText: label,
            suffixIcon: Icon(Icons.calendar_today_outlined, size: 16, color: Midnight.muted),
            suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 28),
            contentPadding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: Text(formatRecordingDay(day), style: mono(size: 12, color: Midnight.text)),
        ),
      ),
    );
  }
}

class _RecordingDayCalendar extends StatefulWidget {
  const _RecordingDayCalendar({
    required this.selected,
    required this.firstDate,
    required this.lastDate,
    required this.recordedDays,
  });

  final DateTime selected;
  final DateTime firstDate;
  final DateTime lastDate;
  final Iterable<DateTime> recordedDays;

  @override
  State<_RecordingDayCalendar> createState() => _RecordingDayCalendarState();
}

class _RecordingDayCalendarState extends State<_RecordingDayCalendar> {
  late DateTime _month;
  late Set<String> _keys;

  @override
  void initState() {
    super.initState();
    _month = DateTime(widget.selected.year, widget.selected.month);
    _keys = recordingDayKeys(widget.recordedDays);
  }

  @override
  void didUpdateWidget(covariant _RecordingDayCalendar old) {
    super.didUpdateWidget(old);
    if (old.recordedDays != widget.recordedDays) {
      _keys = recordingDayKeys(widget.recordedDays);
    }
  }

  bool _inRange(DateTime d) {
    final day = dateOnly(d);
    return !day.isBefore(widget.firstDate) && !day.isAfter(widget.lastDate);
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_month.year, _month.month + delta);
    final firstMonth = DateTime(widget.firstDate.year, widget.firstDate.month);
    final lastMonth = DateTime(widget.lastDate.year, widget.lastDate.month);
    if (next.isBefore(firstMonth) || next.isAfter(lastMonth)) return;
    setState(() => _month = next);
  }

  @override
  Widget build(BuildContext context) {
    final first = DateTime(_month.year, _month.month, 1);
    final gridStart = first.subtract(Duration(days: first.weekday % 7));
    final canPrev = DateTime(_month.year, _month.month).isAfter(DateTime(widget.firstDate.year, widget.firstDate.month));
    final canNext = DateTime(_month.year, _month.month).isBefore(DateTime(widget.lastDate.year, widget.lastDate.month));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous month',
              visualDensity: VisualDensity.compact,
              onPressed: canPrev ? () => _shiftMonth(-1) : null,
              icon: const Icon(Icons.chevron_left, size: 20),
            ),
            Expanded(
              child: Text(
                '${_monthNames[_month.month - 1]}  ${_month.year}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              visualDensity: VisualDensity.compact,
              onPressed: canNext ? () => _shiftMonth(1) : null,
              icon: const Icon(Icons.chevron_right, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final w in _weekdays)
              Expanded(
                child: Text(w, textAlign: TextAlign.center, style: mono(size: 10, weight: FontWeight.w700)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var row = 0; row < 6; row++)
          Row(
            children: [
              for (var col = 0; col < 7; col++)
                Expanded(child: _cell(gridStart.add(Duration(days: row * 7 + col)))),
            ],
          ),
      ],
    );
  }

  Widget _cell(DateTime raw) {
    final day = dateOnly(raw);
    final inMonth = day.month == _month.month;
    final selected = sameCalendarDay(day, widget.selected);
    final recorded = _keys.contains('${day.year}-${day.month}-${day.day}');
    final enabled = _inRange(day);
    final fg = selected
        ? Midnight.onPrimary
        : !inMonth || !enabled
            ? Midnight.muted.withValues(alpha: 0.45)
            : Midnight.text;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: InkWell(
        onTap: !enabled ? null : () => Navigator.of(context).pop(day),
        customBorder: const CircleBorder(),
        child: SizedBox(
          height: 36,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? Midnight.primary : null,
                ),
                child: Text(
                  '${day.day}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ),
              SizedBox(
                height: 6,
                child: recorded
                    ? Center(
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(color: Midnight.error, shape: BoxShape.circle),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
