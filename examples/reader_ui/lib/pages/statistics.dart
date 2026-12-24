import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../anx_ui.dart';
import '../cover.dart';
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
  // Each value is the number of minutes read in one bar.
  static const series = [
    [24, 47, 32, 66, 43, 84, 36],
    [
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
    ],
    [782, 512, 923, 998, 427, 795, 1113, 950, 760, 658, 843, 1096],
  ];
  int period = 0;
  int? selected;
  bool all = false;

  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final d = PageScope.of(context);
    final s = AnxTheme.of(context);
    final points = series[period];
    final days = [7, 30, 365][period];
    final total = points.reduce((a, b) => a + b);
    final labels = switch (period) {
      0 => l.weekdays.split(','),
      1 => List.generate(30, (i) => '${i + 1}'),
      _ => l.months.split(','),
    };
    final focus = selected ?? points.length - 1;
    final metrics = [
      (
        l.readingDays,
        '${period == 2 ? 268 : points.where((n) => n > 0).length} / $days',
      ),
      (l.dailyMean, timeLabel(l, (total / days).round())),
      (l.sessions, ['19', '68', '742'][period]),
    ];
    final chart = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        choices(
          [l.weekly, l.monthly, l.yearly],
          period,
          (i) => setState(() {
            period = i;
            selected = null;
          }),
        ),
        SizedBox(height: d.gap + 4),
        PagePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l.readingTime,
                style: type(14, color: s.secondary, weight: 580),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${total ~/ 60}',
                                style: type(
                                  36,
                                  weight: 740,
                                  color: s.text,
                                  spacing: -1,
                                ),
                              ),
                              TextSpan(
                                text: '  ${l.hour}   ',
                                style: type(
                                  14,
                                  weight: 570,
                                  color: s.secondary,
                                ),
                              ),
                              TextSpan(
                                text: '${total % 60}',
                                style: type(
                                  36,
                                  weight: 740,
                                  color: s.text,
                                  spacing: -1,
                                ),
                              ),
                              TextSpan(
                                text: '  ${l.minute}',
                                style: type(
                                  14,
                                  weight: 570,
                                  color: s.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: s.wash,
                          borderRadius: s.corners(14, scale: .6),
                          border: s.ink ? Border.all(color: s.text) : null,
                        ),
                        child: Text(
                          '${labels[focus]} · ${timeLabel(l, points[focus])}',
                          style: type(12, color: s.accent, weight: 660),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _Bars(
                points: points,
                labels: labels,
                selected: focus,
                onSelect: (i) => setState(() => selected = i),
              ),
              SizedBox(height: d.gap + 3),
              Container(height: 1, color: s.line),
              SizedBox(height: d.gap),
              Row(
                children: [
                  for (final metric in metrics)
                    Expanded(
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              metric.$2,
                              style: type(16, weight: 690, color: s.text),
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              metric.$1,
                              style: type(12, color: s.secondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final ranking = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l.byBook,
                style: type(18, weight: 720, color: s.text),
              ),
            ),
            AnxPress(
              label: all ? l.lessBooks : l.moreBooks,
              onTap: () => setState(() => all = !all),
              child: Container(
                alignment: Alignment.center,
                constraints: const BoxConstraints(minHeight: 44),
                child: Text(
                  all ? l.lessBooks : l.moreBooks,
                  style: type(13, color: s.accent, weight: 630),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        PagePanel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (final (i, share) in [
                38,
                26,
                17,
                12,
                7,
              ].take(all ? 5 : 3).indexed) ...[
                if (i > 0) Container(height: 1, color: s.line),
                AnxPress(
                  label: l.books.split(',')[i],
                  onTap: () => widget.openBook(i),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: d.gap * .87),
                    child: Row(
                      children: [
                        SizedBox(width: 36, child: BookJacket(i)),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    l.books.split(',')[i],
                                    style: type(15, color: s.text, weight: 640),
                                  ),
                                  Text(
                                    timeLabel(l, (total * share / 100).round()),
                                    style: type(12, color: s.secondary),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 9),
                              ReadingBar(share / 38),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => ListView(
        padding: EdgeInsets.fromLTRB(d.margin, 2, d.margin, 28),
        children: box.maxWidth >= 720
            ? [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: chart),
                    SizedBox(width: d.gap + 10),
                    Expanded(flex: 5, child: ranking),
                  ],
                ),
              ]
            : [chart, SizedBox(height: d.gap), ranking],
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
    final max = points.reduce(math.max);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(
      builder: (context, box) {
        final n = points.length;
        final step = box.maxWidth / n;
        final stride = n == 7
            ? 1
            : n == 30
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
                          box.maxWidth - step * stride,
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
