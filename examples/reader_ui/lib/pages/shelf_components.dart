import 'package:flutter/widgets.dart';

import '../anx_ui.dart';
import '../cover.dart';
import '../l10n/generated/strings.dart';
import '../widgets/theme.dart' show type, AnxTween;
import 'design.dart';

/// The shelf and the gallery use the same controlled sort menu.
class SortMenu extends StatelessWidget {
  const SortMenu({
    super.key,
    required this.field,
    required this.ascending,
    required this.onField,
    required this.onDirection,
    required this.anchor,
    this.labels,
    this.closeOnField = false,
  });
  final int field;
  final bool ascending;
  final ValueChanged<int> onField;
  final ValueChanged<bool> onDirection;
  final AnxPopoverBuilder anchor;
  final ({
    String title,
    String dismiss,
    String done,
    List<String> fields,
    String ascending,
    String descending,
  })?
  labels;
  final bool closeOnField;

  @override
  Widget build(BuildContext context) {
    final strings = labels == null ? Strings.of(context) : null;
    final copy =
        labels ??
        (
          title: strings!.sort,
          dismiss: strings.close,
          done: strings.confirm,
          fields: strings.sortFields.split(','),
          ascending: strings.ascending,
          descending: strings.descending,
        );
    final s = AnxTheme.of(context);
    const icons = [
      AnxGlyph.book,
      AnxGlyph.person,
      AnxGlyph.clock,
      AnxGlyph.chart,
      AnxGlyph.download,
    ];
    return AnxPopover(
      label: copy.title,
      dismissLabel: copy.dismiss,
      anchorBuilder: anchor,
      contentBuilder: (_, close) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    copy.title,
                    style: type(14, color: s.secondary, weight: 620),
                  ),
                ),
                AnxPress(
                  label: copy.done,
                  onTap: close,
                  child: Container(
                    constraints: const BoxConstraints(
                      minHeight: 44,
                      minWidth: 48,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      copy.done,
                      style: type(15, color: s.accent, weight: 680),
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final (i, name) in copy.fields.indexed)
            AnxPress(
              label: name,
              selected: field == i,
              onTap: () {
                onField(i);
                if (closeOnField) close();
              },
              child: AnxTween(i == field ? 1 : 0, (t) {
                final color = s.ink
                    ? Color.lerp(s.text, s.panel, t)!
                    : Color.lerp(s.text, s.accent, t)!;
                return Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Color.lerp(s.panel, s.ink ? s.text : s.wash, t),
                    borderRadius: s.corners(14, scale: .65),
                  ),
                  child: Row(
                    children: [
                      AnxLineIcon(icons[i], size: 19, color: color),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            name,
                            style: type(
                              15,
                              color: color,
                              weight: field == i ? 650 : 510,
                            ),
                          ),
                        ),
                      ),
                      Transform.scale(
                        scale: t,
                        child: AnxLineIcon(
                          AnxGlyph.check,
                          size: 19,
                          strokeWidth: 2.35,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          const SizedBox(height: 10),
          choices(
            [copy.ascending, copy.descending],
            ascending ? 0 : 1,
            (i) => onDirection(i == 0),
          ),
        ],
      ),
    );
  }
}

class CoverStrip extends StatelessWidget {
  const CoverStrip({
    super.key,
    required this.books,
    required this.index,
    required this.onChanged,
  });
  final List<int> books;
  final int index;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    final id = books[index];
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Column(
      children: [
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: AnxCarousel(
              count: books.length,
              index: index,
              label: bookTitle(l, id),
              onChanged: onChanged,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
                child: Center(child: BookJacket(books[i])),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 46,
          child: Row(
            children: [
              PageAction(
                rtl ? AnxGlyph.right : AnxGlyph.left,
                l.previousBook,
                index == 0 ? null : () => onChanged(index - 1),
              ),
              Expanded(
                child: AnxSwap(
                  value: id,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          bookTitle(l, id),
                          style: type(16, color: s.text, weight: 710),
                        ),
                        Text(
                          bookAuthor(l, id),
                          style: type(12, color: s.secondary),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              PageAction(
                rtl ? AnxGlyph.left : AnxGlyph.right,
                l.nextBook,
                index == books.length - 1 ? null : () => onChanged(index + 1),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
