import 'package:flutter/material.dart' show TimeOfDay, DateTimeRange;
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'calendar.dart';
import 'controls.dart';
import 'fields.dart';
import 'line_icon.dart';
import 'popover.dart';
import 'theme.dart';

class AnxTimePicker extends StatelessWidget {
  const AnxTimePicker({
    super.key,
    required this.value,
    required this.onChanged,
    required this.hourLabel,
    required this.minuteLabel,
    required this.decrease,
    required this.increase,
  });
  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;
  final String hourLabel, minuteLabel, decrease, increase;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    Widget part(String label, int number, ValueChanged<int> step) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: type(13, color: s.secondary)),
        const SizedBox(height: 6),
        AnxStepper(
          value: number.toString().padLeft(2, '0'),
          decrease: '$decrease $label',
          increase: '$increase $label',
          onDecrease: () => step(-1),
          onIncrease: () => step(1),
        ),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.spaceEvenly,
      runSpacing: 12,
      spacing: 4,
      children: [
        part(
          hourLabel,
          value.hour,
          (d) => onChanged(value.replacing(hour: (value.hour + d) % 24)),
        ),
        part(
          minuteLabel,
          value.minute,
          (d) => onChanged(value.replacing(minute: (value.minute + d) % 60)),
        ),
      ],
    );
  }
}

class AnxDateRangePicker extends StatefulWidget {
  const AnxDateRangePicker({
    super.key,
    required this.value,
    required this.firstDate,
    required this.lastDate,
    required this.weekdays,
    required this.previousLabel,
    required this.nextLabel,
    required this.endHint,
    required this.onChanged,
  });
  final DateTimeRange value;
  final DateTime firstDate, lastDate;
  final List<String> weekdays;
  final String previousLabel, nextLabel, endHint;
  final ValueChanged<DateTimeRange> onChanged;
  @override
  State<AnxDateRangePicker> createState() => _DateRangeState();
}

class _DateRangeState extends State<AnxDateRangePicker> {
  DateTime? anchor;
  DateTime? lastTap;
  @override
  void didUpdateWidget(AnxDateRangePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value ||
        oldWidget.firstDate != widget.firstDate ||
        oldWidget.lastDate != widget.lastDate) {
      anchor = null;
      if (widget.value.start != lastTap && widget.value.end != lastTap) {
        lastTap = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final format = DateFormat.yMMMd(
      Localizations.localeOf(context).languageCode,
    );
    final start = anchor ?? widget.value.start;
    final end = anchor == null ? widget.value.end : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            '${format.format(start)}  –  ${end == null ? widget.endHint : format.format(end)}',
            style: type(14, color: s.accent, weight: 600),
          ),
        ),
        const SizedBox(height: 8),
        AnxCalendar(
          value: anchor ?? lastTap ?? widget.value.end,
          firstDate: widget.firstDate,
          lastDate: widget.lastDate,
          rangeStart: start,
          rangeEnd: end,
          weekdays: widget.weekdays,
          previousLabel: widget.previousLabel,
          nextLabel: widget.nextLabel,
          onChanged: (date) {
            final first = anchor;
            setState(() {
              lastTap = date;
              anchor = first == null ? date : null;
            });
            if (first != null) {
              widget.onChanged(
                date.isBefore(first)
                    ? DateTimeRange(start: date, end: first)
                    : DateTimeRange(start: first, end: date),
              );
            }
          },
        ),
      ],
    );
  }
}

class AnxMultiSelect<T extends Object> extends StatelessWidget {
  const AnxMultiSelect({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.searchHint,
    required this.noResults,
    required this.clearLabel,
    required this.closeLabel,
    required this.onChanged,
  });
  final Map<T, String> options;
  final Set<T> selected;
  final String label, searchHint, noResults, clearLabel, closeLabel;
  final ValueChanged<Set<T>> onChanged;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final summary = selected
        .map((k) => options[k])
        .whereType<String>()
        .join(' · ');
    return AnxPopover(
      label: label,
      dismissLabel: closeLabel,
      width: 340,
      anchorBuilder: (context, open) => AnxPress(
        label: '$label $summary',
        onTap: open,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            border: Border.all(color: s.line),
            color: s.panel,
            borderRadius: s.corners(16),
          ),
          child: Row(
            children: [
              AnxLineIcon(AnxGlyph.tag, size: 19, color: s.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  summary.isEmpty ? label : summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: type(14, color: s.text),
                ),
              ),
              const SizedBox(width: 6),
              AnxLineIcon(AnxGlyph.down, size: 16, color: s.secondary),
            ],
          ),
        ),
      ),
      contentBuilder: (context, close) =>
          _FilterChoices<T>(source: this, close: close),
    );
  }
}

class _FilterChoices<T extends Object> extends StatefulWidget {
  const _FilterChoices({required this.source, required this.close});
  final AnxMultiSelect<T> source;
  final VoidCallback close;
  @override
  State<_FilterChoices<T>> createState() => _FilterChoicesState<T>();
}

class _FilterChoicesState<T extends Object> extends State<_FilterChoices<T>> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final source = widget.source;
    final results = source.options.entries.where(
      (e) => e.value.toLowerCase().contains(query.trim().toLowerCase()),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: AnxSearchField(
                query: query,
                hint: source.searchHint,
                clearLabel: source.clearLabel,
                onChanged: (v) => setState(() => query = v),
              ),
            ),
            AnxButton(
              label: source.closeLabel,
              glyph: AnxGlyph.check,
              style: AnxButtonStyle.icon,
              onTap: widget.close,
            ),
          ],
        ),
        if (results.isEmpty)
          Padding(
            padding: const EdgeInsets.all(18),
            child: Text(source.noResults, style: type(14, color: s.secondary)),
          ),
        for (final option in results)
          AnxChoiceRow(
            label: option.value,
            selected: source.selected.contains(option.key),
            onTap: () {
              final next = source.selected.toSet();
              if (!next.add(option.key)) next.remove(option.key);
              source.onChanged(next);
            },
          ),
        AnxButton(
          label: source.clearLabel,
          style: AnxButtonStyle.secondary,
          onTap: source.selected.isEmpty ? null : () => source.onChanged(<T>{}),
        ),
      ],
    );
  }
}
