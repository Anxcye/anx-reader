import 'package:flutter/widgets.dart';
import 'anx_ui.dart';
import 'l10n/generated/strings.dart';
import 'surfaces.dart';
import 'widgets/theme.dart' show type, AnxTween;

class ListSampleState {
  String query = '';
  bool remote = false, expanded = true;
  final selected = {0};
}

List<Widget> listSamples(Strings l, ListSampleState state, StateSetter update) {
  final matching = l.books
      .split(',')
      .where((b) => b.toLowerCase().contains(state.query.trim().toLowerCase()));
  Widget padded(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: child,
  );
  Widget group(List<Widget> children) => padded(
    PreviewPanel(
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
  return [
    padded(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnxSearchField(
            query: state.query,
            hint: l.searchHint,
            clearLabel: l.clear,
            onChanged: (v) => update(() => state.query = v),
          ),
          const SizedBox(height: 6),
          Builder(
            builder: (context) => FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                matching.isEmpty
                    ? l.noResults
                    : '${matching.first}   ·   ${matching.length}',
                style: type(13, color: AnxTheme.of(context).text),
              ),
            ),
          ),
        ],
      ),
    ),
    group([
      for (final (i, label) in [l.local, l.cloud].indexed)
        AnxChoiceRow(
          label: label,
          radio: true,
          selected: state.remote == (i == 1),
          onTap: () => update(() => state.remote = i == 1),
        ),
    ]),
    group([
      for (final (i, label) in [l.bookmark, l.note].indexed)
        AnxChoiceRow(
          label: label,
          selected: state.selected.contains(i),
          onTap: () => update(() {
            if (!state.selected.add(i)) state.selected.remove(i);
          }),
        ),
    ]),
    padded(
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnxBadge(l.synced, active: true),
            const SizedBox(width: 10),
            AnxBadge(l.waiting),
          ],
        ),
      ),
    ),
    group([
      Builder(
        builder: (context) {
          final s = AnxTheme.of(context);
          return AnxPress(
            label: l.details,
            toggled: state.expanded,
            onTap: () => update(() => state.expanded = !state.expanded),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  AnxLineIcon(AnxGlyph.shelf, color: s.text, size: 21),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l.library,
                      style: type(16, color: s.text, weight: 650),
                    ),
                  ),
                  AnxTween(
                    state.expanded ? 1 : 0,
                    (v) => Transform.rotate(
                      angle: 1.5708 * v,
                      child: AnxLineIcon(
                        AnxGlyph.forward,
                        color: s.secondary,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      Builder(
        builder: (context) {
          final s = AnxTheme.of(context);
          return AnxTween(
            state.expanded ? 1 : 0,
            (v) => ClipRect(
              child: Align(
                heightFactor: v,
                child: Column(
                  children: [
                    Container(height: 1, color: s.line),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            state.remote ? l.cloud : l.local,
                            style: type(14, color: s.secondary),
                          ),
                        ),
                        Text(
                          '${state.selected.length} / 2',
                          style: type(14, color: s.text, weight: 650),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ]),
  ];
}
