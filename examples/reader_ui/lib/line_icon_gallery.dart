import 'package:flutter/material.dart'
    show Scaffold, Theme, AppBar, IconButton, MaterialLocalizations;
import 'package:flutter/widgets.dart';

import 'anx_ui.dart';
import 'icon_catalog.dart';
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
    final q = query.trim().toLowerCase();
    final groups = iconGroups(l);
    final labels = l.glyphNames.split(',');
    String label(AnxGlyph g) => labels[g.index];
    bool matches(AnxGlyph g) =>
        '${g.name} ${label(g)} ${legacyNames[g]}'.toLowerCase().contains(q);
    final matchesCount = AnxGlyph.values.where(matches).length;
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
              const SizedBox(height: 12),
              Text(
                '${l.references}  ·  ${legacyNames[selected]!.replaceAll(' ', '   ')}',
                style: type(12, color: s.secondary),
              ),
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
    final catalog = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnxSearchField(
          query: query,
          hint: l.iconFind,
          clearLabel: l.clear,
          strokeWidth: weight,
          onChanged: (v) => setState(() => query = v),
        ),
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
            '${l.iconTitle}  ·  $matchesCount',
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
            child: LayoutBuilder(
              builder: (context, box) {
                final narrow = box.maxWidth < 800;
                final pane = inspector;
                if (narrow) {
                  return ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [pane, const SizedBox(height: 20), catalog],
                  );
                }
                return Row(
                  children: [
                    SizedBox(
                      width: 360,
                      child: ListView(
                        primary: false,
                        padding: const EdgeInsets.all(16),
                        children: [pane],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        primary: false,
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                        children: [catalog],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
}
