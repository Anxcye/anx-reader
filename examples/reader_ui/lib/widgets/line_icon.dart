import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Original Anx line symbols on a 24-unit drawing grid.
enum AnxGlyph {
  back,
  forward,
  search,
  add,
  remove,
  close,
  check,
  more,
  book,
  shelf,
  bookmark,
  note,
  headphones,
  sliders,
  download,
  refresh,
  tag,
  star,
  settings,
  contents,
  clock,
  grid,
  list,
  chart,
  spark,
  heart,
  moon,
  sun,
  edit,
  trash,
  copy,
  share,
  cloud,
  upload,
  play,
  pause,
  stop,
  next,
  previous,
  timer,
  type,
  translate,
  quote,
  alignLeft,
  alignCenter,
  alignRight,
  alignJustify,
  info,
  alert,
  done,
  filter,
  sort,
  calendar,
  message,
  send,
  eye,
  palette,
  expand,
  collapse,
  menu,
  left,
  right,
  up,
  down,
  moreVertical,
  handle,
  openExternal,
  jumpLeft,
  jumpRight,
  jumpTop,
  jumpBottom,
  toEnd,
  width,
  height,
  swap,
  swipe,
  bookmarkDone,
  highlight,
  lightbulb,
  thinking,
  column,
  split,
  edge,
  indent,
  bold,
  underline,
  heading,
  fontFile,
  lineWeight,
  subtitles,
  playCircle,
  pauseCircle,
  stopCircle,
  timerOff,
  addCircle,
  cancel,
  erase,
  clearAll,
  link,
  save,
  file,
  document,
  folders,
  picture,
  addPicture,
  database,
  layers,
  tree,
  cloudDone,
  cloudDown,
  cloudUp,
  offline,
  globe,
  http,
  wifi,
  findWifi,
  hotspot,
  usage,
  person,
  female,
  male,
  fingerprint,
  shield,
  privacy,
  verified,
  keyOff,
  hidden,
  block,
  notifications,
  trophy,
  streak,
  award,
  bars,
  timeline,
  mosaic,
  compare,
  contrast,
  autoLight,
  animation,
  battery,
  vibration,
  target,
  restore,
  update,
  help,
  error,
  circle,
  disc,
  detail,
  bug,
  wrench,
  calculator,
  code,
  codeOff,
  data,
  developer,
  table,
  removeCircle,
  skip,
  volume,
  exportFile,
  sync,
  starFilled,
  bookmarkFilled,
}

/// An independent preference scope, inherited even through nested material
/// themes, dialogs and overlay routes. Explicit glyph-specific weights retain
/// their relative emphasis when the global preference changes.
class AnxIconStrokeTheme extends InheritedWidget {
  const AnxIconStrokeTheme({
    super.key,
    required this.strokeWidth,
    required super.child,
  }) : assert(strokeWidth >= minWidth && strokeWidth <= maxWidth);

  static const double defaultWidth = 1.75;
  static const double minWidth = 1;
  static const double maxWidth = 2.5;
  static const int divisions = 6;

  final double strokeWidth;

  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AnxIconStrokeTheme>()
          ?.strokeWidth ??
      defaultWidth;

  static double normalize(double value) {
    if (!value.isFinite) return defaultWidth;
    return value.clamp(minWidth, maxWidth).toDouble();
  }

  static double resolve(BuildContext context, double localWidth) =>
      (localWidth + of(context) - defaultWidth).clamp(.75, 3).toDouble();

  @override
  bool updateShouldNotify(AnxIconStrokeTheme oldWidget) =>
      oldWidget.strokeWidth != strokeWidth;
}

/// Vector icon with no font, image asset, or external renderer.
///
/// Color and size follow [IconTheme] unless overridden. Add a semantic label
/// for standalone meaning; omit it inside an already labeled control.
class AnxLineIcon extends StatelessWidget {
  const AnxLineIcon(
    this.glyph, {
    super.key,
    this.size,
    this.strokeWidth = AnxIconStrokeTheme.defaultWidth,
    this.color,
    this.semanticLabel,
  }) : assert(size == null || (size > 0 && size < double.infinity)),
       assert(strokeWidth >= 0.75 && strokeWidth <= 3);

