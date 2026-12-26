import 'package:anx_reader/enums/chart_mode.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/statistic_data_model.dart';
import 'package:anx_reader/providers/statistic_data.dart';
import 'package:anx_reader/providers/total_reading_time.dart';
import 'package:anx_reader/utils/date/convert_seconds.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/common/reader_progress.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_base.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_metadata.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PeriodSummaryTile extends StatisticsDashboardTileBase {
  const PeriodSummaryTile();

  @override
  get metadata => StatisticsDashboardTileMetadata(
        type: StatisticsDashboardTileType.periodSummary,
        title: l10nLocal.tilePeriodSummaryTitle,
        description: l10nLocal.tilePeriodSummaryDescription,
        columnSpan: 2,
        rowSpan: 1,
        icon: Icons.bar_chart_rounded,
      );

  @override
  Widget buildCorner(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context);

    return Consumer(builder: (context, ref, _) {
      return AsyncSkeletonWrapper(
          asyncValue: ref.watch(statisticDataProvider),
          skeleton: const ReaderSkeleton(lines: 1),
          builder: (data) {
            final periodLabel = data.mode == ChartMode.week
                ? l10n.statisticWeek
                : data.mode == ChartMode.month
                    ? l10n.statisticMonth
                    : data.mode == ChartMode.year
                        ? l10n.statisticYear
                        : l10n.statisticAll;

            return cornerText(
              context,
              periodLabel,
            );
          });
    });
  }

  @override
  Widget buildContent(
    BuildContext context,
    WidgetRef ref,
  ) {
    final theme = Theme.of(context);

    return AsyncSkeletonWrapper(
        asyncValue: combineAsyncValues([
          ref.watch(statisticDataProvider),
          ref.watch(totalReadingTimeProvider),
        ]),
        builder: (data) {
          final statisticData = data[0] as StatisticDataModel;
          final totalSeconds = data[1] as int;

          final periodSeconds = statisticData.mode == ChartMode.heatmap
              ? totalSeconds
              : statisticData.readingTime
                  .fold<int>(0, (sum, seconds) => sum + seconds);
          final fraction = totalSeconds <= 0
              ? 0.0
              : (periodSeconds / totalSeconds).clamp(0.0, 1.0);
          final formatted = convertSeconds(periodSeconds);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(formatted, style: theme.textTheme.headlineSmall),
              Text('${(fraction * 100).toStringAsFixed(1)}%',
                  style: theme.textTheme.labelMedium),
              const Spacer(),
              ReaderProgress(
                value: fraction,
              ),
            ],
          );
        });
  }
}
