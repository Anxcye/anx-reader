import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/providers/dashboard_tiles_provider.dart';
import 'package:anx_reader/providers/total_reading_time.dart';
import 'package:anx_reader/widgets/common/async_skeleton_wrapper.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader/widgets/highlight_digit.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_registry.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class StatisticsDashboardTitle extends ConsumerStatefulWidget {
  const StatisticsDashboardTitle({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _StatisticDashboardTitleState();
}

class _StatisticDashboardTitleState
    extends ConsumerState<StatisticsDashboardTitle> {
  @override
  Widget build(BuildContext context) {
    final tilesState = ref.watch(dashboardTilesProvider);
    final notifier = ref.read(dashboardTilesProvider.notifier);
    final availableTiles = notifier.availableTiles;
    final l10n = L10n.of(context);

    void showAddTileSheet() {
      if (availableTiles.isEmpty) return;
      showReaderSheet<void>(
        context: context,
        initialHeight: .7,
        fill: true,
        builder: (context) {
          return const AddTileSheetContent();
        },
      );
    }

    return Row(
      children: [
        TotalReadTime(),
        const Spacer(),
        if (tilesState.isEditing)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: availableTiles.isEmpty ? null : showAddTileSheet,
                icon: const Icon(Icons.add),
                tooltip: l10n.statisticsDashboardAddCard,
              ),
              // IconButton(
              //   onPressed: notifier.discardChanges,
              //   icon: const Icon(Icons.close),
              //   tooltip: 'Discard',
              // ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: notifier.saveLayout,
                icon: const Icon(Icons.save),
                tooltip: l10n.commonSave,
              ),
            ],
          ),
      ],
    );
  }
}

class AddTileSheetContent extends ConsumerStatefulWidget {
  const AddTileSheetContent({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _AddTileSheetContentState();
}

class _AddTileSheetContentState extends ConsumerState<AddTileSheetContent> {
  late final List<StatisticsDashboardTileType> availableTiles;

  @override
  void initState() {
    super.initState();
    final notifier = ref.read(dashboardTilesProvider.notifier);
    availableTiles = notifier.availableTiles;
  }

  int index = 0;

  @override
  Widget build(BuildContext context) {
    if (availableTiles.isEmpty) return const SizedBox.shrink();
    final l10n = L10n.of(context);
    final current = availableTiles[index];
    final added = ref.watch(
        dashboardTilesProvider.select((s) => s.workingTiles.contains(current)));
    final title = dashboardTileRegistry[current]!.metadata.title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
              child: Text(l10n.statisticsDashboardAddTileTitle,
                  style: Theme.of(context).textTheme.titleLarge)),
          ui.AnxButton(
              label: MaterialLocalizations.of(context).closeButtonTooltip,
              style: ui.AnxButtonStyle.icon,
              glyph: ui.AnxGlyph.close,
              onTap: () => Navigator.pop(context)),
        ]),
        Expanded(
            child: ui.AnxCarousel(
          count: availableTiles.length,
          index: index,
          label: l10n.statisticsDashboardAddTileTitle,
          fraction: 1,
          onChanged: (i) => setState(() => index = i),
          itemBuilder: (context, i) {
            final tile = dashboardTileRegistry[availableTiles[i]]!;
            final size = tile.tileSize(context);
            return Center(
                child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(tile.metadata.title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 14),
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox.fromSize(
                        size: size,
                        child: IgnorePointer(
                            child: Consumer(
                                builder: (context, ref, _) =>
                                    tile.buildTile(context, ref))))),
                const SizedBox(height: 18),
                Text(tile.metadata.description,
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center),
              ]),
            ));
          },
        )),
        const SizedBox(height: 10),
        ui.AnxButton(
            label: added ? title : l10n.statisticsDashboardAddTileButton(title),
            glyph: added ? ui.AnxGlyph.check : ui.AnxGlyph.add,
            style:
                added ? ui.AnxButtonStyle.secondary : ui.AnxButtonStyle.filled,
            onTap: added
                ? null
                : () =>
                    ref.read(dashboardTilesProvider.notifier).addTile(current)),
      ],
    );
  }
}

class TotalReadTime extends ConsumerWidget {
  const TotalReadTime({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    TextStyle textStyle = const TextStyle(
      fontSize: 30,
      fontWeight: FontWeight.bold,
    );

    TextStyle digitStyle = const TextStyle(
      fontSize: 24,
      fontWeight: FontWeight.bold,
    );

    return AsyncSkeletonWrapper<int>(
        asyncValue: ref.watch(totalReadingTimeProvider),
        builder: (seconds) {
          final hours = seconds ~/ 3600;
          final minutes = (seconds % 3600) ~/ 60;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  highlightDigit(
                    context,
                    L10n.of(context).commonHours(hours),
                    digitStyle,
                    textStyle,
                  ),
                  highlightDigit(
                    context,
                    L10n.of(context).commonMinutes(minutes),
                    digitStyle,
                    textStyle,
                  ),
                ],
              ),
              Text(
                '${Prefs().beginDate.toString().substring(0, 10)} ${L10n.of(context).statisticToPresent}',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                ),
              )
            ],
          );
        });
  }
}