  final AnxGlyph glyph;
  final double? size;
  final double strokeWidth;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final pixels = size ?? theme.size ?? 24;
    final strokeColor = color ?? theme.color ?? const Color(0xff16181d);
    final opacity = theme.opacity ?? 1;
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    // A larger hit target must not stretch the painted symbol.
    final icon = Center(
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox.square(
        dimension: pixels,
        child: CustomPaint(
          painter: _GlyphPainter(
            glyph,
            AnxIconStrokeTheme.resolve(context, strokeWidth),
            strokeColor.withValues(alpha: strokeColor.a * opacity),
            rtl && (glyph == AnxGlyph.back || glyph == AnxGlyph.forward),
          ),
        ),
      ),
    );
    final label = semanticLabel;
    return label == null
        ? ExcludeSemantics(child: icon)
        : Semantics(label: label, image: true, child: icon);
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.weight, this.color, this.mirror);
  final AnxGlyph glyph;
  final double weight;
  final Color color;
  final bool mirror;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / 24);
    if (mirror) {
      canvas.translate(24, 0);
      canvas.scale(-1, 1);
    }
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = weight
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    void path(Path p) {
      if (glyph == AnxGlyph.starFilled || glyph == AnxGlyph.bookmarkFilled) {
        canvas.drawPath(p, fill);
      }
      canvas.drawPath(p, stroke);
    }

    void lines(List<(double, double)> points, {bool close = false}) {
      final p = Path()..moveTo(points.first.$1, points.first.$2);
      for (final (x, y) in points.skip(1)) {
        p.lineTo(x, y);
      }
      if (close) p.close();
      path(p);
    }

    void ring(double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, stroke);
    void dot(double x, double y) =>
        canvas.drawCircle(Offset(x, y), weight * .61, fill);
    void box(double x, double y, double w, double h, [double r = 2]) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          stroke,
        );

    void cloudOutline() {
      path(
        Path()
          ..moveTo(8, 18.6)
          ..cubicTo(2.2, 18.6, 2, 10.5, 7, 10)
          ..cubicTo(8, 3.5, 17, 3.5, 17.5, 11)
          ..cubicTo(21.7, 11.4, 21.6, 18.6, 17, 18.6)
          ..close(),
      );
    }

    void cloudTransfer() {
      path(
        Path()
          ..moveTo(6.5, 16)
          ..cubicTo(2.5, 15.6, 2.5, 9.5, 7, 9)
          ..cubicTo(8, 2.4, 17, 2.4, 17.5, 9)
          ..cubicTo(22, 10, 21, 16, 17.5, 16),
      );
    }

    void shieldOutline() {
      path(
        Path()
          ..moveTo(12, 3.5)
          ..lineTo(19, 6)
          ..lineTo(19, 11)
          ..quadraticBezierTo(19, 17, 12, 20.5)
          ..quadraticBezierTo(5, 17, 5, 11)
          ..lineTo(5, 6)
          ..close(),
      );
    }

    switch (glyph) {
      case AnxGlyph.back:
        lines([(10, 5), (3, 12), (10, 19)]);
        lines([(3, 12), (21, 12)]);
      case AnxGlyph.forward:
        lines([(14, 5), (21, 12), (14, 19)]);
        lines([(3, 12), (21, 12)]);
      case AnxGlyph.search:
        ring(10.5, 10.5, 6);
        lines([(15, 15), (20.4, 20.4)]);
      case AnxGlyph.add:
        lines([(5, 12), (19, 12)]);
        lines([(12, 5), (12, 19)]);
      case AnxGlyph.remove:
        lines([(5, 12), (19, 12)]);
      case AnxGlyph.close:
        lines([(6, 6), (18, 18)]);
        lines([(18, 6), (6, 18)]);
      case AnxGlyph.check:
        lines([(4.5, 12.5), (9.3, 17), (19.5, 6.5)]);
      case AnxGlyph.more:
        for (final x in [5.0, 12.0, 19.0]) {
          dot(x, 12);
        }
      case AnxGlyph.book:
        path(
          Path()
            ..moveTo(12, 6)
            ..cubicTo(9, 4, 6.5, 4, 3.5, 4.5)
            ..lineTo(3.5, 18)
            ..cubicTo(7, 17.6, 9, 17.8, 12, 19.5)
            ..cubicTo(15, 17.8, 17, 17.6, 20.5, 18)
            ..lineTo(20.5, 4.5)
            ..cubicTo(17.5, 4, 15, 4, 12, 6)
            ..close(),
        );
        lines([(12, 6), (12, 19.1)]);
      case AnxGlyph.shelf:
        lines([(3.5, 20), (20.5, 20)]);
        box(4.5, 5, 5, 15, 1.2);
        path(
          Path()
            ..moveTo(13, 6)
            ..quadraticBezierTo(13, 5, 14, 4.8)
            ..lineTo(16.7, 4.3)
            ..quadraticBezierTo(17.7, 4.2, 18, 5.3)
            ..lineTo(20.4, 18.8)
            ..lineTo(15.5, 19.7)
            ..close(),
        );
      case AnxGlyph.bookmark:
      case AnxGlyph.bookmarkFilled:
        path(
          Path()
            ..moveTo(6, 20)
            ..lineTo(6, 5.5)
            ..quadraticBezierTo(6, 4, 7.5, 4)
            ..lineTo(16.5, 4)
            ..quadraticBezierTo(18, 4, 18, 5.5)
            ..lineTo(18, 20)
            ..lineTo(12, 16)
            ..close(),
        );
      case AnxGlyph.note:
        path(
          Path()
            ..moveTo(6, 3.5)
            ..lineTo(14, 3.5)
            ..lineTo(19, 8.5)
            ..lineTo(19, 18.5)
            ..quadraticBezierTo(19, 20.5, 17, 20.5)
            ..lineTo(7, 20.5)
            ..quadraticBezierTo(5, 20.5, 5, 18.5)
            ..lineTo(5, 5)
            ..quadraticBezierTo(5, 3.5, 6, 3.5)
            ..close(),
        );
        lines([(14, 4), (14, 8.5), (18.5, 8.5)]);
        lines([(8.5, 12), (15.5, 12)]);
        lines([(8.5, 16), (13, 16)]);
      case AnxGlyph.headphones:
        path(
          Path()
            ..moveTo(4.5, 14)
            ..lineTo(4.5, 11.5)
            ..cubicTo(4.5, 1.5, 19.5, 1.5, 19.5, 11.5)
            ..lineTo(19.5, 14),
        );
        box(4, 13, 4.5, 6.5, 1.6);
        box(15.5, 13, 4.5, 6.5, 1.6);
      case AnxGlyph.sliders:
        lines([(4, 6), (8, 6)]);
        lines([(12, 6), (20, 6)]);
        ring(10, 6, 1.95);
        lines([(4, 12), (13, 12)]);
        lines([(17, 12), (20, 12)]);
        ring(15, 12, 1.95);
        lines([(4, 18), (8, 18)]);
        lines([(12, 18), (20, 18)]);
        ring(10, 18, 1.95);
      case AnxGlyph.download:
        lines([(12, 3.5), (12, 14.5)]);
        lines([(7.5, 10), (12, 14.5), (16.5, 10)]);
        path(
          Path()
            ..moveTo(4, 15)
            ..lineTo(4, 18.5)
            ..quadraticBezierTo(4, 20, 5.5, 20)
            ..lineTo(18.5, 20)
            ..quadraticBezierTo(20, 20, 20, 18.5)
            ..lineTo(20, 15),
        );
      case AnxGlyph.refresh:
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 12), radius: 7.7),
          math.pi * .85,
          -math.pi * 1.67,
          false,
          stroke,
        );
        lines([(5, 3.6), (5, 8.2), (9.6, 8.2)]);
      case AnxGlyph.tag:
        lines([
          (4, 4.5),
          (12, 4.5),
          (20.5, 13),
          (13, 20.5),
          (4, 12),
        ], close: true);
        dot(8.2, 8.5);
      case AnxGlyph.star:
      case AnxGlyph.starFilled:
        angles(5, [8.9, 4.1], -math.pi / 2, lines);
      case AnxGlyph.settings:
        angles(8, [8.4, 8.4, 6.8, 6.8], -math.pi / 2 - math.pi / 16, lines);
        ring(12, 12, 2.65);
      case AnxGlyph.contents:
        for (final y in [6.0, 12.0, 18.0]) {
          dot(5, y);
          lines([(9.5, y), (20, y)]);
        }
      case AnxGlyph.clock:
        ring(12, 12, 8.3);
        lines([(12, 7), (12, 12), (15.7, 14.4)]);
      case AnxGlyph.grid:
        for (final x in [4.0, 14.0]) {
          for (final y in [4.0, 14.0]) {
            box(x, y, 6, 6, 1.9);
          }
        }
      case AnxGlyph.list:
        for (final y in [4.0, 14.0]) {
          box(4, y, 5, 6, 1.5);
          lines([(12, y + 1), (20, y + 1)]);
          lines([(12, y + 5), (17, y + 5)]);
        }
      case AnxGlyph.chart:
        path(
          Path()
            ..moveTo(4, 4)
            ..lineTo(4, 17)
            ..quadraticBezierTo(4, 20, 7, 20)
            ..lineTo(20, 20),
        );
        lines([(8, 13), (12, 9), (15, 11), (20, 5)]);
      case AnxGlyph.spark:
        for (final (x, y, r) in [(10.0, 13.5, 6.6), (17.5, 6.5, 2.9)]) {
          path(
            Path()
              ..moveTo(x, y - r)
              ..quadraticBezierTo(x + .7, y - .7, x + r, y)
              ..quadraticBezierTo(x + .7, y + .7, x, y + r)
              ..quadraticBezierTo(x - .7, y + .7, x - r, y)
              ..quadraticBezierTo(x - .7, y - .7, x, y - r)
              ..close(),
          );
        }
      case AnxGlyph.heart:
        path(
          Path()
            ..moveTo(12, 20)
            ..cubicTo(10, 18.5, 3.6, 13.8, 3.6, 9)
            ..cubicTo(3.6, 3.5, 9.8, 3.1, 12, 7)
            ..cubicTo(14.2, 3.1, 20.4, 3.5, 20.4, 9)
            ..cubicTo(20.4, 13.8, 14, 18.5, 12, 20)
            ..close(),
        );
      case AnxGlyph.moon:
        path(
          Path()
            ..moveTo(10.7, 4)
            ..cubicTo(1, 5, 1, 20, 12, 20)
            ..quadraticBezierTo(18, 20, 20, 13.5)
            ..cubicTo(14, 16, 8, 10, 10.7, 4)
            ..close(),
        );
      case AnxGlyph.sun:
        ring(12, 12, 4.1);
        for (int i = 0; i < 8; i++) {
          final a = math.pi * i / 4;
          lines([
            for (final d in [7.0, 8.8])
              (12 + math.cos(a) * d, 12 + math.sin(a) * d),
          ]);
        }
      case AnxGlyph.edit:
        path(
          Path()
            ..moveTo(4, 20)
            ..lineTo(5, 15)
            ..lineTo(15.5, 4.5)
            ..quadraticBezierTo(17, 3, 18.5, 4.5)
            ..lineTo(19.5, 5.5)
            ..quadraticBezierTo(21, 7, 19.5, 8.5)
            ..lineTo(9, 19)
            ..close(),
        );
        lines([(13.8, 6.2), (17.8, 10.2)]);
      case AnxGlyph.trash:
        lines([(3.5, 6.5), (20.5, 6.5)]);
        lines([(9, 6), (9.5, 3.8), (14.5, 3.8), (15, 6)]);
        path(
          Path()
            ..moveTo(6, 7)
            ..lineTo(7, 18)
            ..quadraticBezierTo(7.2, 20.5, 10, 20.5)
            ..lineTo(14, 20.5)
            ..quadraticBezierTo(16.8, 20.5, 17, 18)
            ..lineTo(18, 7),
        );
        lines([(12, 10.5), (12, 16)]);
      case AnxGlyph.copy:
        box(9, 9, 11, 11, 2.7);
        path(
          Path()
            ..moveTo(5.4, 15)
            ..quadraticBezierTo(4, 14.6, 4, 12.5)
            ..lineTo(4, 6.5)
            ..quadraticBezierTo(4, 4, 6.5, 4)
            ..lineTo(12.5, 4)
            ..quadraticBezierTo(14.5, 4, 15, 5.4),
        );
      case AnxGlyph.share:
        ring(6, 12, 2.45);
        ring(17.5, 6, 2.45);
        ring(17.5, 18, 2.45);
        lines([(8.4, 11), (15.1, 7)]);
        lines([(8.4, 13), (15.1, 17)]);
      case AnxGlyph.cloud:
        cloudOutline();
      case AnxGlyph.upload:
        lines([(12, 4), (12, 15)]);
        lines([(7.5, 8.5), (12, 4), (16.5, 8.5)]);
        path(
          Path()
            ..moveTo(4, 14)
            ..lineTo(4, 17)
            ..quadraticBezierTo(4, 20, 7, 20)
            ..lineTo(17, 20)
            ..quadraticBezierTo(20, 20, 20, 17)
            ..lineTo(20, 14),
        );
      case AnxGlyph.play:
        path(
          Path()
            ..moveTo(6.5, 6)
            ..quadraticBezierTo(6.5, 3, 9, 4.5)
            ..lineTo(19, 10.5)
            ..quadraticBezierTo(21, 12, 19, 13.5)
            ..lineTo(9, 19.5)
            ..quadraticBezierTo(6.5, 21, 6.5, 18)
            ..close(),
        );
      case AnxGlyph.pause:
        box(5, 4.5, 5, 15, 2);
        box(14, 4.5, 5, 15, 2);
      case AnxGlyph.stop:
        box(5, 5, 14, 14, 3.4);
      case AnxGlyph.next:
        lines([(5, 5), (14, 12), (5, 19)], close: true);
        lines([(19, 5), (19, 19)]);
      case AnxGlyph.previous:
        lines([(19, 5), (10, 12), (19, 19)], close: true);
        lines([(5, 5), (5, 19)]);
      case AnxGlyph.timer:
        ring(12, 13.5, 7);
        lines([(9, 3.4), (15, 3.4)]);
        lines([(17.5, 8), (19.6, 5.9)]);
        lines([(12, 13.5), (14.8, 10.6)]);
      case AnxGlyph.type:
        lines([(3.5, 8), (3.5, 5), (14.5, 5), (14.5, 8)]);
        lines([(9, 5), (9, 19)]);
        lines([(6.7, 19), (11.3, 19)]);
        lines([(13, 11.5), (20.5, 11.5)]);
        lines([(16.75, 11.5), (16.75, 19)]);
      case AnxGlyph.translate:
        lines([(3.5, 7), (14, 7)]);
        lines([(9, 3.5), (9, 6.7)]);
        path(
          Path()
            ..moveTo(12, 7)
            ..quadraticBezierTo(11, 14, 4, 17)
            ..moveTo(5.5, 10)
            ..quadraticBezierTo(7, 13, 10, 14.5),
        );
        lines([(12, 20), (16.3, 10), (20.6, 20)]);
        lines([(13.5, 17), (19, 17)]);
      case AnxGlyph.quote:
        for (final x in [4.0, 14.0]) {
          box(x, 6, 6, 6, 1.7);
          path(
            Path()
              ..moveTo(x + 6, 10)
              ..quadraticBezierTo(x + 6, 16, x + 1, 18.5),
          );
        }
      case AnxGlyph.alignLeft:
        for (int i = 0; i < 4; i++) {
          final y = 4.8 + i * 4.8;
          lines([(4, y), (i.isEven ? 20.0 : 14.0, y)]);
        }
      case AnxGlyph.alignCenter:
        for (int i = 0; i < 4; i++) {
          final y = 4.8 + i * 4.8;
          lines([(i.isEven ? 4.0 : 7.0, y), (i.isEven ? 20.0 : 17.0, y)]);
        }
      case AnxGlyph.alignRight:
        for (int i = 0; i < 4; i++) {
          final y = 4.8 + i * 4.8;
          lines([(i.isEven ? 4.0 : 10.0, y), (20, y)]);
        }
      case AnxGlyph.alignJustify:
        for (int i = 0; i < 4; i++) {
          final y = 4.8 + i * 4.8;
          lines([(4, y), (20, y)]);
        }
      case AnxGlyph.info:
        ring(12, 12, 8.4);
        dot(12, 8);
        lines([(11, 12), (12, 12), (12, 16)]);
      case AnxGlyph.alert:
        path(
          Path()
            ..moveTo(10.5, 5)
            ..quadraticBezierTo(12, 2, 13.5, 5)
            ..lineTo(20, 17)
            ..quadraticBezierTo(21.5, 20, 18.5, 20)
            ..lineTo(5.5, 20)
            ..quadraticBezierTo(2.5, 20, 4, 17)
            ..close(),
        );
        lines([(12, 9.5), (12, 12.4)]);
        dot(12, 16);
      case AnxGlyph.done:
        ring(12, 12, 8.4);
        lines([(8, 12), (11, 15), (16.5, 9.5)]);
      case AnxGlyph.filter:
        lines([(4, 6), (20, 6)]);
        lines([(7, 12), (17, 12)]);
        lines([(10, 18), (14, 18)]);
      case AnxGlyph.sort:
        lines([(4, 5), (14, 5)]);
        lines([(4, 10), (11, 10)]);
        lines([(4, 15), (8, 15)]);
        lines([(16, 9), (16, 20)]);
        lines([(12, 16), (16, 20), (20, 16)]);
      case AnxGlyph.calendar:
        box(4, 6, 16, 14, 3);
        lines([(4, 10), (20, 10)]);
        for (final x in [8.0, 16.0]) {
          lines([(x, 3.5), (x, 7)]);
        }
        dot(9, 14);
        dot(13, 14);
      case AnxGlyph.message:
        path(
          Path()
            ..moveTo(8, 19)
            ..lineTo(4, 20.5)
            ..lineTo(5, 16)
            ..cubicTo(0, 8, 7, 4, 12, 4)
            ..cubicTo(23.6, 4, 23.5, 19.5, 12, 19.5)
            ..quadraticBezierTo(10, 19.5, 8, 19)
            ..close(),
        );
        for (final x in [8.0, 12.0, 16.0]) {
          dot(x, 12);
        }
      case AnxGlyph.send:
        path(
          Path()
            ..moveTo(4, 9)
            ..lineTo(18.4, 4)
            ..quadraticBezierTo(21, 3, 20, 5.6)
            ..lineTo(15, 20)
            ..lineTo(11, 13)
            ..close(),
        );
        lines([(11, 13), (16, 8)]);
      case AnxGlyph.eye:
        path(
          Path()
            ..moveTo(3.5, 12)
            ..cubicTo(7, 4, 17, 4, 20.5, 12)
            ..cubicTo(17, 20, 7, 20, 3.5, 12)
            ..close(),
        );
        ring(12, 12, 2.5);
      case AnxGlyph.palette:
        path(
          Path()
            ..moveTo(12, 20.5)
            ..cubicTo(1.2, 20.5, 1.2, 3.5, 12, 3.5)
            ..cubicTo(20.5, 3.5, 24, 14, 16, 14)
            ..cubicTo(10, 14, 18, 20.5, 12, 20.5)
            ..close(),
        );
        dot(7.8, 11);
        dot(11.2, 7.8);
        dot(15.8, 9);
      case AnxGlyph.expand:
        path(
          Path()
            ..moveTo(5, 9)
            ..lineTo(10.5, 14.5)
            ..quadraticBezierTo(12, 16, 13.5, 14.5)
            ..lineTo(19, 9),
        );
      case AnxGlyph.collapse:
        path(
          Path()
            ..moveTo(5, 15)
            ..lineTo(10.5, 9.5)
            ..quadraticBezierTo(12, 8, 13.5, 9.5)
            ..lineTo(19, 15),
        );
      case AnxGlyph.menu:
        for (final y in [5.5, 12.0, 18.5]) {
          lines([(4, y), (20, y)]);
        }
      case AnxGlyph.left:
        path(
          Path()
            ..moveTo(15, 5)
            ..lineTo(9.5, 10.5)
            ..quadraticBezierTo(8, 12, 9.5, 13.5)
            ..lineTo(15, 19),
        );
      case AnxGlyph.right:
        path(
          Path()
            ..moveTo(9, 5)
            ..lineTo(14.5, 10.5)
            ..quadraticBezierTo(16, 12, 14.5, 13.5)
            ..lineTo(9, 19),
        );
      case AnxGlyph.up:
        lines([(5, 11), (12, 4), (19, 11)]);
        lines([(12, 4), (12, 20)]);
      case AnxGlyph.down:
        lines([(5, 13), (12, 20), (19, 13)]);
        lines([(12, 4), (12, 20)]);
      case AnxGlyph.moreVertical:
        for (final y in [5.5, 12.0, 18.5]) {
          dot(12, y);
        }
      case AnxGlyph.handle:
        for (final y in [9.5, 14.5]) {
          lines([(5, y), (19, y)]);
        }
      case AnxGlyph.openExternal:
        path(
          Path()
            ..moveTo(10, 5)
            ..lineTo(7, 5)
            ..quadraticBezierTo(4, 5, 4, 8)
            ..lineTo(4, 17)
            ..quadraticBezierTo(4, 20, 7, 20)
            ..lineTo(16, 20)
            ..quadraticBezierTo(19, 20, 19, 17)
            ..lineTo(19, 14),
        );
        lines([(13, 4), (20, 4), (20, 11)]);
        lines([(20, 4), (11, 13)]);
      case AnxGlyph.jumpLeft:
        lines([(5, 4), (5, 20)]);
        lines([(18, 5), (11, 12), (18, 19)]);
      case AnxGlyph.jumpRight:
        lines([(19, 4), (19, 20)]);
        lines([(6, 5), (13, 12), (6, 19)]);
      case AnxGlyph.jumpTop:
        lines([(4, 5), (20, 5)]);
        lines([(5, 18), (12, 11), (19, 18)]);
      case AnxGlyph.jumpBottom:
        lines([(4, 19), (20, 19)]);
        lines([(5, 6), (12, 13), (19, 6)]);
      case AnxGlyph.toEnd:
        lines([(4, 20), (20, 20)]);
        lines([(7, 10), (12, 15), (17, 10)]);
        lines([(12, 4), (12, 15)]);
      case AnxGlyph.width:
        lines([(9, 7), (4, 12), (9, 17)]);
        lines([(15, 7), (20, 12), (15, 17)]);
        lines([(4, 12), (20, 12)]);
      case AnxGlyph.height:
        lines([(7, 9), (12, 4), (17, 9)]);
        lines([(7, 15), (12, 20), (17, 15)]);
        lines([(12, 4), (12, 20)]);
      case AnxGlyph.swap:
        lines([(4, 8), (19.5, 8), (15, 3.5)]);
        lines([(20, 16), (4.5, 16), (9, 20.5)]);
      case AnxGlyph.swipe:
        lines([(7.5, 3.5), (3.5, 7.5), (7.5, 11.5)]);
        lines([(4, 7.5), (18, 7.5)]);
        path(
          Path()
            ..moveTo(11, 20)
            ..lineTo(7.5, 16)
            ..quadraticBezierTo(6.5, 14, 9, 14.5)
            ..lineTo(11.5, 16)
            ..lineTo(11.5, 7.5)
            ..cubicTo(11.5, 5, 15, 5, 15, 7.5)
            ..lineTo(15, 12)
            ..lineTo(18, 13)
            ..quadraticBezierTo(21, 14, 20, 18)
            ..lineTo(19.5, 20),
        );
      case AnxGlyph.bookmarkDone:
        path(
          Path()
            ..moveTo(6, 20)
            ..lineTo(6, 6)
            ..quadraticBezierTo(6, 4, 8, 4)
            ..lineTo(16, 4)
            ..quadraticBezierTo(18, 4, 18, 6)
            ..lineTo(18, 20)
            ..lineTo(12, 16)
            ..close(),
        );
        lines([(9, 10), (11, 12), (15, 8)]);
      case AnxGlyph.highlight:
        lines([
          (7, 12),
          (15.5, 3.5),
          (20.5, 8.5),
          (12, 17),
          (7, 12),
        ], close: true);
        lines([(8, 13), (4, 17), (4, 20), (7, 20), (11, 16)]);
        lines([(12, 20), (20, 20)]);
      case AnxGlyph.lightbulb:
        path(
          Path()
            ..moveTo(9, 16)
            ..cubicTo(9, 13, 5.5, 13, 5.5, 9.5)
            ..cubicTo(5.5, 1, 18.5, 1, 18.5, 9.5)
            ..cubicTo(18.5, 13, 15, 13, 15, 16)
            ..close(),
        );
        lines([(10, 20), (14, 20)]);
      case AnxGlyph.thinking:
        path(
          Path()
            ..moveTo(8, 20)
            ..lineTo(8, 17)
            ..lineTo(4, 16)
            ..lineTo(5.5, 11)
            ..cubicTo(6, 1, 20, 1, 20, 11)
            ..quadraticBezierTo(20, 14.5, 17, 17)
            ..lineTo(17, 20),
        );
        path(
          Path()
            ..moveTo(11, 9)
            ..cubicTo(11, 6.4, 16, 6.4, 15, 9.4)
            ..quadraticBezierTo(15, 10, 13, 11.5),
        );
        dot(13, 14.8);
      case AnxGlyph.column:
        box(4, 5, 16, 14, 2.5);
        for (final x in [9.3, 14.7]) {
          lines([(x, 5), (x, 19)]);
        }
      case AnxGlyph.split:
        box(4, 4, 16, 6, 1.8);
        box(4, 14, 16, 6, 1.8);
      case AnxGlyph.edge:
        lines([(19, 4), (19, 20)]);
        for (final x in [5.0, 12.0]) {
          for (final y in [5.0, 12.0, 19.0]) {
            dot(x, y);
          }
        }
      case AnxGlyph.indent:
        for (final y in [4.5, 19.5]) {
          lines([(4, y), (20, y)]);
        }
        for (final y in [9.5, 14.5]) {
          lines([(12, y), (20, y)]);
        }
        lines([(4, 9), (7, 12), (4, 15)]);
      case AnxGlyph.bold:
        path(
          Path()
            ..moveTo(7, 4)
            ..lineTo(12.5, 4)
            ..cubicTo(19, 4, 19, 11.5, 12.5, 11.5)
            ..lineTo(7, 11.5)
            ..lineTo(13.5, 11.5)
            ..cubicTo(20, 11.5, 20, 20, 13.5, 20)
            ..lineTo(7, 20)
            ..close(),
        );
      case AnxGlyph.underline:
        path(
          Path()
            ..moveTo(6, 4)
            ..lineTo(6, 10)
            ..cubicTo(6, 18, 18, 18, 18, 10)
            ..lineTo(18, 4),
        );
        lines([(5, 20), (19, 20)]);
      case AnxGlyph.heading:
        lines([(4, 8), (4, 5), (20, 5), (20, 8)]);
        lines([(12, 5), (12, 19)]);
        lines([(8.5, 19), (15.5, 19)]);
      case AnxGlyph.fontFile:
        box(3.5, 3.5, 17, 17, 3.7);
        lines([(8, 16), (12, 7.5), (16, 16)]);
        lines([(9.5, 13.5), (14.5, 13.5)]);
      case AnxGlyph.lineWeight:
        box(4, 4.5, 16, 3, 1.5);
        lines([(4, 13), (20, 13)]);
        canvas.drawLine(
          const Offset(4, 19),
          const Offset(20, 19),
          Paint()
            ..color = color
            ..strokeWidth = weight * .62
            ..strokeCap = StrokeCap.round,
        );
      case AnxGlyph.subtitles:
        box(3.5, 5, 17, 14, 3);
        lines([(7, 11), (17, 11)]);
        lines([(7, 15), (10, 15)]);
        lines([(14, 15), (17, 15)]);
      case AnxGlyph.playCircle:
        ring(12, 12, 8.5);
        lines([(10, 8.5), (15.5, 12), (10, 15.5)], close: true);
      case AnxGlyph.pauseCircle:
        ring(12, 12, 8.5);
        for (final x in [10.0, 14.0]) {
          lines([(x, 9), (x, 15)]);
        }
      case AnxGlyph.stopCircle:
        ring(12, 12, 8.5);
        box(9, 9, 6, 6, 1.4);
      case AnxGlyph.timerOff:
        lines([(4, 4), (20, 20)]);
        lines([(10, 3.5), (15, 3.5)]);
        path(
          Path()
            ..moveTo(11, 6.7)
            ..cubicTo(17, 5.6, 21, 11, 18.7, 16)
            ..moveTo(6, 10)
            ..cubicTo(2, 16, 9, 23.5, 16, 19.5),
        );
      case AnxGlyph.addCircle:
        ring(12, 12, 8.5);
        lines([(8, 12), (16, 12)]);
        lines([(12, 8), (12, 16)]);
      case AnxGlyph.cancel:
        ring(12, 12, 8.5);
        lines([(9, 9), (15, 15)]);
        lines([(9, 15), (15, 9)]);
      case AnxGlyph.erase:
        lines([(4, 6.5), (20, 6.5)]);
        lines([(10, 3.5), (14, 3.5)]);
        path(
          Path()
            ..moveTo(6, 6.5)
            ..lineTo(6.8, 18)
            ..quadraticBezierTo(7, 20, 9, 20)
            ..lineTo(15, 20)
            ..quadraticBezierTo(17, 20, 17.2, 18)
            ..lineTo(18, 6.5),
        );
        lines([(10, 11), (14, 15)]);
        lines([(10, 15), (14, 11)]);
      case AnxGlyph.clearAll:
        box(4, 7, 9, 13, 2);
        lines([(3.5, 7), (14, 7)]);
        lines([(7, 4), (10, 4)]);
        for (final y in [9.0, 13.0, 17.0]) {
          lines([(16.5, y), (20.5, y)]);
        }
      case AnxGlyph.link:
        path(
          Path()
            ..moveTo(13, 6)
            ..lineTo(14, 5)
            ..cubicTo(18.5, 1, 23, 7, 19, 11)
            ..lineTo(17, 13)
            ..quadraticBezierTo(14.5, 15.5, 11.5, 13)
            ..moveTo(11, 18)
            ..lineTo(10, 19)
            ..cubicTo(5.5, 23, 1, 17, 5, 13)
            ..lineTo(7, 11)
            ..quadraticBezierTo(9.5, 8.5, 12.5, 11),
        );
      case AnxGlyph.save:
        path(
          Path()
            ..moveTo(6, 4)
            ..lineTo(15, 4)
            ..lineTo(20, 9)
            ..lineTo(20, 18)
            ..quadraticBezierTo(20, 20, 18, 20)
            ..lineTo(6, 20)
            ..quadraticBezierTo(4, 20, 4, 18)
            ..lineTo(4, 6)
            ..quadraticBezierTo(4, 4, 6, 4)
            ..close(),
        );
        lines([(8, 4), (8, 9), (14, 9), (14, 4)]);
        box(8, 14, 8, 6, 1);
      case AnxGlyph.file:
        path(
          Path()
            ..moveTo(8, 3.5)
            ..lineTo(13, 3.5)
            ..lineTo(19, 9.5)
            ..lineTo(19, 18)
            ..quadraticBezierTo(19, 20.5, 16.5, 20.5)
            ..lineTo(8, 20.5)
            ..quadraticBezierTo(5, 20.5, 5, 17.5)
            ..lineTo(5, 6.5)
            ..quadraticBezierTo(5, 3.5, 8, 3.5)
            ..close(),
        );
        lines([(13, 4), (13, 9.5), (18, 9.5)]);
      case AnxGlyph.document:
        box(5, 3.5, 14, 17, 2.5);
        lines([(9, 8), (15, 8)]);
        lines([(9, 12), (15, 12)]);
        lines([(9, 16), (12, 16)]);
      case AnxGlyph.folders:
        path(
          Path()
            ..moveTo(7, 14)
            ..lineTo(7, 6)
            ..quadraticBezierTo(7, 4, 9, 4)
            ..lineTo(12, 4)
            ..lineTo(14, 6.5)
            ..lineTo(18, 6.5)
            ..quadraticBezierTo(20, 6.5, 20, 9)
            ..lineTo(20, 14)
            ..quadraticBezierTo(20, 16, 18, 16)
            ..lineTo(9, 16)
            ..quadraticBezierTo(7, 16, 7, 14)
            ..close()
            ..moveTo(3.5, 9)
            ..lineTo(3.5, 17)
            ..quadraticBezierTo(3.5, 20, 6.5, 20)
            ..lineTo(16, 20),
        );
      case AnxGlyph.picture:
        box(3.5, 4.5, 17, 15, 3.5);
        ring(9, 9.5, 1.5);
        path(
          Path()
            ..moveTo(5, 18)
            ..lineTo(12.5, 11)
            ..quadraticBezierTo(14, 9.5, 15.5, 11)
            ..lineTo(20, 15.5),
        );
      case AnxGlyph.addPicture:
        path(
          Path()
            ..moveTo(11, 4.5)
            ..lineTo(7, 4.5)
            ..quadraticBezierTo(3.5, 4.5, 3.5, 8)
            ..lineTo(3.5, 16)
            ..quadraticBezierTo(3.5, 19.5, 7, 19.5)
            ..lineTo(17, 19.5)
            ..quadraticBezierTo(20.5, 19.5, 20.5, 16)
            ..lineTo(20.5, 12),
        );
        dot(8, 9);
        lines([(5, 18), (12, 11), (20, 18)]);
        lines([(17, 3.5), (17, 9.5)]);
        lines([(14, 6.5), (20, 6.5)]);
      case AnxGlyph.database:
        for (final y in [4.5, 14.0]) {
          box(3.5, y, 17, 5.5, 2);
          dot(7.5, y + 2.75);
        }
      case AnxGlyph.layers:
        lines([(3.5, 8), (12, 3.5), (20.5, 8), (12, 12.5)], close: true);
        for (final y in [12.0, 16.0]) {
          lines([(3.5, y), (12, y + 4.5), (20.5, y)]);
        }
      case AnxGlyph.tree:
        box(3.5, 4, 6, 5, 1.5);
        box(15, 4, 5.5, 5, 1.5);
        box(15, 15, 5.5, 5, 1.5);
        lines([(9.5, 6.5), (15, 6.5)]);
        path(
          Path()
            ..moveTo(6.5, 9)
            ..lineTo(6.5, 15)
            ..quadraticBezierTo(6.5, 17.5, 9.5, 17.5)
            ..lineTo(15, 17.5),
        );
      case AnxGlyph.cloudDone:
        cloudOutline();
        lines([(9, 12.5), (11, 14.5), (15, 10.5)]);
      case AnxGlyph.cloudDown:
        cloudTransfer();
        lines([(12, 11), (12, 20)]);
        lines([(9, 17), (12, 20), (15, 17)]);
      case AnxGlyph.cloudUp:
        cloudTransfer();
        lines([(12, 11), (12, 20)]);
        lines([(9, 14), (12, 11), (15, 14)]);
      case AnxGlyph.offline:
        ring(12, 12, 8.5);
        lines([(12, 7.5), (12, 16.5)]);
        lines([(8.5, 13), (12, 16.5), (15.5, 13)]);
      case AnxGlyph.globe:
        ring(12, 12, 8.5);
        lines([(3.5, 12), (20.5, 12)]);
        path(
          Path()
            ..moveTo(12, 3.5)
            ..cubicTo(7, 6, 7, 18, 12, 20.5)
            ..cubicTo(17, 18, 17, 6, 12, 3.5)
            ..close(),
        );
      case AnxGlyph.http:
        box(3.5, 4.5, 17, 15, 3);
        lines([(4, 9), (20, 9)]);
        lines([(8, 12), (10.5, 14.5), (8, 17)]);
        lines([(13, 17), (16, 17)]);
      case AnxGlyph.wifi:
        path(
          Path()
            ..moveTo(3.5, 9)
            ..quadraticBezierTo(12, 1.5, 20.5, 9)
            ..moveTo(6.7, 12.5)
            ..quadraticBezierTo(12, 7.5, 17.3, 12.5)
            ..moveTo(9.5, 15.5)
            ..quadraticBezierTo(12, 13.3, 14.5, 15.5),
        );
        dot(12, 19);
      case AnxGlyph.findWifi:
        path(
          Path()
            ..moveTo(3.5, 8.5)
            ..quadraticBezierTo(12, 1, 20.5, 8.5)
            ..moveTo(6.5, 12)
            ..quadraticBezierTo(9, 10, 11, 10.5),
        );
        dot(9, 16);
        ring(15.5, 14.5, 3.3);
        lines([(18, 17), (20.5, 19.5)]);
      case AnxGlyph.hotspot:
        dot(12, 12);
        for (final r in [4.4, 8.5]) {
          canvas.drawArc(
            Rect.fromCircle(center: const Offset(12, 12), radius: r),
            math.pi * .77,
            math.pi * 1.46,
            false,
            stroke,
          );
        }
      case AnxGlyph.usage:
        canvas.drawArc(
          const Rect.fromLTWH(3.5, 3.5, 17, 17),
          0,
          math.pi * 1.5,
          false,
          stroke,
        );
        lines([(12, 3.5), (12, 12), (20.5, 12)]);
        path(
          Path()
            ..moveTo(16, 4.5)
            ..quadraticBezierTo(18.5, 5.5, 19.5, 8),
        );
      case AnxGlyph.person:
        ring(12, 8, 4.2);
        path(
          Path()
            ..moveTo(4, 20)
            ..cubicTo(4, 12.5, 20, 12.5, 20, 20),
        );
      case AnxGlyph.female:
        ring(12, 9, 5.5);
        lines([(12, 14.5), (12, 20.5)]);
        lines([(9, 18), (15, 18)]);
      case AnxGlyph.male:
        ring(9.5, 14.5, 6);
        lines([(14, 10), (20, 4)]);
        lines([(14, 4), (20, 4), (20, 10)]);
      case AnxGlyph.fingerprint:
        path(
          Path()
            ..moveTo(4, 13)
            ..cubicTo(3, 1, 20, 0, 20, 12)
            ..lineTo(20, 15)
            ..moveTo(6, 18)
            ..cubicTo(9, 15, 5, 8, 12, 8)
            ..cubicTo(18, 8, 15, 15, 17, 19)
            ..moveTo(12, 12)
            ..quadraticBezierTo(12.5, 17, 10, 20),
        );
      case AnxGlyph.shield:
        shieldOutline();
      case AnxGlyph.privacy:
        shieldOutline();
        dot(12, 9);
        lines([(12, 12.5), (12, 15)]);
      case AnxGlyph.verified:
        angles(8, [8.8, 7.4], 0, lines);
        lines([(8, 12), (11, 15), (16, 10)]);
      case AnxGlyph.keyOff:
        path(
          Path()
            ..moveTo(4, 10)
            ..cubicTo(1, 18, 11, 20, 13, 14)
            ..moveTo(9, 6.5)
            ..quadraticBezierTo(12, 6.5, 13.5, 10)
            ..lineTo(20, 10)
            ..lineTo(20, 15)
            ..lineTo(18, 15),
        );
        dot(8, 12.5);
        lines([(4, 4), (20, 20)]);
      case AnxGlyph.hidden:
        lines([(4, 4), (20, 20)]);
        path(
          Path()
            ..moveTo(6.5, 8)
            ..lineTo(3.5, 12)
            ..quadraticBezierTo(8, 20, 16, 17)
            ..moveTo(10, 6.3)
            ..quadraticBezierTo(17, 5, 20.5, 12)
            ..lineTo(18.5, 15),
        );
        path(
          Path()
            ..moveTo(9.5, 11)
            ..quadraticBezierTo(9, 15, 13, 14.5),
        );
      case AnxGlyph.block:
        ring(12, 12, 8.5);
        lines([(6, 6), (18, 18)]);
      case AnxGlyph.notifications:
        path(
          Path()
            ..moveTo(5, 16.5)
            ..quadraticBezierTo(4, 16, 5.5, 14)
            ..lineTo(6, 9.5)
            ..cubicTo(6.5, 1.5, 17.5, 1.5, 18, 9.5)
            ..lineTo(18.5, 14)
            ..quadraticBezierTo(20, 16, 19, 16.5)
            ..close()
            ..moveTo(10, 19.5)
            ..quadraticBezierTo(12, 21.5, 14, 19.5),
        );
      case AnxGlyph.trophy:
        path(
          Path()
            ..moveTo(7, 4)
            ..lineTo(17, 4)
            ..lineTo(17, 10)
            ..cubicTo(17, 17, 7, 17, 7, 10)
            ..close()
            ..moveTo(7, 6)
            ..lineTo(3.5, 6)
            ..quadraticBezierTo(3.5, 12, 7, 12)
            ..moveTo(17, 6)
            ..lineTo(20.5, 6)
            ..quadraticBezierTo(20.5, 12, 17, 12),
        );
        lines([(12, 15), (12, 20)]);
        lines([(8, 20), (16, 20)]);
      case AnxGlyph.streak:
        path(
          Path()
            ..moveTo(11, 3.5)
            ..cubicTo(12, 8, 3, 10, 5, 16)
            ..cubicTo(8, 24, 21, 20, 19, 11)
            ..lineTo(16, 13)
            ..quadraticBezierTo(17, 7, 11, 3.5)
            ..close()
            ..moveTo(10, 19.5)
            ..quadraticBezierTo(8.5, 17, 12, 14)
            ..quadraticBezierTo(15, 17, 14, 19.5),
        );
      case AnxGlyph.award:
        ring(12, 12, 8.5);
        angles(5, [4.7, 2.5], -math.pi / 2, lines);
      case AnxGlyph.bars:
        for (final (x, y) in [(5.0, 11.0), (12.0, 4.0), (19.0, 8.0)]) {
          box(x - 1.5, y, 3, 20 - y, 1.5);
        }
      case AnxGlyph.timeline:
        lines([(4, 17), (9, 10), (14, 14), (20, 6)]);
        for (final (x, y) in [
          (4.0, 17.0),
          (9.0, 10.0),
          (14.0, 14.0),
          (20.0, 6.0),
        ]) {
          canvas.drawCircle(Offset(x, y), weight * .75, fill);
        }
      case AnxGlyph.mosaic:
        box(4, 4, 7, 16, 2);
        box(15, 4, 5, 6, 1.5);
        box(15, 14, 5, 6, 1.5);
      case AnxGlyph.compare:
        box(4, 6, 16, 12, 2.5);
        lines([(12, 3.5), (12, 20.5)]);
        lines([(4, 16), (8, 12), (12, 16)]);
      case AnxGlyph.contrast:
        ring(12, 12, 8.5);
        canvas.drawArc(
          const Rect.fromLTWH(3.5, 3.5, 17, 17),
          -math.pi / 2,
          math.pi,
          true,
          fill,
        );
      case AnxGlyph.autoLight:
        angles(8, [8.9, 7.2], 0, lines);
        lines([(9, 15), (12, 8), (15, 15)]);
        lines([(10, 13), (14, 13)]);
      case AnxGlyph.animation:
        ring(14.8, 9.2, 5.7);
        path(
          Path()
            ..moveTo(6.5, 10)
            ..cubicTo(4, 15, 9, 20, 14, 17.5)
            ..moveTo(3.5, 14)
            ..quadraticBezierTo(3.5, 20.5, 10, 20.5),
        );
      case AnxGlyph.battery:
        box(3.5, 7, 14, 10, 2.5);
        lines([(20.5, 10), (20.5, 14)]);
      case AnxGlyph.vibration:
        box(7.5, 4, 9, 16, 2.5);
        for (final x in [3.5, 20.5]) {
          lines([(x, 8), (x, 16)]);
        }
        dot(12, 16.5);
      case AnxGlyph.target:
        ring(12, 12, 6.5);
        ring(12, 12, 2);
        for (final d in [-1.0, 1.0]) {
          lines([(12 + 6.5 * d, 12), (12 + 8.8 * d, 12)]);
          lines([(12, 12 + 6.5 * d), (12, 12 + 8.8 * d)]);
        }
      case AnxGlyph.restore:
        path(
          Path()
            ..moveTo(4, 11)
            ..cubicTo(5, 1, 20, 1, 20, 12)
            ..cubicTo(20, 20, 10, 23, 5.5, 17),
        );
        lines([(3.5, 6.5), (3.5, 11.5), (8.5, 11.5)]);
        lines([(12, 8), (12, 12), (15, 14)]);
      case AnxGlyph.update:
        path(
          Path()
            ..moveTo(19.5, 9)
            ..cubicTo(17, 1, 4, 2, 4, 12)
            ..cubicTo(4, 22, 17, 23, 20, 15),
        );
        lines([(20, 4), (20, 9), (15, 9)]);
        lines([(12, 8), (12, 12), (15, 14)]);
      case AnxGlyph.help:
        ring(12, 12, 8.5);
        path(
          Path()
            ..moveTo(9, 10)
            ..cubicTo(9, 6, 15, 6, 15, 9.5)
            ..cubicTo(15, 12, 12, 11.7, 12, 13.5),
        );
        dot(12, 16.8);
      case AnxGlyph.error:
        ring(12, 12, 8.5);
        lines([(12, 8), (12, 12.5)]);
        dot(12, 16.5);
      case AnxGlyph.circle:
        ring(12, 12, 8.4);
      case AnxGlyph.disc:
        ring(12, 12, 8.4);
        canvas.drawCircle(const Offset(12, 12), 4.4, fill);
      case AnxGlyph.detail:
        lines([(12, 4), (20.5, 19), (3.5, 19)], close: true);
        lines([(7, 13), (17, 13)]);
      case AnxGlyph.bug:
        box(7, 6.5, 10, 14, 5);
        lines([(9.5, 7), (7, 4)]);
        lines([(14.5, 7), (17, 4)]);
        for (final y in [10.0, 14.0, 18.0]) {
          lines([(3.5, y), (6.5, y)]);
          lines([(17.5, y), (20.5, y)]);
        }
        lines([(12, 14), (12, 20)]);
      case AnxGlyph.wrench:
        path(
          Path()
            ..moveTo(10.5, 10)
            ..quadraticBezierTo(10, 3, 17, 3.5)
            ..lineTo(14, 7)
            ..lineTo(17, 10)
            ..lineTo(20.5, 7)
            ..quadraticBezierTo(21, 14, 14, 13.5)
            ..lineTo(7.5, 20)
            ..cubicTo(5, 22, 2, 18.5, 4.5, 16)
            ..close(),
        );
      case AnxGlyph.calculator:
        box(5, 3.5, 14, 17, 2.5);
        lines([(9, 8), (15, 8)]);
        for (final x in [8.5, 12.0, 15.5]) {
          for (final y in [12.5, 16.5]) {
            dot(x, y);
          }
        }
      case AnxGlyph.code:
        lines([(8, 7), (3.5, 12), (8, 17)]);
        lines([(16, 7), (20.5, 12), (16, 17)]);
      case AnxGlyph.codeOff:
        lines([(4, 4), (20, 20)]);
        lines([(6, 9), (3.5, 12), (8, 17)]);
        lines([(16, 7), (20.5, 12), (18, 15)]);
      case AnxGlyph.data:
        for (final sign in [-1.0, 1.0]) {
          path(
            Path()
              ..moveTo(12 + 3 * sign, 4)
              ..quadraticBezierTo(12 + 6 * sign, 4, 12 + 6 * sign, 7)
              ..quadraticBezierTo(12 + 6 * sign, 12, 12 + 8.5 * sign, 12)
              ..quadraticBezierTo(12 + 6 * sign, 12, 12 + 6 * sign, 17)
              ..quadraticBezierTo(12 + 6 * sign, 20, 12 + 3 * sign, 20),
          );
        }
      case AnxGlyph.developer:
        box(5, 3.5, 14, 17, 3);
        lines([(10, 9), (7.5, 12), (10, 15)]);
        lines([(14, 9), (16.5, 12), (14, 15)]);
      case AnxGlyph.table:
        box(3.5, 4.5, 17, 15, 2.5);
        lines([(4, 9.5), (20, 9.5)]);
        lines([(4, 14.5), (20, 14.5)]);
        lines([(10, 10), (10, 19)]);
      case AnxGlyph.removeCircle:
        ring(12, 12, 8.5);
        lines([(8, 12), (16, 12)]);
      case AnxGlyph.skip:
        for (final x in [4.5, 12.5]) {
          lines([(x, 5.5), (x + 6.5, 12), (x, 18.5)]);
        }
      case AnxGlyph.volume:
        path(
          Path()
            ..moveTo(5, 17)
            ..lineTo(5, 7)
            ..quadraticBezierTo(5, 3.5, 8.5, 3.5)
            ..lineTo(18.5, 3.5)
            ..lineTo(18.5, 14.5)
            ..lineTo(8, 14.5)
            ..cubicTo(4, 14.5, 4, 20.5, 8, 20.5)
            ..lineTo(18.5, 20.5),
        );
        lines([(17, 15), (17, 20)]);
        lines([(9, 7), (14, 7)]);
      case AnxGlyph.exportFile:
        path(
          Path()
            ..moveTo(7.5, 10)
            ..lineTo(6.5, 10)
            ..quadraticBezierTo(4.5, 10, 4.5, 12)
            ..lineTo(4.5, 18)
            ..quadraticBezierTo(4.5, 20, 6.5, 20)
            ..lineTo(17.5, 20)
            ..quadraticBezierTo(19.5, 20, 19.5, 18)
            ..lineTo(19.5, 12)
            ..quadraticBezierTo(19.5, 10, 17.5, 10)
            ..lineTo(16.5, 10),
        );
        lines([(8, 7.5), (12, 3.5), (16, 7.5)]);
        lines([(12, 4), (12, 15)]);
      case AnxGlyph.sync:
        path(
          Path()
            ..moveTo(4, 10)
            ..cubicTo(6, 2, 17, 2, 20, 10)
            ..moveTo(20, 14)
            ..cubicTo(18, 22, 7, 22, 4, 14),
        );
        lines([(20, 5), (20, 10), (15, 10)]);
        lines([(4, 19), (4, 14), (9, 14)]);
    }
    canvas.restore();
  }

  static void angles(
    int count,
    List<double> radii,
    double start,
    void Function(List<(double, double)>, {bool close}) draw,
  ) {
    final points = <(double, double)>[];
    for (var i = 0; i < count * radii.length; i++) {
      final theta = start + i * 2 * math.pi / (count * radii.length);
      final r = radii[i % radii.length];
      points.add((12 + r * math.cos(theta), 12 + r * math.sin(theta)));
    }
    draw(points, close: true);
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.weight != weight ||
      oldDelegate.color != color ||
      oldDelegate.mirror != mirror;
}
