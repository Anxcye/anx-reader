import 'package:flutter/material.dart'
    show Scaffold, Theme, AppBar, IconButton, MaterialLocalizations;
import 'package:flutter/widgets.dart';

import 'anx_ui.dart';
import 'icon_catalog.dart';
import 'icon_sources.dart';
import 'l10n/generated/strings.dart';
import 'lab_scope.dart';
import 'widgets/theme.dart' show type;

/// Developer-only inspector. Weight is in 24-unit drawing coordinates.
class LineIconGallery extends StatefulWidget {
  const LineIconGallery({super.key, this.ink = false});
  final bool ink;
  @override
  State<LineIconGallery> createState() => _LineIconGalleryState();
}

class _LineIconGalleryState extends State<LineIconGallery> {
  int steps = 15;
  double get weight => 1 + steps / 20;
  bool? dark;
  String query = '';
  String logoQuery = '';
  int tab = 0;
  String? opened;
  static final logos = [
    ...brandIcons,
    ...sourceFiles.keys.where((name) => !sourceIcons.containsKey(name)),
  ];

  AnxGlyph selected = AnxGlyph.book;
  int pixels = 24;
  @override
  Widget build(BuildContext context) => LabScope(
    child: AnxTheme(
      display: widget.ink ? Display.ink : Display.soft,
      motion: false,
      dark: dark ?? Theme.of(context).brightness == Brightness.dark,
      child: Builder(builder: page),
    ),
  );

