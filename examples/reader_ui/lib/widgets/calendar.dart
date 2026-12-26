import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'controls.dart';
import 'line_icon.dart';
import 'theme.dart';

DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);

/// A Monday-first date picker. Supply intensity to use it as a heat map.
class AnxCalendar extends StatefulWidget {
  AnxCalendar({
    super.key,
    required this.value,
    required this.firstDate,
    required this.lastDate,
    required this.weekdays,
    required this.previousLabel,
    required this.nextLabel,
    required this.onChanged,
    this.intensity,
    this.dayLabel,
    this.rangeStart,
    this.rangeEnd,
  }) : assert(weekdays.length == 7),
       assert(
         !_date(value).isBefore(_date(firstDate)) &&
             !_date(value).isAfter(_date(lastDate)),
       );
  final DateTime value, firstDate, lastDate;
  final DateTime? rangeStart, rangeEnd;
  final List<String> weekdays;
  final String previousLabel, nextLabel;
  final ValueChanged<DateTime> onChanged;
  final double Function(DateTime)? intensity;
  final String Function(DateTime)? dayLabel;
  @override
  State<AnxCalendar> createState() => _CalendarState();
}

class _CalendarState extends State<AnxCalendar> {
  DateTime monthOf(DateTime d) => DateTime(d.year, d.month);
  late DateTime month = monthOf(widget.value);

  @override
  void didUpdateWidget(AnxCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_date(oldWidget.value) != _date(widget.value) ||
        month.isBefore(monthOf(widget.firstDate)) ||
        month.isAfter(monthOf(widget.lastDate))) {
      month = monthOf(widget.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final heading = DateFormat.yMMMM(locale).format(month);
    final format = DateFormat.yMMMd(locale);
    final days = DateTime(month.year, month.month + 1, 0).day;
    final offset = month.weekday - 1;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    Widget arrow(bool next) {
      final target = DateTime(month.year, month.month + (next ? 1 : -1));
      final enabled =
          !target.isBefore(monthOf(widget.firstDate)) &&
          !target.isAfter(monthOf(widget.lastDate));
      return AnxPress(
        label: next ? widget.nextLabel : widget.previousLabel,
        onTap: enabled ? () => setState(() => month = target) : null,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnxLineIcon(
              next != rtl ? AnxGlyph.right : AnxGlyph.left,
              size: 18,
              color: enabled ? s.text : s.track,
            ),
          ),
        ),
      );
    }

