import 'dart:ui' show ImageFilter;
import 'package:flutter/widgets.dart';
import '../anx_ui.dart';
import '../cover.dart';
import '../l10n/generated/strings.dart';
import '../widgets/theme.dart' show type, AnxTween;
import 'design.dart';

class StudyHeader extends StatelessWidget {
  const StudyHeader({super.key, required this.onStyle, required this.actions});
  final ValueChanged<StudyStyle> onStyle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    final names = [l.studyPaper, l.studySpace, l.studyLight];
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          if (Navigator.canPop(context))
            PageAction(
              AnxGlyph.back,
              l.back,
              () => Navigator.maybePop(context),
            ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 265),
                child: Row(
                  children: [
                    for (final style in StudyStyle.values)
                      Expanded(
                        child: AnxPress(
                          key: ValueKey('style-${style.name}'),
                          label: names[style.index],
                          selected: s.study == style,
                          onTap: () => onStyle(style),
                          child: AnxTween(
                            s.study == style ? 1 : 0,
                            (t) => SizedBox(
                              height: 46,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox(height: 7),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        names[style.index],
                                        style: type(
                                          14,
                                          color: Color.lerp(
                                            s.secondary,
                                            s.text,
                                            t,
                                          ),
                                          weight: (500 + 200 * t).round(),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Container(
                                    height: 2,
                                    width: 18 * t,
                                    color: s.accent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class StudyBackground extends StatelessWidget {
  const StudyBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (s.luminous) ...[
          for (final (center, color) in [
            (const Alignment(-.98, -1), const Color(0xff8ecbcc)),
            (const Alignment(1, -.8), const Color(0xffac99ed)),
            (const Alignment(.7, 1.2), const Color(0xff9abee9)),
          ])
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: center,
                  radius: 1.18,
                  colors: [
                    color.withValues(alpha: s.dark ? .18 : .38),
                    color.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
        ],
        child,
      ],
    );
  }
}

class StudyNavigation extends StatelessWidget {
  const StudyNavigation({
    super.key,
    required this.current,
    required this.onSelect,
  });
  final ReaderPage current;
  final ValueChanged<ReaderPage> onSelect;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    final destinations = [
      ('shelf', l.library, AnxGlyph.shelf),
      ('statistics', l.navStats, AnxGlyph.bars),
      ('settings', l.preferences, AnxGlyph.settings),
      ('controls', l.studyControls, AnxGlyph.layers),
    ];
    final radius = s.corners(32);
    final bar = Row(
      children: [
        for (final (i, (id, label, icon)) in destinations.indexed)
          Expanded(
            child: AnxPress(
              key: ValueKey('tab-$id'),
              label: label,
              selected: current.index == i,
              onTap: () => onSelect(ReaderPage.values[i]),
              child: AnxTween(current.index == i ? 1 : 0, (t) {
                final color = Color.lerp(s.secondary, s.accent, t)!;
                return SizedBox(
                  height: 58,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Transform.translate(
                        offset: Offset(0, -1.5 * t),
                        child: AnxLineIcon(
                          icon,
                          color: color,
                          strokeWidth: 1.55 + .55 * t,
                          size: 22,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: type(
                              11.5,
                              color: color,
                              weight: (510 + 190 * t).round(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
      ],
    );
    if (!s.luminous) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: s.ink ? s.text : s.text.withValues(alpha: .14),
              width: s.ink ? 1 : .6,
            ),
          ),
        ),
        child: bar,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            s.canvas.withValues(alpha: 0),
            s.canvas.withValues(alpha: .55),
            s.canvas,
          ],
          stops: const [0, .64, 1],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            enabled: s.motion,
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: s.panel.withValues(alpha: s.dark ? .82 : .80),
                borderRadius: radius,
                border: Border.all(
                  color: const Color(
                    0xffffffff,
                  ).withValues(alpha: s.dark ? .2 : .85),
                ),
              ),
              child: bar,
            ),
          ),
        ),
      ),
    );
  }
}

/// A live sample driven by the same book, preferences and routes as the shelf.
class StudyControls extends StatelessWidget {
  const StudyControls({super.key, required this.openBook});
  final ValueChanged<int> openBook;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    final l = Strings.of(context);
    final id = d.readOrder.first;
    final saved = d.saved.contains(id);
    Widget toggle(String title, bool value, ValueChanged<bool>? onChanged) =>
        Row(
          children: [
            Expanded(
              child: Text(title, style: type(15, color: s.text)),
            ),
            AnxSwitch(
              label: title,
              value: value,
              compact: true,
              onChanged: onChanged,
            ),
          ],
        );
    return ListView(
      padding: EdgeInsets.fromLTRB(
        d.margin,
        20,
        d.margin,
        s.luminous ? 105 : 40,
      ),
      children: [
        Row(
          children: [
            SizedBox(width: 54, child: BookJacket(id)),
            const SizedBox(width: 17),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bookTitle(l, id), style: s.heading(23)),
                  Text(bookAuthor(l, id), style: type(14, color: s.secondary)),
                ],
              ),
            ),
            PageAction(
              saved ? AnxGlyph.bookmarkFilled : AnxGlyph.bookmark,
              saved ? l.removeSaved : l.saveBook,
              () => d.change(() {
                if (!d.saved.add(id)) d.saved.remove(id);
              }),
              active: saved,
            ),
          ],
        ),
        const SizedBox(height: 24),
        Container(
          constraints: const BoxConstraints(minHeight: 116),
          alignment: AlignmentDirectional.centerStart,
          padding: s.paper
              ? const EdgeInsets.symmetric(vertical: 16)
              : const EdgeInsets.all(20),
          decoration: BoxDecoration(
            border: s.paper
                ? Border.symmetric(
                    horizontal: BorderSide(
                      color: s.text.withValues(alpha: s.ink ? 1 : .28),
                    ),
                  )
                : null,
            borderRadius: s.paper ? null : s.corners(22),
            color: s.paper
                ? null
                : s.ink
                ? s.panel
                : s.airy
                ? s.tint(.045)
                : s.panel.withValues(alpha: .57),
          ),
          child: Text(
            l.sampleSentence,
            style: s
                .heading(d.fontSize.toDouble(), weight: 450)
                .copyWith(height: 1.85, letterSpacing: .25),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(l.fontSize, style: type(15, color: s.text)),
            ),
            AnxNumber(d.fontSize, style: type(16, weight: 650, color: s.text)),
          ],
        ),
        AnxSlider(
          label: l.fontSize,
          value: d.fontSize - 14,
          divisions: 14,
          format: (v) => '${v + 14}',
          onChanged: (v) => d.change(() => d.fontSize = v + 14),
        ),
        const SizedBox(height: 10),
        choices(
          [l.viewGrid, l.viewList],
          d.grid ? 0 : 1,
          (i) => d.change(() => d.grid = i == 0),
        ),
        const SizedBox(height: 15),
        toggle(l.showAuthors, d.authors, (v) => d.change(() => d.authors = v)),
        toggle(
          l.showProgress,
          d.progress,
          (v) => d.change(() => d.progress = v),
        ),
        toggle(
          l.motion,
          s.motion,
          s.ink || MediaQuery.disableAnimationsOf(context)
              ? null
              : (v) => d.change(() => d.motion = v),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: AnxButton(
                label: l.resume,
                glyph: AnxGlyph.book,
                onTap: () => openBook(id),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AnxButton(
                label: l.listen,
                style: AnxButtonStyle.secondary,
                glyph: d.narration ? AnxGlyph.check : AnxGlyph.headphones,
                selected: d.narration,
                onTap: () => d.change(() => d.narration = !d.narration),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class StudyResume extends StatelessWidget {
  const StudyResume({super.key, required this.index, required this.onTap});
  final int index;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final l = Strings.of(context);
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    final pct = d.readings[index];
    final name = bookTitle(l, index);
    return AnxPress(
      label: '$name · $pct%',
      onTap: onTap,
      radius: 26,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(21, 13, 23, 13),
        decoration: BoxDecoration(
          borderRadius: s.corners(26),
          gradient: LinearGradient(
            colors: [
              s.panel.withValues(alpha: .78),
              s.panel.withValues(alpha: .38),
            ],
          ),
          border: Border.all(color: s.panel.withValues(alpha: .85)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AnxLineIcon(AnxGlyph.book, size: 16, color: s.accent),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          l.resume,
                          style: type(13, color: s.accent, weight: 610),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: s.heading(22),
                  ),
                  if (d.authors)
                    Text(
                      bookAuthor(l, index),
                      style: type(13, color: s.secondary),
                    ),
                  if (d.progress) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: ReadingBar(pct / 100, height: 3)),
                        const SizedBox(width: 10),
                        Text('$pct%', style: type(12, color: s.secondary)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 24),
            Transform.rotate(
              angle: .082,
              child: SizedBox(width: 70, child: BookJacket(index)),
            ),
          ],
        ),
      ),
    );
  }
}

class StudySettings extends StatelessWidget {
  const StudySettings({
    super.key,
    required this.themeMode,
    required this.sync,
    required this.more,
    required this.about,
    required this.appearance,
  });
  final Widget themeMode, sync, more, about, appearance;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final d = PageScope.of(context);
    final l = Strings.of(context);
    Widget toggle(
      AnxGlyph glyph,
      String label,
      bool value,
      ValueChanged<bool>? change,
    ) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          AnxLineIcon(glyph, size: 21, strokeWidth: 1.55, color: s.text),
          const SizedBox(width: 17),
          Expanded(
            child: Text(label, style: type(16, color: s.text, weight: 490)),
          ),
          AnxSwitch(
            label: label,
            value: value,
            compact: true,
            onChanged: change,
          ),
        ],
      ),
    );
    Widget group(List<Widget> rows) => Container(
      padding: s.luminous
          ? const EdgeInsets.symmetric(horizontal: 17, vertical: 4)
          : EdgeInsets.zero,
      decoration: s.luminous
          ? BoxDecoration(
              color: s.panel.withValues(alpha: .62),
              borderRadius: s.corners(22),
              border: Border.all(color: s.panel.withValues(alpha: .72)),
            )
          : null,
      child: Column(
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0 && !s.airy)
              Container(
                height: s.ink ? 1 : .65,
                color: s.text.withValues(alpha: s.ink ? 1 : .13),
                margin: const EdgeInsetsDirectional.only(start: 38),
              ),
            row,
          ],
        ],
      ),
    );
    final divider = Container(
      height: s.ink ? 1 : .75,
      color: s.text.withValues(alpha: s.ink ? 1 : .19),
    );
    return ListView(
      padding: EdgeInsets.fromLTRB(
        d.margin,
        14,
        d.margin,
        s.luminous ? 105 : 36,
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'Anx',
                  style: s
                      .heading(s.paper ? 59 : 48)
                      .copyWith(letterSpacing: -2.6),
                ),
              ),
            ),
            SizedBox(
              width: 100,
              height: 64,
              child: CustomPaint(painter: _Leaves(s.accent, s.paper, s.ink)),
            ),
          ],
        ),
        if (s.paper) divider,
        const SizedBox(height: 26),
        themeMode,
        const SizedBox(height: 22),
        group([
          appearance,
          toggle(
            AnxGlyph.animation,
            l.motion,
            s.motion,
            s.ink || MediaQuery.disableAnimationsOf(context)
                ? null
                : (v) => d.change(() => d.motion = v),
          ),
          toggle(
            AnxGlyph.headphones,
            l.narration,
            d.narration,
            (v) => d.change(() => d.narration = v),
          ),
          toggle(
            AnxGlyph.spark,
            l.assistant,
            d.assistant,
            (v) => d.change(() => d.assistant = v),
          ),
        ]),
        SizedBox(height: s.luminous ? 16 : 20),
        if (!s.luminous) divider,
        if (!s.luminous) const SizedBox(height: 10),
        group([sync, more, about]),
      ],
    );
  }
}

/// The two fans share a spine, like the edges of the sample jackets.
class _Leaves extends CustomPainter {
  const _Leaves(this.color, this.paper, this.ink);
  final Color color;
  final bool paper, ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height * .83);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = paper ? 1.1 : 1.65
      ..strokeCap = StrokeCap.round;
    for (final side in [-1, 1]) {
      canvas.save();
      canvas.scale(side.toDouble(), 1);
      for (int i = 0; i <= 8; i++) {
        final t = i / 8;
        pen.color = color.withValues(alpha: ink ? 1 : 1 - .64 * t);
        canvas.drawPath(
          Path()
            ..moveTo(1, -1)
            ..quadraticBezierTo(
              12 + 12 * t,
              -18 + 15 * t,
              12 + 33 * t,
              -48 + 41 * t,
            ),
          pen,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Leaves old) =>
      old.color != color || old.paper != paper || old.ink != ink;
}