  Widget page(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final marks = tab == 2;
    final q = (marks ? logoQuery : query).trim().toLowerCase();
    final groups = iconGroups(l);
    final logoLabels = l.logoNames.split(',');
    String logoTitle(String name) => logoLabels[logos.indexOf(name)];
    final labels = l.glyphNames.split(',');
    String label(AnxGlyph g) => labels[g.index];
    bool matchSource(String name) {
      if (q.isEmpty) return true;
      final glyph = glyphForSource[name];
      return name.toLowerCase().contains(q) ||
          (marks && logoTitle(name).toLowerCase().contains(q)) ||
          (glyph != null &&
              '${glyph.name} ${label(glyph)}'.toLowerCase().contains(q)) ||
          sourceFiles[name]!.any(
            (path) => 'lib/$path'.toLowerCase().contains(q),
          );
    }

    final results =
        (marks ? logos : sourceIcons.keys.where(glyphForSource.containsKey))
            .where(matchSource)
            .toList();
    final filtered = results
        .map((name) => glyphForSource[name])
        .whereType<AnxGlyph>()
        .toSet();
    bool matches(AnxGlyph g) =>
        filtered.contains(g) ||
        '${g.name} ${label(g)}'.toLowerCase().contains(q);
    final matchesCount = tab == 0
        ? AnxGlyph.values.where(matches).length
        : results.length;
    Widget icon(AnxGlyph g, double size, {Color? color}) =>
        AnxLineIcon(g, strokeWidth: weight, size: size, color: color ?? s.text);
    Widget option(String text, bool active, VoidCallback action, {Key? key}) =>
        AnxPress(
          key: key,
          label: text,
          selected: active,
          onTap: action,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 50),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: active ? s.accent : s.panel,
              border: Border.all(color: active ? s.accent : s.line),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                style: type(
                  14,
                  color: active ? s.onAccent : s.text,
                  weight: 600,
                ),
              ),
            ),
          ),
        );
    Widget controls(List<double> numbers, bool sizes) => Row(
      children: [
        for (final (i, v) in numbers.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: option(
              sizes ? '${v.toInt()} px' : v.toString(),
              sizes ? pixels == v : weight == v,
              () => setState(() {
                if (sizes) {
                  pixels = v.toInt();
                } else {
                  steps = ((v - 1) * 20).round();
                }
              }),
              key: ValueKey(sizes ? 'size-$v' : 'stroke-$v'),
            ),
          ),
        ],
      ],
    );
    final inspector = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: s.panel,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: s.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: s.ink ? s.panel : s.wash,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    alignment: Alignment.center,
                    child: icon(selected, 49, color: s.accent),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label(selected),
                          style: type(19, color: s.text, weight: 720),
                        ),
                        Text(
                          selected.name,
                          style: type(14, color: s.secondary),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 9,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          children: [
                            for (final size in [16.0, 20.0, 24.0, 32.0])
                              icon(selected, size),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (legacyNames[selected] case final names?) ...[
                const SizedBox(height: 12),
                Text(
                  '${l.references}  ·  ${names.replaceAll(' ', '   ')}',
                  style: type(12, color: s.secondary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            SizedBox(
              width: 56,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  l.stroke,
                  style: type(15, weight: 650, color: s.text),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AnxSlider(
                label: l.stroke,
                value: steps,
                divisions: 40,
                format: (v) => (1 + v / 20).toStringAsFixed(2),
                onChanged: (v) => setState(() => steps = v),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 46,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  weight.toStringAsFixed(2),
                  style: type(15, color: s.accent, weight: 670),
                ),
              ),
            ),
          ],
        ),
        controls(const [1.25, 1.75, 2.25, 2.75], false),
        const SizedBox(height: 8),
        controls(const [16, 20, 24, 32], true),
      ],
    );
    final tabs = AnxSegments(
      options: [
        for (final (title, count) in [
          (l.symbols, AnxGlyph.values.length),
          (l.originals, glyphForSource.length),
          (l.marks, logos.length),
        ])
          (
            label: title,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text('$title  $count'),
            ),
          ),
      ],
      selected: tab,
      onChanged: (value) {
        if (value == tab) return;
        FocusScope.of(context).unfocus();
        setState(() => tab = value);
      },
    );
    final search = AnxSearchField(
      query: marks ? logoQuery : query,
      hint: l.sourcesHint,
      clearLabel: l.clear,
      strokeWidth: weight,
      onChanged: (v) {
        if (tab != 0 && _sources.hasClients) _sources.jumpTo(0);
        setState(() {
          if (marks) {
            logoQuery = v;
          } else {
            query = v;
          }
          opened = null;
        });
      },
    );
    final catalog = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        search,
        if (matchesCount == 0)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(l.noResults, style: type(16, color: s.secondary)),
          ),
        for (final group in groups.entries)
          if (group.value.any(matches)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 22, bottom: 10),
              child: Text(
                group.key,
                style: type(17, color: s.text, weight: 670),
              ),
            ),
            LayoutBuilder(
              builder: (context, box) {
                final columns = (box.maxWidth / 78).floor().clamp(2, 6);
                final width = (box.maxWidth - 8 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final glyph in group.value.where(matches))
                      AnxPress(
                        key: ValueKey('glyph-${glyph.name}'),
                        label: label(glyph),
                        selected: selected == glyph,
                        onTap: () {
                          setState(() => selected = glyph);
                          if (MediaQuery.sizeOf(context).width < 800) {
                            FocusScope.of(context).unfocus();
                            if (_scroll.hasClients) _scroll.jumpTo(0);
                          }
                        },
                        child: Container(
                          width: width,
                          height: 84,
                          decoration: BoxDecoration(
                            color: glyph == selected ? s.accent : s.panel,
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(
                              color: selected == glyph ? s.accent : s.line,
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                height: 38,
                                child: Center(
                                  child: icon(
                                    glyph,
                                    pixels.toDouble(),
                                    color: selected == glyph
                                        ? s.onAccent
                                        : s.text,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  label(glyph),
                                  style: type(
                                    12,
                                    color: selected == glyph
                                        ? s.onAccent
                                        : s.secondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
      ],
    );
    Widget sourceRow(String name) {
      final glyph = glyphForSource[name];
      final original = sourceIcons[name];
      final expanded = opened == name;
      final paths = sourceFiles[name]!;
      final title = glyph == null ? logoTitle(name) : label(glyph);
      final details = paths.map((path) => 'lib/$path').join('\n');
      final size = pixels.toDouble();
      Widget tile(Widget child, {bool accent = false}) => Container(
        width: 46,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: original == null
              ? name.startsWith('assets/icon/')
                    ? const Color(0xff20232d)
                    : const Color(0xfff8f9fb)
              : s.ink
              ? s.panel
              : accent
              ? s.wash
              : s.canvas,
          borderRadius: BorderRadius.circular(14),
          border: s.ink ? Border.all(color: s.line) : null,
        ),
        child: child,
      );
      return AnxPress(
        key: ValueKey('source-$name'),
        label: '$title, $name, ${paths.length}${expanded ? ", $details" : ""}',
        selected: expanded,
        onTap: () {
          FocusScope.of(context).unfocus();
          setState(() {
            opened = expanded ? null : name;
            if (glyph != null) selected = glyph;
          });
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: s.panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: expanded ? s.accent : s.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  tile(
                    original == null
                        ? Image.asset(
                            name,
                            width: 30,
                            height: 30,
                            cacheWidth: 96,
                            errorBuilder: (_, error, stack) => Text(
                              'PNG',
                              style: type(11, color: s.secondary),
                            ),
                          )
                        : Icon(
                            original,
                            size: glyph == null ? 26 : size,
                            color: s.text,
                          ),
                  ),
                  if (glyph != null) ...[
                    const SizedBox(width: 6),
                    tile(icon(glyph, size, color: s.accent), accent: true),
                  ],
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: type(15, weight: 660, color: s.text),
                        ),
                        const SizedBox(height: 3),
                        Text(name, style: type(12, color: s.secondary)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  icon(
                    expanded ? AnxGlyph.collapse : AnxGlyph.expand,
                    16,
                    color: s.secondary,
                  ),
                ],
              ),
              if (expanded) ...[
                const SizedBox(height: 12),
                Text(
                  glyph == null ? l.originalMark : 'AnxGlyph.${glyph.name}',
                  style: type(13, color: s.accent, weight: 620),
                ),
                const SizedBox(height: 6),
                Text(details, style: type(12, color: s.secondary)),
              ],
            ],
          ),
        ),
      );
    }

    Widget referenceList() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: search,
        ),
        Expanded(
          child: ListView.builder(
            key: ValueKey(tab),
            controller: _sources,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            itemCount: results.length + 1,
            itemBuilder: (_, index) => index == 0
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      results.isEmpty
                          ? l.noResults
                          : marks
                          ? l.markHint
                          : l.originalHint,
                      style: type(13, color: s.secondary),
                    ),
                  )
                : sourceRow(results[index - 1]),
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: s.canvas,
      appBar: AppBar(
        backgroundColor: s.canvas,
        foregroundColor: s.text,
        scrolledUnderElevation: 0,
        centerTitle: false,
        automaticallyImplyLeading: false,
        leading: Navigator.canPop(context)
            ? IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: icon(AnxGlyph.back, 23),
                onPressed: () => Navigator.maybePop(context),
              )
            : null,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            q.isEmpty ? l.iconTitle : '${l.iconTitle}  ·  $matchesCount',
            style: type(19, color: s.text, weight: 710),
          ),
        ),
        actions: [
          if (!s.ink)
            AnxPress(
              label: s.dark ? l.light : l.dark,
              onTap: () => setState(() => dark = !s.dark),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      icon(s.dark ? AnxGlyph.sun : AnxGlyph.moon, 20),
                      const SizedBox(width: 6),
                      Text(
                        s.dark ? l.light : l.dark,
                        style: type(13, color: s.text),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: tabs,
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      if (marks || (tab == 1 && box.maxWidth < 800)) {
                        return referenceList();
                      }
                      if (box.maxWidth < 800) {
                        return ListView(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                          children: [
                            inspector,
                            const SizedBox(height: 20),
                            catalog,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          SizedBox(
                            width: 360,
                            child: ListView(
                              primary: false,
                              padding: const EdgeInsets.all(16),
                              children: [inspector],
                            ),
                          ),
                          Expanded(
                            child: tab == 1
                                ? referenceList()
                                : ListView(
                                    primary: false,
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      16,
                                      20,
                                      32,
                                    ),
                                    children: [catalog],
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

  final _scroll = ScrollController();
  final _sources = ScrollController();
  @override
  void dispose() {
    _sources.dispose();
    _scroll.dispose();
    super.dispose();
  }
}
