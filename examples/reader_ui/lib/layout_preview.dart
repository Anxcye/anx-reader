import 'package:flutter/material.dart' show Scaffold, Theme;
import 'package:flutter/widgets.dart';

import 'anx_ui.dart';
import 'cover.dart';
import 'l10n/generated/strings.dart';
import 'lab_scope.dart';
import 'surfaces.dart' show showProgressEditor;
import 'widgets/theme.dart' show type;

enum ShelfSpacing {
  compact(12, 8, 52, 104),
  standard(20, 14, 64, 126),
  spacious(28, 20, 78, 156);

  const ShelfSpacing(this.margin, this.gap, this.coverHeight, this.column);
  final double margin, gap, coverHeight, column;
}

/// Trial layout only. No reader database, real files or preference writes.
class ShelfLayoutPreview extends StatefulWidget {
  const ShelfLayoutPreview({super.key, this.ink = false});
  final bool ink;
  @override
  State<ShelfLayoutPreview> createState() => _ShelfLayoutPreviewState();
}

class _ShelfLayoutPreviewState extends State<ShelfLayoutPreview> {
  ShelfSpacing density = ShelfSpacing.standard;
  final values = [64, 38, 100, 16, 82, 0, 100, 0, 23];
  final saved = {0, 3, 4};
  late bool ink = widget.ink;
  bool? dark;
  bool grid = false, guides = false, searching = false, motion = true;
  int filter = 0;
  String query = '';

  @override
  Widget build(BuildContext context) => LabScope(
    child: AnxTheme(
      display: ink ? Display.ink : Display.soft,
      dark: dark ?? Theme.of(context).brightness == Brightness.dark,
      motion: motion && !MediaQuery.disableAnimationsOf(context),
      child: Builder(builder: _page),
    ),
  );

