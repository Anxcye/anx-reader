import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'anx_ui.dart';
import 'backdrop.dart';
import 'l10n/generated/strings.dart';
import 'widgets/theme.dart' show type;
import 'widgets/lens.dart' show AnxSurface, Finish;

import 'surfaces.dart';
import 'list_samples.dart';
import 'interaction_samples.dart';
import 'lab_scope.dart';
export 'widgets/theme.dart' show Display;

const names = ['Liquid Glass', 'Soft Glass', 'E-Ink'];
const symbols = [LucideIcons.droplet, LucideIcons.layers2, LucideIcons.tablet];

class PreviewPage extends StatefulWidget {
  const PreviewPage({
    super.key,
    this.initialMode,
    this.embedded = false,
    this.initiallyDark = false,
  });
  final bool embedded, initiallyDark;
  final Display? initialMode;
  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  bool motion = true;
  int tab = 0;
  int nextBookmark = 0, bookmarks = 0;
  Display messageMode = Display.soft;
  final toaster = GlobalKey<AnxToasterState>();
  ListSampleState lists = ListSampleState();
  InteractionSamples interactions = InteractionSamples();
  late bool dark = widget.initiallyDark;
  int border = 0;
  PanelStyle surfaceStyle = PanelStyle.raised;
  bool added = false, read = false, first = true, second = false;
  int percent = 64, count = 18, alignment = 1;
  late Display shown = widget.initialMode ?? Display.liquid;
  final selected = <int>{};
  bool fiction = false;
  int rating = 3;