    final start = widget.rangeStart == null ? null : _date(widget.rangeStart!);
    final end = widget.rangeEnd == null ? null : _date(widget.rangeEnd!);
    Widget day(int number) {
      if (number < 1 || number > days) return const SizedBox.shrink();
      final date = DateTime(month.year, month.month, number);
      final enabled =
          !date.isBefore(_date(widget.firstDate)) &&
          !date.isAfter(_date(widget.lastDate));
      final selected = start == null
          ? date == _date(widget.value)
          : date == start || date == end;
      final inside =
          start != null &&
          end != null &&
          date.isAfter(start) &&
          date.isBefore(end);
      final level = enabled
          ? widget.intensity?.call(date).clamp(0.0, 1.0) ?? 0.0
          : 0.0;
      final color = inside
          ? s.tint(.16)
          : s.ink
          ? s.panel
          : s.tint(level * (s.dark ? .37 : .28));
      final band =
          !s.ink &&
          start != null &&
          end != null &&
          start != end &&
          (inside || selected);
      final radius = s.corners(11, scale: .6).topLeft;
      final cell = Padding(
        padding: band
            ? const EdgeInsets.symmetric(vertical: 1.5)
            : const EdgeInsets.all(1.5),
        child: AnxPress(
          label: widget.dayLabel?.call(date) ?? format.format(date),
          selected: selected || inside,
          onTap: enabled ? () => widget.onChanged(date) : null,
          child: AnxTween(
            selected ? 1 : 0,
            (t) => Container(
              alignment: Alignment.center,
              height: 38,
              decoration: BoxDecoration(
                color: Color.lerp(color, s.accent, t),
                borderRadius: inside && band
                    ? BorderRadiusDirectional.horizontal(
                        start: date.weekday == 1 || number == 1
                            ? radius
                            : Radius.zero,
                        end: date.weekday == 7 || number == days
                            ? radius
                            : Radius.zero,
                      )
                    : s.corners(11, scale: .6),
                border: s.ink && (inside || level > 0)
                    ? Border.all(color: s.text, width: level > .5 ? 2 : 1)
                    : null,
              ),
              child: Text(
                '$number',
                style: type(
                  13,
                  weight: selected || level > .5 ? 700 : 500,
                  color: Color.lerp(
                    enabled ? s.text : s.secondary.withValues(alpha: .42),
                    s.onAccent,
                    t,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      if (!band || !selected) return cell;
      final joinsNext = date == start && date.weekday != 7 && number != days;
      final joinsPrevious = date == end && date.weekday != 1 && number != 1;
      if (!joinsNext && !joinsPrevious) return cell;
      return Stack(
        children: [
          Positioned.fill(
            top: 1.5,
            bottom: 1.5,
            child: FractionallySizedBox(
              alignment: joinsNext
                  ? AlignmentDirectional.centerEnd
                  : AlignmentDirectional.centerStart,
              widthFactor: .5,
              child: ColoredBox(color: s.tint(.16)),
            ),
          ),
          cell,
        ],
      );
    }

    return Column(
      children: [
        Row(
          children: [
            arrow(false),
            Expanded(
              child: Center(
                child: AnxSwap(
                  value: month,
                  child: Text(
                    heading,
                    style: type(16, weight: 680, color: s.text),
                  ),
                ),
              ),
            ),
            arrow(true),
          ],
        ),
        Row(
          children: [
            for (final d in widget.weekdays)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(d, style: type(12, color: s.secondary)),
                    ),
                  ),
                ),
              ),
          ],
        ),
        for (var week = 0; week < (offset + days) / 7; week++)
          Row(
            children: [
              for (var i = 1; i <= 7; i++)
                Expanded(child: day(week * 7 + i - offset)),
            ],
          ),
      ],
    );
  }
}

/// A week per column, with the most recent week at the trailing edge.
/// Calendar arithmetic uses civil days to avoid daylight-saving offsets.
class AnxHeatmap extends StatelessWidget {
  const AnxHeatmap({
    super.key,
    required this.value,
    required this.firstDate,
    required this.lastDate,
    required this.intensity,
    required this.dayLabel,
    required this.onChanged,
  });
  final DateTime value, firstDate, lastDate;
  final double Function(DateTime) intensity;
  final String Function(DateTime) dayLabel;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final first = _date(firstDate);
    final last = _date(lastDate);
    assert(!last.isBefore(first));
    DateTime monday(DateTime d) =>
        DateTime.utc(d.year, d.month, d.day - d.weekday + 1);
    final start = monday(last);
    final weeks = start.difference(monday(first)).inDays ~/ 7 + 1;
    final format = DateFormat.MMM(Localizations.localeOf(context).languageCode);
    Widget tile(DateTime day) {
      if (day.isBefore(first) || day.isAfter(last)) {
        return const SizedBox(height: 26);
      }
      final level = intensity(day).clamp(0.0, 1.0);
      final selected = day == _date(value);
      final tone = s.ink ? (level * 3).round() / 3 : level;
      return AnxPress(
        label: dayLabel(day),
        selected: selected,
        onTap: () => onChanged(day),
        child: Container(
          height: 26,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: s.corners(8),
            border: selected ? Border.all(color: s.text, width: 2) : null,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color.lerp(s.ink ? s.panel : s.wash, s.accent, tone),
              border: s.ink ? Border.all(color: s.text) : null,
              borderRadius: s.corners(5),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 210,
      child: ListView.builder(
        primary: false,
        scrollDirection: Axis.horizontal,
        reverse: true,
        itemCount: weeks,
        itemExtent: 26,
        itemBuilder: (context, index) {
          final date = DateTime(start.year, start.month, start.day - index * 7);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 28,
                child: date.day <= 7
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          format.format(date),
                          style: type(12, color: s.secondary),
                        ),
                      )
                    : null,
              ),
              for (var d = 0; d < 7; d++)
                tile(DateTime(date.year, date.month, date.day + d)),
            ],
          );
        },
      ),
    );
  }
}