  Widget _page(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final titles = l.books.split(',');
    final authors = l.authors.split(',');
    final matches = [
      for (final (i, v) in values.indexed)
        if (('${titles[i]} ${authors[i]}'.toLowerCase().contains(
              query.trim().toLowerCase(),
            )) &&
            switch (filter) {
              1 => v > 0 && v < 100,
              2 => saved.contains(i),
              3 => v == 100,
              _ => true,
            })
          i,
    ];
    final d = density;
    final gap = d.gap;
    Widget action(
      String label,
      AnxGlyph glyph,
      VoidCallback tap, {
      bool? active,
    }) => AnxPress(
      label: label,
      onTap: tap,
      selected: active,
      radius: 22,
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: AnxLineIcon(
            glyph,
            size: 22,
            color: active == true ? s.accent : s.text,
            strokeWidth: active == true ? 2.6 : 1.8,
          ),
        ),
      ),
    );
    Widget progress(int i) => Row(
      children: [
        Expanded(
          flex: 3,
          child: Container(
            height: 5,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: s.ink ? s.panel : s.track,
              borderRadius: BorderRadius.circular(6),
              border: s.ink ? Border.all(color: s.text) : null,
            ),
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: values[i] / 100,
              child: ColoredBox(color: s.accent),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          fit: FlexFit.loose,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${values[i]}%',
              style: type(12, color: s.secondary, weight: 600),
            ),
          ),
        ),
      ],
    );
    Widget marker(int i) => action(
      '${l.saved} · ${titles[i]}',
      saved.contains(i) ? AnxGlyph.bookmark : AnxGlyph.add,
      () => setState(() {
        if (!saved.add(i)) saved.remove(i);
      }),
      active: saved.contains(i),
    );
    Widget book(int i) {
      final title = titles[i];
      final cover = SampleCover(i, title);
      final info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: type(grid ? 15 : 17, color: s.text, weight: 680),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            authors[i],
            style: type(13, color: s.secondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: grid ? 4 : 6),
          progress(i),
        ],
      );
      Widget open(Widget child) => AnxPress(
        label: '$title · ${values[i]}%',
        onTap: () async {
          FocusScope.of(context).unfocus();
          final next = await showProgressEditor(
            context,
            values[i],
            title: title,
          );
          if (next != null && mounted) setState(() => values[i] = next);
        },
        child: child,
      );
      if (grid) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                open(cover),
                Positioned(
                  bottom: 6,
                  right: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: s.panel,
                      borderRadius: BorderRadius.circular(22),
                      border: s.ink ? Border.all(color: s.text) : null,
                    ),
                    child: marker(i),
                  ),
                ),
              ],
            ),
            SizedBox(height: gap * .65),
            open(info),
          ],
        );
      }
      return Row(
        children: [
          Expanded(
            child: open(
              Row(
                children: [
                  SizedBox(height: d.coverHeight, child: cover),
                  SizedBox(width: gap),
                  Expanded(child: info),
                ],
              ),
            ),
          ),
          SizedBox(width: gap * .6),
          marker(i),
        ],
      );
    }

    final preferences = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l.spacing,
                style: type(15, color: s.text, weight: 670),
              ),
            ),
            AnxPress(
              label: l.showMetrics,
              toggled: guides,
              onTap: () => setState(() => guides = !guides),
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnxLineIcon(
                      AnxGlyph.sliders,
                      color: guides ? s.accent : s.secondary,
                      size: 17,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l.showMetrics,
                      style: type(13, color: guides ? s.accent : s.secondary),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        AnxSegments(
          options: [
            for (final name in [l.compact, l.normal, l.airy])
              (label: name, child: Text(name)),
          ],
          selected: d.index,
          onChanged: (i) => setState(() => density = ShelfSpacing.values[i]),
        ),
        if (guides)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${l.margins} ${d.margin.round()}    ·    ${l.gutter} ${gap.round()}',
              style: type(13, color: s.accent),
            ),
          ),
      ],
    );
    final toolbar = Row(
      children: [
        if (Navigator.canPop(context))
          action(l.back, AnxGlyph.back, () => Navigator.maybePop(context)),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(l.layout, style: type(17, weight: 680, color: s.text)),
          ),
        ),
        if (!ink)
          action(
            s.dark ? l.light : l.dark,
            s.dark ? AnxGlyph.sun : AnxGlyph.moon,
            () => setState(() => dark = !s.dark),
          ),
        action(
          l.ink,
          AnxGlyph.palette,
          () => setState(() => ink = !ink),
          active: ink,
        ),
        AnxSwitch(
          label: l.motion,
          compact:
              MediaQuery.sizeOf(context).width < 350 ||
              MediaQuery.textScalerOf(context).scale(14) > 19,
          value: s.motion,
          onChanged: ink || MediaQuery.disableAnimationsOf(context)
              ? null
              : (v) => setState(() => motion = v),
        ),
      ],
    );
    Widget shelf(double width) {
      final columns = ((width - 2 * d.margin + gap) / (d.column + gap))
          .floor()
          .clamp(2, 6);
      final cell = (width - 2 * d.margin - gap * (columns - 1)) / columns;
      final filters = [l.all, l.reading, l.saved, l.finished];
      return Stack(
        children: [
          if (guides)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.symmetric(
                      vertical: BorderSide(
                        width: d.margin,
                        color: ink ? s.text : s.accent.withValues(alpha: .09),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: d.margin),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: gap),
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        alignment: AlignmentDirectional.centerStart,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          l.library,
                          style: type(
                            31,
                            color: s.text,
                            weight: 780,
                            spacing: -1.2,
                          ),
                        ),
                      ),
                    ),
                    action(
                      searching ? l.closeSearch : l.search,
                      searching ? AnxGlyph.close : AnxGlyph.search,
                      () => setState(() {
                        searching = !searching;
                        query = '';
                      }),
                    ),
                    action(
                      grid ? l.viewList : l.viewGrid,
                      grid ? AnxGlyph.list : AnxGlyph.grid,
                      () => setState(() => grid = !grid),
                    ),
                  ],
                ),
                SizedBox(height: gap * .5),
                if (searching)
                  AnxSearchField(
                    query: query,
                    hint: l.searchHint,
                    clearLabel: l.clear,
                    onChanged: (v) => setState(() => query = v),
                  ),
                Row(
                  children: [
                    for (final (i, name) in filters.indexed)
                      Expanded(
                        child: AnxPress(
                          label: name,
                          selected: filter == i,
                          onTap: () => setState(() => filter = i),
                          child: Container(
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: i == filter ? s.accent : s.line,
                                  width: i == filter ? 2.5 : 1,
                                ),
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                name,
                                style: type(
                                  15,
                                  color: i == filter ? s.accent : s.secondary,
                                  weight: i == filter ? 700 : 500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: gap),
                if (matches.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                      child: Column(
                        children: [
                          AnxLineIcon(
                            AnxGlyph.search,
                            size: 36,
                            color: s.secondary,
                          ),
                          const SizedBox(height: 10),
                          Text(l.noResults, style: type(17, color: s.text)),
                          const SizedBox(height: 16),
                          AnxButton(
                            label: l.resetFilters,
                            onTap: () => setState(() {
                              query = '';
                              filter = 0;
                            }),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (grid)
                  Wrap(
                    spacing: gap,
                    runSpacing: gap + 8,
                    children: [
                      for (final i in matches)
                        SizedBox(width: cell, child: book(i)),
                    ],
                  )
                else
                  for (final (n, i) in matches.indexed) ...[
                    if (n > 0)
                      Container(
                        height: gap * 2 + 1,
                        alignment: Alignment.center,
                        color: guides && !ink
                            ? s.accent.withValues(alpha: .06)
                            : null,
                        child: Container(height: 1, color: s.line),
                      ),
                    book(i),
                  ],
                SizedBox(height: d.margin),
              ],
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: s.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
                  child: toolbar,
                ),
                Container(height: 1, color: s.line),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final wide = box.maxWidth >= 820;
                      return Row(
                        children: [
                          if (wide) ...[
                            SizedBox(
                              width: 300,
                              child: ListView(
                                primary: false,
                                padding: const EdgeInsets.all(18),
                                children: [preferences],
                              ),
                            ),
                            Container(width: 1, color: s.line),
                          ],
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, area) => ListView(
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                padding: EdgeInsets.zero,
                                children: [
                                  if (!wide)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      child: preferences,
                                    ),
                                  shelf(area.maxWidth),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
