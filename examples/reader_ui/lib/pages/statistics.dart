import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../anx_ui.dart';
import '../cover.dart';
import '../home_layouts.dart';
import '../l10n/generated/strings.dart';
import '../widgets/theme.dart' show type, AnxTween;
import 'design.dart';

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({required this.openBook, super.key});
  final ValueChanged<int> openBook;
  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  // Fixed sample dates keep the weekly, monthly, yearly and heatmap views in sync.
  static final last = DateTime.utc(2025, 11, 30);
  static final first = DateTime.utc(2024);
  static const recent = [
    22,
    0,
    52,
    44,
    12,
    30,
    61,
    26,
    19,
    0,
    31,
    26,
    54,
    11,
    58,
    49,
    33,
    0,
    37,
    46,
    41,
    71,
    51,
    24,
    47,
    32,
    66,
    43,
    84,
    36,
  ];
  static final history = {
    for (int i = 0; i <= last.difference(first).inDays; i++)
      last.subtract(Duration(days: i)): i < recent.length
          ? recent[recent.length - 1 - i]
          : i % 5 == 1
          ? 0
          : 8 + i * 31 % 70,
  };
  static final lifetime = history.values.reduce((a, b) => a + b);
  static final streak = history.values.takeWhile((v) => v > 0).length;
  int period = 0;
  int? selected;
  DateTime anchor = last;
  final removed = <int>{};

  String date(DateTime d) => d.toIso8601String().substring(0, 10);

  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final d = PageScope.of(context);
    final s = AnxTheme.of(context);
    final monday = anchor.subtract(Duration(days: anchor.weekday - 1));
    final start = switch (period) {
      0 => monday,
      1 => DateTime.utc(anchor.year, anchor.month),
      2 => DateTime.utc(anchor.year),
      _ => first,
    };
    DateTime offset(int step) => switch (period) {
      0 => start.add(Duration(days: 7 * step)),
      1 => DateTime.utc(start.year, start.month + step),
      _ => DateTime.utc(start.year + step),
    };
    final end = period == 3 ? last.add(const Duration(days: 1)) : offset(1);
    final dates = List.generate(
      end.difference(start).inDays,
      (i) => start.add(Duration(days: i)),
    );
    final points = period == 2 ? List.filled(12, 0) : <int>[];
    for (final day in dates) {
      final v = history[day] ?? 0;
      if (period == 2) {
        points[day.month - 1] += v;
      } else {
        points.add(v);
      }
    }
    final total = points.reduce((a, b) => a + b);
    final labels = switch (period) {
      0 => l.weekdays.split(','),
      1 => List.generate(points.length, (i) => '${i + 1}'),
      2 => l.months.split(','),
      _ => dates.map(date).toList(),
    };
    final range = switch (period) {
      0 => '${date(start)} – ${date(dates.last).substring(5)}',
      1 => date(start).substring(0, 7),
      2 => '${start.year}',
      _ => l.allTime,
    };
    final focus =
        selected ??
        (period == 2 && start.year == last.year
            ? last.month - 1
            : points.length - 1);
    final shown = selected == null ? total : points[focus];
    final periods = [l.week, l.month, l.year, l.allPeriods];
    void move(DateTime day) => setState(() {
      anchor = day.isBefore(first)
          ? first
          : day.isAfter(last)
          ? last
          : day;
      selected = null;
    });
    final chart = PagePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          choices(
            periods,
            period,
            (i) => setState(() {
              period = i;
              selected = null;
            }),
          ),
          if (period != 3)
            Row(
              children: [
                PageAction(
                  AnxGlyph.left,
                  l.previous,
                  start.isAfter(first) ? () => move(offset(-1)) : null,
                ),
                Expanded(
                  child: AnxPress(
                    label: l.today,
                    onTap: () => move(last),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          range,
                          style: type(14, color: s.text, weight: 620),
                        ),
                      ),
                    ),
                  ),
                ),
                PageAction(
                  AnxGlyph.right,
                  l.next,
                  end.isAfter(last) ? null : () => move(end),
                ),
              ],
            ),
          const SizedBox(height: 12),
          if (period == 3)
            _Heatmap(
              points: points,
              labels: labels,
              selected: selected,
              select: (i) => setState(() => selected = i),
            )
          else
            _Bars(
              points: points,
              labels: labels,
              selected: focus,
              onSelect: (i) {
                if (selected != i) setState(() => selected = i);
              },
            ),
          const SizedBox(height: 10),
          AnxPress(
            label: range,
            onTap: () => setState(() => selected = null),
            child: Text(
              '${labels[focus]} · ${timeLabel(l, points[focus])}',
              style: type(13, color: s.accent, weight: 660),
            ),
          ),
        ],
      ),
    );

    // The three regions use the same order and width breakpoint as StatisticPage.
    return StatisticsBody(
      margin: d.margin - 6,
      title: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DurationText(lifetime, size: 32),
              Text(
                '${date(first)} ${l.since}',
                style: type(13, color: s.secondary),
              ),
            ],
          ),
        ),
      ),
      dashboard: _Dashboard(
        total: total,
        period: periods[period],
        openBook: widget.openBook,
      ),
      chart: chart,
      dateBooks: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            selected == null
                ? range
                : period == 2
                ? '${start.year} · ${labels[focus]}'
                : date(dates[focus]),
            style: type(20, weight: 720, color: s.text),
          ),
          const SizedBox(height: 12),
          if (shown == 0 || removed.length == 5)
            Text(l.noResults, style: type(15, color: s.secondary)),
          if (shown > 0)
            for (final (i, share) in const [38, 26, 17, 12, 7].indexed)
              if (!removed.contains(i))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Dismissible(
                    key: ValueKey(i),
                    resizeDuration: null,
                    movementDuration: Duration(
                      milliseconds: s.motion ? 185 : 1,
                    ),
                    background: Center(
                      child: AnxLineIcon(AnxGlyph.trash, color: s.accent),
                    ),
                    onDismissed: (_) {
                      setState(() => removed.add(i));
                      AnxToaster.of(context).show(
                        '${l.recordRemoved} · ${bookTitle(l, i)}',
                        icon: AnxGlyph.trash,
                        undo: () => setState(() => removed.remove(i)),
                      );
                    },
                    child: _BookRecord(
                      index: i,
                      share: share,
                      minutes: shown,
                      openBook: () => widget.openBook(i),
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}

class _DurationText extends StatelessWidget {
  const _DurationText(this.minutes, {this.size = 23});
  final int minutes;
  final double size;
  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final digits = type(size, color: s.text, weight: 750, spacing: -.45);
    final unit = type(size * .5, color: s.secondary, weight: 570);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AnxNumber(minutes ~/ 60, style: digits),
          Padding(
            padding: EdgeInsets.only(bottom: size * .12),
            child: Text(' ${l.hour}  ', style: unit),
          ),
          AnxNumber(minutes % 60, style: digits),
          Padding(
            padding: EdgeInsets.only(bottom: size * .12),
            child: Text(' ${l.minute}', style: unit),
          ),
        ],
      ),
    );
  }
}

