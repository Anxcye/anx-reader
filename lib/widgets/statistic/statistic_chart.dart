import 'package:anx_reader/enums/chart_mode.dart';
import 'package:anx_reader/providers/statistic_data.dart';
import 'package:anx_reader/utils/date/convert_seconds.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class StatisticChart extends ConsumerStatefulWidget {
  const StatisticChart({
    super.key,
    required this.readingTime,
    required this.xLabels,
    required this.mode,
    required this.date,
  });

  final List<int> readingTime;
  final List<String> xLabels;
  final ChartMode mode;
  final DateTime date;

  @override
  ConsumerState<StatisticChart> createState() => _StatisticChartState();
}

class _StatisticChartState extends ConsumerState<StatisticChart> {
  int? highlighted;

  @override
  void didUpdateWidget(covariant StatisticChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode || oldWidget.date != widget.date) {
      highlighted = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.readingTime.isEmpty ||
        widget.readingTime.length != widget.xLabels.length) {
      return const SizedBox.shrink();
    }

    final count = widget.readingTime.length;
    final periodIndex = switch (widget.mode) {
      ChartMode.week => widget.date.weekday - 1,
      ChartMode.month => widget.date.day - 1,
      ChartMode.year => widget.date.month - 1,
      ChartMode.heatmap => 0,
    };
    return LayoutBuilder(builder: (context, constraints) {
      return ReaderComponentTheme.ensure(
        context,
        ui.AnxBarChart(
          height: (constraints.maxHeight - 64).clamp(80, 180).toDouble(),
          points: widget.readingTime,
          labels: widget.xLabels,
          selected: (highlighted ?? periodIndex).clamp(0, count - 1),
          describe: (i) {
            final label = widget.xLabels[i];
            return '${label.isEmpty ? i + 1 : label} · ${convertSeconds(widget.readingTime[i])}';
          },
          onSelect: (i) {
            if (highlighted != i) setState(() => highlighted = i);
          },
          onCommit: (i) {
            final controller = ref.read(statisticDataProvider.notifier);
            if (widget.mode == ChartMode.year) {
              controller.touchMonth(i);
            } else {
              controller.touchDay(count, i);
            }
          },
        ),
      );
    });
  }
}
