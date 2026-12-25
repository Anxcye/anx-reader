import 'package:flutter/widgets.dart';
import 'anx_ui.dart';
import 'l10n/generated/strings.dart';
import 'pages/design.dart';
import 'pages/shelf_components.dart';
import 'widgets/theme.dart' show type;

/// Shared selection, separate gesture controllers for the three render modes.
class InteractionSamples {
  int book = 1, sort = 2, day = 4;
  bool ascending = false;
  List<int> queue = [1, 2, 3];

  List<Widget> build(Strings l, StateSetter update) {
    final chapters = l.chapterNames.split(',');
    final weekdays = l.weekdays.split(',');
    const points = [24, 47, 32, 66, 43, 84, 36];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
        child: CoverStrip(
          books: const [0, 1, 2, 3, 4],
          index: book,
          onChanged: (i) => update(() => book = i),
        ),
      ),
      SortMenu(
        field: sort,
        ascending: ascending,
        onField: (i) => update(() => sort = i),
        onDirection: (v) => update(() => ascending = v),
        anchor: (_, open) => SizedBox(
          width: 174,
          child: AnxButton(
            glyph: ascending ? AnxGlyph.up : AnxGlyph.down,
            label: l.sortFields.split(',')[sort],
            style: AnxButtonStyle.secondary,
            onTap: open,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13),
        child: Semantics(
          label: l.readingQueue,
          container: true,
          explicitChildNodes: true,
          child: AnxReorderList<int>(
            items: queue,
            label: (id) => '${l.moveChapter} · ${chapters[id]}',
            onChanged: (next) => update(() => queue = next),
            itemBuilder: (context, id) {
              final s = AnxTheme.of(context);
              return Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: s.wash,
                      borderRadius: s.corners(10),
                    ),
                    child: Text(
                      id.toString().padLeft(2, '0'),
                      style: type(13, weight: 720, color: s.accent),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        chapters[id],
                        style: type(15, weight: 610, color: s.text),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15),
        child: AnxBarChart(
          points: points,
          labels: weekdays,
          selected: day,
          height: 86,
          describe: (i) => '${weekdays[i]} · ${timeLabel(l, points[i])}',
          onSelect: (i) {
            if (day != i) update(() => day = i);
          },
        ),
      ),
    ];
  }
}