class _BookRecord extends StatelessWidget {
  const _BookRecord({
    required this.index,
    required this.minutes,
    required this.share,
    required this.openBook,
  });
  final int index, minutes, share;
  final VoidCallback openBook;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    return AnxPress(
      label: bookTitle(l, index),
      onTap: openBook,
      child: PagePanel(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            SizedBox(width: 68, child: BookJacket(index)),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bookTitle(l, index),
                    style: type(17, color: s.text, weight: 700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    bookAuthor(l, index),
                    style: type(12, color: s.secondary),
                    maxLines: 1,
                  ),
                  const SizedBox(height: 9),
                  _DurationText((minutes * share / 100).round(), size: 19),
                  const SizedBox(height: 8),
                  ReadingBar(share / 100),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AnxLineIcon(AnxGlyph.right, color: s.secondary, size: 18),
          ],
        ),
      ),
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({
    required this.total,
    required this.period,
    required this.openBook,
  });
  final int total;
  final String period;
  final ValueChanged<int> openBook;
  @override
  Widget build(BuildContext context) {
    final d = PageScope.of(context);
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    final history = _StatisticsPageState.history;
    final gap = d.gap - 5;
    final large = type(23, color: s.text, weight: 730);
    final small = type(13, color: s.secondary, weight: 560);
    Widget tile(String label, Widget child, {Color? color}) => PagePanel(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: small),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
    Widget metric(String label, int n) => tile(
      label,
      FittedBox(
        fit: BoxFit.scaleDown,
        child: AnxNumber(n, style: large),
      ),
    );
    Widget pair(Widget left, Widget right) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          SizedBox(width: gap),
          Expanded(child: right),
        ],
      ),
    );
    Widget trend(String label, int count) {
      final values = history.values.take(count).toList().reversed.toList();
      return tile(
        label,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DurationText(values.reduce((a, b) => a + b), size: 18),
            const SizedBox(height: 8),
            SizedBox(
              height: 26,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final v in values)
                    Expanded(
                      child: Container(
                        height: 2 + v * .27,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: s.accent,
                          borderRadius: s.corners(3),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final partial =
        d.library
            .where((i) => d.readings[i] > 0 && d.readings[i] < 100)
            .toList()
          ..sort((a, b) => d.readings[b].compareTo(d.readings[a]));
    final closest = partial.take(3).toList();
    final mean = closest.isEmpty
        ? 0
        : (closest.map((i) => d.readings[i]).reduce((a, b) => a + b) /
                  closest.length)
              .round();
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          pair(
            pair(
              metric(l.activeDays, history.values.where((v) => v > 0).length),
              metric(
                l.totalBooks,
                d.library.where((i) => d.readings[i] > 0).length,
              ),
            ),
            tile(
              '${l.readingTime} · $period',
              _DurationText(total),
              color: s.tint(.095),
            ),
          ),
          SizedBox(height: gap),
          _BookRecord(
            index: 0,
            share: 38,
            minutes: total,
            openBook: () => openBook(0),
          ),
          SizedBox(height: gap),
          pair(
            tile(
              l.streak,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AnxLineIcon(AnxGlyph.streak, size: 22, color: s.accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            '${_StatisticsPageState.streak} ${l.daysUnit}',
                            style: large,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('${l.best} · 12', style: small),
                ],
              ),
            ),
            AnxPress(
              label: l.highlight,
              onTap: () => openBook(0),
              child: tile(
                l.highlight,
                Text(
                  l.sampleSentence,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: type(14, color: s.text, weight: 550),
                ),
                color: s.tint(.05),
              ),
            ),
          ),
          SizedBox(height: gap),
          tile(
            l.completion,
            Row(
              children: [
                SizedBox(
                  width: 82,
                  height: 82,
                  child: CustomPaint(
                    painter: _Ring(mean, s.accent, s.track),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('$mean%', style: large),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: gap + 4),
                Expanded(
                  child: Column(
                    children: [
                      for (final i in closest)
                        AnxPress(
                          label: bookTitle(l, i),
                          onTap: () => openBook(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    bookTitle(l, i),
                                    style: type(14, color: s.text),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text('${d.readings[i]}%', style: small),
                              ],
                            ),
                          ),
                        ),
                      if (closest.isEmpty) Text(l.noResults, style: small),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: gap),
          pair(trend(l.weekTrend, 7), trend(l.monthTrend, 30)),
        ],
      ),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.percent, this.color, this.track);
  final int percent;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      paint..color = track.withValues(alpha: color == track ? 0 : .6),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * percent / 50,
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_Ring old) =>
      old.percent != percent || old.color != color || old.track != track;
}

class _Heatmap extends StatelessWidget {
  const _Heatmap({
    required this.points,
    required this.labels,
    required this.selected,
    required this.select,
  });
  final List<int> points;
  final List<String> labels;
  final int? selected;
  final ValueChanged<int> select;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return SizedBox(
      height: 126,
      child: GridView.builder(
        scrollDirection: Axis.horizontal,
        reverse: true,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 7,
        ),
        itemCount: points.length,
        itemBuilder: (context, index) {
          // Scroll to the latest week first, keeping Monday at the top.
          final i = points.length - (index ~/ 7 + 1) * 7 + index % 7;
          return AnxPress(
            label: labels[i],
            selected: selected == i,
            onTap: () => select(i),
            child: Container(
              margin: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                border: selected == i || s.ink
                    ? Border.all(color: s.text, width: selected == i ? 2 : 1)
                    : null,
                color: s.ink
                    ? points[i] == 0
                          ? s.panel
                          : s.text
                    : points[i] == 0
                    ? s.line
                    : s.tint((.13 + points[i] / 100).clamp(0, 1)),
                borderRadius: s.corners(4),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({
    required this.points,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });
  final List<int> points;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final max = math.max(1, points.reduce(math.max));
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(
      builder: (context, box) {
        final n = points.length;
        final step = box.maxWidth / n;
        final stride = n == 7
            ? 1
            : n > 12
            ? 5
            : box.maxWidth < 420
            ? 2
            : 1;
        void pick(double x) => onSelect(
          (((rtl ? box.maxWidth - x : x) / step).floor()).clamp(0, n - 1),
        );
        return GestureDetector(
          onHorizontalDragUpdate: (event) => pick(event.localPosition.dx),
          child: Column(
            children: [
              SizedBox(
                height: 135,
                child: Stack(
                  children: [
                    for (final y in [1.0, .67, .34, 0.0])
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 129 * y,
                        child: ColoredBox(
                          color: s.ink ? s.panel : s.line,
                          child: const SizedBox(height: 1),
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (i, v) in points.indexed)
                          Expanded(
                            child: AnxPress(
                              label: '${labels[i]} · ${timeLabel(l, v)}',
                              selected: selected == i,
                              onTap: () => onSelect(i),
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: AnxTween(
                                  v / max,
                                  (t) => Container(
                                    width: math.min(
                                      32,
                                      step * (n == 7 ? .58 : .67),
                                    ),
                                    height: math.max(2, 129 * t),
                                    decoration: BoxDecoration(
                                      color: selected == i
                                          ? s.accent
                                          : s.tint(s.dark ? .32 : .25),
                                      borderRadius: s.corners(9, scale: .4),
                                      border: s.ink
                                          ? Border.all(color: s.text)
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 22,
                child: Stack(
                  children: [
                    for (int i = 0; i < n; i += stride)
                      PositionedDirectional(
                        start: (i * step).clamp(
                          0,
                          math.max(0.0, box.maxWidth - step * stride),
                        ),
                        width: step * stride,
                        child: Align(
                          alignment: stride == 1
                              ? Alignment.center
                              : AlignmentDirectional.centerStart,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              labels[i],
                              style: type(
                                12,
                                color: selected == i ? s.accent : s.secondary,
                                weight: selected == i ? 710 : 480,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
