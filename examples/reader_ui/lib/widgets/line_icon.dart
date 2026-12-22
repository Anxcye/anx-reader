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
    this.strokeWidth = 1.75,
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
            strokeWidth,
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
    void path(Path p) => canvas.drawPath(p, stroke);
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
        path(
          Path()
            ..moveTo(8, 18.6)
            ..cubicTo(2.2, 18.6, 2, 10.5, 7, 10)
            ..cubicTo(8, 3.5, 17, 3.5, 17.5, 11)
            ..cubicTo(21.7, 11.4, 21.6, 18.6, 17, 18.6)
            ..close(),
        );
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