  void reset() => setState(() {
    added = read = second = false;
    first = true;
    percent = 64;
    alignment = 1;
    count = 18;
    bookmarks = 0;
    nextBookmark = 0;
    toaster.currentState?.clear();
    selected.clear();
    border = 0;
    surfaceStyle = PanelStyle.raised;
    lists = ListSampleState();
    interactions = InteractionSamples();
    fiction = false;
    rating = 3;
  });

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final single =
        widget.initialMode != null || MediaQuery.sizeOf(context).width < 870;
    return LabScope(
      child: AnxTheme(
        display: single ? shown : messageMode,
        dark: dark,
        motion: motion && !reduced,
        child: AnxToaster(
          key: toaster,
          bottom: 16 + MediaQuery.paddingOf(context).bottom,
          child: AnxTheme(
            display: single && shown == Display.ink
                ? Display.ink
                : Display.soft,
            dark: dark,
            motion: motion && !reduced,
            child: Builder(
              builder: (context) => gallery(context, single, reduced),
            ),
          ),
        ),
      ),
    );
  }

  Widget gallery(BuildContext context, bool single, bool reduced) {
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 510;
    final pad = narrow ? 14.0 : 32.0;
    const inset = 16.0;
    final labels = tab == 3
        ? [l.covers, l.popover, l.reorder, l.chartSample]
        : tab == 2
        ? [l.search, l.choice, l.multi, l.status, l.group]
        : tab == 1
        ? [l.notifications, l.border, l.panelStyle, l.card, l.sheet, l.dialog]
        : [
            l.primary,
            l.secondary,
            l.icons,
            l.slider,
            l.switches,
            l.segments,
            l.stepper,
            l.tags,
            l.rating,
            l.download,
          ];
    final heights = tab == 3
        ? [2.95, .94, 2.75, 2.52]
        : tab == 2
        ? [1.45, 2.05, 2.05, 1.0, 2.0]
        : tab == 1
        ? [1.0, 1.2, 1.0, 2.3, 1.0, 1.0]
        : List.filled(labels.length, 1.0);
    final rows = heights.reduce((a, b) => a + b);
    final rowHeight = tab == 3
        ? ((size.height - (single && narrow ? 246 : 305)) / rows).clamp(
            65.0,
            86.0,
          )
        : ((size.height - (single ? 265 : 285)) / 7).clamp(65.0, 86.0);
    const radius = BorderRadius.all(Radius.circular(30));
    final caption = type(narrow ? 12 : 14, color: s.secondary, weight: 500);

    Widget samples(Display mode) {
      final content = Padding(
        padding: const EdgeInsets.symmetric(vertical: inset),
        child: Column(
          children: [
            for (final (i, child)
                in (tab == 3
                        ? interactions.build(l, setState)
                        : tab == 2
                        ? listSamples(l, lists, setState)
                        : tab == 1
                        ? [
                            _messageDemo(l, mode),
                            ...surfaceExamples(
                              l,
                              border: border,
                              style: surfaceStyle,
                              onStyle: (v) => setState(() => surfaceStyle = v),
                              onBorder: (v) => setState(() => border = v),
                              percent: percent,
                              onProgress: (v) {
                                if (mounted) setState(() => percent = v);
                              },
                              bookmarked: selected.contains(0),
                              onBookmark: () => setState(() {
                                if (!selected.add(0)) selected.remove(0);
                              }),
                            ),
                          ]
                        : controls(l))
                    .indexed)
              SizedBox(
                height: rowHeight * heights[i],
                child: Center(child: child),
              ),
          ],
        ),
      );
      return AnxTheme(
        display: mode,
        motion: s.motion,
        dark: s.dark,
        child: ClipRRect(
          borderRadius: radius,
          child: Container(
            key: ValueKey(mode),
            decoration: BoxDecoration(
              color: mode == Display.ink
                  ? const Color(0xffffffff)
                  : s.dark
                  ? const Color(0xff1c1d22)
                  : const Color(0xffeff0f4),
              borderRadius: radius,
              border: Border.all(
                color: mode == Display.ink
                    ? (single ? s.text : const Color(0xffcccdd0))
                    : const Color(0x00000000),
              ),
            ),
            height: rows * rowHeight + (inset + 1) * 2,
            child: mode == Display.liquid
                ? GlassSample(
                    embedded: widget.embedded,
                    fallback: Stack(
                      children: [
                        content,
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: Text(
                            l.fallback,
                            style: type(11, color: s.text),
                          ),
                        ),
                      ],
                    ),
                    child: content,
                  )
                : content,
          ),
        ),
      );
    }

    Widget title(Display mode) => SizedBox(
      height: 58,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(symbols[mode.index], color: s.text, size: 18),
          const SizedBox(width: 9),
          Text(
            names[mode.index],
            style: type(17, color: s.text, weight: 650, spacing: -.45),
          ),
        ],
      ),
    );

    final header = Row(
      children: [
        if (widget.embedded)
          AnxPress(
            label: l.back,
            onTap: () => Navigator.of(context).maybePop(),
            child: SizedBox.square(
              dimension: 40,
              child: AnxLineIcon(AnxGlyph.back, color: s.text, size: 23),
            ),
          ),
        if (!widget.embedded || !narrow) ...[
          SizedBox(
            width: 32,
            height: 28,
            child: CustomPaint(painter: _Mark(s.accent, s.ink)),
          ),
          const SizedBox(width: 9),
        ],
        if (single)
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Text(
                'Anx UI',
                style: type(
                  narrow ? 19 : 23,
                  weight: 750,
                  color: s.text,
                  spacing: -.7,
                ),
              ),
            ),
          )
        else
          Text(
            'Anx UI',
            style: type(23, weight: 750, color: s.text, spacing: -.7),
          ),
        if (!single) ...[
          Container(
            width: 1,
            height: 18,
            color: s.track,
            margin: const EdgeInsets.symmetric(horizontal: 16),
          ),
          Text(l.gallery, style: type(15, color: s.secondary)),
        ],
        if (!single) const Spacer(),
        AnxPress(
          label: l.reset,
          onTap: reset,
          radius: 24,
          child: SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  AnxLineIcon(AnxGlyph.refresh, size: 17, color: s.secondary),
                  if (!single) ...[
                    const SizedBox(width: 7),
                    Text(l.reset, style: type(14, color: s.secondary)),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (!s.ink)
          AnxPress(
            label: dark ? l.light : l.dark,
            onTap: () => setState(() => dark = !dark),
            radius: 23,
            child: SizedBox.square(
              dimension: 44,
              child: AnxLineIcon(
                dark ? AnxGlyph.sun : AnxGlyph.moon,
                size: 19,
                color: s.text,
              ),
            ),
          ),
        Container(
          width: 1,
          height: 19,
          color: s.line,
          margin: EdgeInsets.symmetric(horizontal: narrow ? 7 : 16),
        ),
        AnxSwitch(
          label: reduced && !single ? l.reduced : l.motion,
          value: s.motion,
          onChanged: s.ink || reduced
              ? null
              : (v) => setState(() => motion = v),
        ),
      ],
    );

    return ColoredBox(
      color: s.ink ? s.panel : s.canvas,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              pad,
              narrow ? 14 : 26,
              pad,
              (narrow ? 14 : 26) + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: single ? 472 : 1104),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  header,
                  SizedBox(height: narrow ? 14 : 22),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 410),
                      child: AnxSegments(
                        options: [
                          for (final name in [
                            l.controls,
                            l.surfaces,
                            l.lists,
                            l.interactions,
                          ])
                            (label: name, child: Text(name)),
                        ],
                        selected: tab,
                        onChanged: (i) => setState(() {
                          FocusManager.instance.primaryFocus?.unfocus();
                          toaster.currentState?.clear();
                          tab = i;
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (single) ...[
                    AnxSegments(
                      options: [
                        for (final name in names)
                          (
                            label: name,
                            child: Text(
                              name,
                              style: const TextStyle(letterSpacing: -.3),
                            ),
                          ),
                      ],
                      selected: shown.index,
                      onChanged: (i) =>
                          setState(() => shown = Display.values[i]),
                    ),
                    const SizedBox(height: 16),
                  ] else
                    Container(height: 1, color: s.line),
                  if (!single) const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: narrow ? 68 : 112,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(height: (single ? 0 : 58) + inset + 1),
                            for (final (i, label) in labels.indexed)
                              SizedBox(
                                height: rowHeight * heights[i],
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(label, style: caption),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      for (final mode in single ? [shown] : Display.values) ...[
                        if (!single && mode.index > 0)
                          const SizedBox(width: 20),
                        Expanded(
                          child: Column(
                            children: [if (!single) title(mode), samples(mode)],
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _messageDemo(Strings l, Display mode) => Builder(
    builder: (context) {
      final s = AnxTheme.of(context);
      return SizedBox(
        width: 176,
        child: AnxPress(
          label: l.tryStack,
          radius: 24,
          onTap: () {
            final id = nextBookmark++;
            final chapters = l.chapterNames.split(',');
            setState(() {
              bookmarks++;
              messageMode = mode;
            });
            toaster.currentState!.show(
              '${l.bookmarkAdded} · ${chapters[id % chapters.length]}',
              icon: AnxGlyph.bookmark,
              undo: () => setState(() => bookmarks--),
            );
          },
          child: AnxSurface(
            finish: Finish.primary,
            child: SizedBox(
              height: 46,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnxLineIcon(
                        AnxGlyph.notifications,
                        color: s.onAccent,
                        size: 19,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l.tryStack,
                        style: type(15, weight: 600, color: s.onAccent),
                      ),
                      Container(
                        width: 1,
                        height: 15,
                        color: s.onAccent.withValues(alpha: .45),
                        margin: const EdgeInsets.symmetric(horizontal: 11),
                      ),
                      AnxNumber(
                        bookmarks,
                        style: type(15, weight: 680, color: s.onAccent),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  List<Widget> controls(Strings l) {
    final tools = [l.bookmark, l.note, l.listen];
    const icons = [AnxGlyph.bookmark, AnxGlyph.edit, AnxGlyph.headphones];
    return [
      SizedBox(
        width: 172,
        child: AnxButton(
          label: added ? l.added : l.add,
          glyph: added ? AnxGlyph.check : AnxGlyph.add,
          selected: added,
          onTap: () => setState(() => added = !added),
        ),
      ),
      SizedBox(
        width: 172,
        child: AnxButton(
          label: read ? l.done : l.read,
          glyph: read ? AnxGlyph.check : AnxGlyph.book,
          style: AnxButtonStyle.secondary,
          selected: read,
          onTap: () => setState(() => read = !read),
        ),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, icon) in icons.indexed) ...[
            if (i > 0) const SizedBox(width: 14),
            AnxButton(
              label: tools[i],
              glyph: icon,
              style: AnxButtonStyle.icon,
              selected: selected.contains(i),
              onTap: () => setState(() {
                if (!selected.add(i)) selected.remove(i);
              }),
            ),
          ],
        ],
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 228),
          child: Row(
            children: [
              Expanded(
                child: AnxSlider(
                  label: l.slider,
                  value: percent,
                  divisions: 100,
                  format: _percentage,
                  onChanged: (v) => setState(() => percent = v),
                ),
              ),
              SizedBox(
                width: 50,
                child: Builder(
                  builder: (context) => FittedBox(
                    alignment: Alignment.centerRight,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _percentage(percent),
                      style: type(
                        14,
                        weight: 600,
                        color: AnxTheme.of(context).text,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnxSwitch(
            label: l.first,
            compact: true,
            value: first,
            onChanged: (v) => setState(() => first = v),
          ),
          const SizedBox(width: 22),
          AnxSwitch(
            label: l.second,
            compact: true,
            value: second,
            onChanged: (v) => setState(() => second = v),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SizedBox(
          width: 206,
          child: AnxSegments(
            options: [
              (label: l.left, child: const AnxLineIcon(AnxGlyph.alignLeft)),
              (label: l.center, child: const AnxLineIcon(AnxGlyph.alignCenter)),
              (label: l.right, child: const AnxLineIcon(AnxGlyph.alignRight)),
            ],
            selected: alignment,
            onChanged: (i) => setState(() => alignment = i),
          ),
        ),
      ),
      AnxStepper(
        value: count.toString(),
        decrease: l.decrease,
        increase: l.increase,
        onDecrease: count > 0 ? () => setState(() => count--) : null,
        onIncrease: count < 99 ? () => setState(() => count++) : null,
      ),
      _extraSamples(l, 0),
      _extraSamples(l, 1),
      _extraSamples(l, 2),
    ];
  }

  // Shelf tags, book-detail rating, and sync/font download progress are
  // already part of Anx Reader. These controls use only local sample state.
  Widget _extraSamples(Strings l, int sample) => Builder(
    builder: (context) {
      final s = AnxTheme.of(context);
      if (sample == 0) {
        return AnxPress(
          label: l.fiction,
          selected: fiction,
          radius: 24,
          onTap: () => setState(() => fiction = !fiction),
          child: AnxSurface(
            finish: fiction ? Finish.handle : Finish.inset,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(l.fiction, style: type(14, color: s.text)),
            ),
          ),
        );
      }
      if (sample == 1) {
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Row(
            children: [
              for (var i = 1; i <= 5; i++)
                Expanded(
                  child: AnxPress(
                    label: '${l.rating} $i/5',
                    selected: i == rating,
                    onTap: () => setState(() => rating = i),
                    child: SizedBox(
                      height: 44,
                      child: Center(
                        child: CustomPaint(
                          size: const Size.square(18),
                          painter: _RatingStar(
                            filled: i <= rating,
                            color: i <= rating ? s.accent : s.secondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      }
      return Semantics(
        label: l.download,
        value: _percentage(percent),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          // The neutral rail must keep its width even when the value is zero.
          child: SizedBox(
            key: const ValueKey('previewDownloadTrack'),
            width: 170,
            height: 6,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ColoredBox(
                color: s.track,
                child: FractionallySizedBox(
                  widthFactor: percent / 100,
                  alignment: AlignmentDirectional.centerStart,
                  child: ColoredBox(
                    key: const ValueKey('previewDownloadFill'),
                    color: s.accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  String _percentage(int value) => '$value%';
}

// Standalone preview and embedded developer page share hardware-independent
// vector stars; no dependency on the app's Material icon font.
class _RatingStar extends CustomPainter {
  const _RatingStar({required this.filled, required this.color});
  final bool filled;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    final center = size.center(Offset.zero);
    for (var i = 0; i < 10; i++) {
      final angle = i * math.pi / 5 - math.pi / 2;
      final radius = size.shortestSide * (i.isEven ? .45 : .21);
      final x = center.dx + math.cos(angle) * radius;
      final y = center.dy + math.sin(angle) * radius;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.5
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RatingStar oldDelegate) =>
      color != oldDelegate.color || filled != oldDelegate.filled;
}

class _Mark extends CustomPainter {
  const _Mark(this.color, this.ink);
  final Color color;
  final bool ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 36, size.height / 32);
    final paint = Paint()..color = color;
    canvas.drawPath(
      Path()
        ..moveTo(0, 30)
        ..lineTo(10, 2)
        ..lineTo(18, 2)
        ..lineTo(8, 30)
        ..close()
        ..moveTo(18, 30)
        ..lineTo(28, 2)
        ..lineTo(36, 2)
        ..lineTo(26, 30)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(10, 2)
        ..lineTo(18, 2)
        ..lineTo(26, 30)
        ..lineTo(18, 30)
        ..close(),
      paint
        ..color = ink
            ? color
            : Color.lerp(color, const Color(0xffffffff), .42)!,
    );
  }

  @override
  bool shouldRepaint(_Mark old) => color != old.color || ink != old.ink;
}
