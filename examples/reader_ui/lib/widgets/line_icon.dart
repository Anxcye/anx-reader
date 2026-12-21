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
    final icon = SizedBox.square(
      dimension: pixels,
      child: CustomPaint(
        painter: _GlyphPainter(
          glyph,
          strokeWidth,
          strokeColor.withValues(alpha: strokeColor.a * opacity),
          rtl && (glyph == AnxGlyph.back || glyph == AnxGlyph.forward),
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
          Rect.fromCircle(center: const Offset(12, 12), radius: 7),
          math.pi * 1.14,
          math.pi * 1.4,
          false,
          stroke,
        );
        lines([(15.5, 15.5), (11, 19.1), (15.5, 21)]);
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
