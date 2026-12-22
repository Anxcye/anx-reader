import 'dart:math' as math;
import 'package:flutter/widgets.dart';

import 'widgets/theme.dart';

/// A deterministic set of small editorial covers for layout testing.
class SampleCover extends StatelessWidget {
  const SampleCover(this.index, this.title, {super.key});
  final int index;
  final String title;
  @override
  Widget build(BuildContext context) {
    final ink = AnxTheme.of(context).ink;
    return AspectRatio(
      aspectRatio: .72,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          boxShadow: ink
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x25102239),
                    offset: Offset(1, 4),
                    blurRadius: 8,
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: CustomPaint(
            painter: _CoverArt(index, ink),
            child: FittedBox(
              child: SizedBox(
                width: 144,
                height: 200,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 10, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ANX   /   0${index + 1}',
                        style: type(
                          8,
                          weight: 700,
                          spacing: 1,
                          color: const Color(0xffffffff),
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          title,
                          style: type(
                            20,
                            weight: 750,
                            spacing: -.25,
                            color: const Color(0xffffffff),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoverArt extends CustomPainter {
  const _CoverArt(this.index, this.ink);
  final int index;
  final bool ink;
  static const colors = [
    [0xff193f7e, 0xff69c4dc, 0xffffcd86],
    [0xff194d41, 0xff95bf81, 0xffeddf9d],
    [0xffb54630, 0xffed9363, 0xffffdfa4],
    [0xff35346b, 0xff9e8bdb, 0xfff0dcbe],
    [0xff94482a, 0xffe2b37b, 0xffffede0],
    [0xff123a51, 0xff73a1c7, 0xffd0e9fc],
    [0xff792747, 0xffffb58f, 0xfffeead7],
    [0xff18695c, 0xff9ebac5, 0xffffd899],
    [0xff35402f, 0xff87ac77, 0xffece5b7],
  ];
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 144, size.height / 200);
    final palette = colors[index];
    final bg = ink ? const Color(0xff000000) : Color(palette[0]);
    final mid = ink ? const Color(0xffffffff) : Color(palette[1]);
    final sun = ink ? mid : Color(palette[2]);
    final brush = Paint()..color = bg;
    canvas.drawRect(const Rect.fromLTWH(0, 0, 144, 200), brush);
    switch (index % 5) {
      case 0:
        canvas.drawCircle(const Offset(95, 113), 26, brush..color = sun);
        for (int i = 0; i < 10; i++) {
          final y = 133.0 + i * 8;
          canvas.drawPath(
            Path()
              ..moveTo(-4, y)
              ..cubicTo(45, y - 55 + i * 3, 100, y + 56 - i * 6, 150, y - 12),
            brush
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..color = mid,
          );
        }
      case 1:
        for (final side in [-1, 1]) {
          for (int i = 0; i < 5; i++) {
            final y = 110.0 + i * 24 + (side == 1 ? 7 : 0);
            canvas.drawPath(
              Path()
                ..moveTo(72, y)
                ..quadraticBezierTo(
                  74 + side * 34,
                  y - 1,
                  72 + side * 60,
                  y - 38,
                )
                ..quadraticBezierTo(74 + side * 13, y - 34, 72, y)
                ..close(),
              brush..color = i == 2 && side == 1 ? sun : mid,
            );
          }
        }
      case 2:
        canvas.drawCircle(const Offset(42, 105), 24, brush..color = sun);
        for (int i = 0; i < 6; i++) {
          final y = 147.0 - ((i * 5) % 7) * 11;
          canvas.drawRect(
            Rect.fromLTWH(i * 25.0, y, 22, 150),
            brush..color = mid,
          );
          for (int k = 0; k < 7; k++) {
            canvas.drawRect(
              Rect.fromLTWH(i * 25 + 5, y + 6 + 12 * k, 12, 4),
              brush..color = bg,
            );
          }
        }
      case 3:
        canvas.drawCircle(const Offset(73, 132), 42, brush..color = mid);
        canvas.drawCircle(const Offset(92, 114), 38, brush..color = bg);
        canvas.save();
        canvas.translate(73, 132);
        canvas.rotate(-.45);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 161, height: 38),
          brush
            ..color = sun
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        canvas.restore();
        for (final p in [
          const Offset(66, 108),
          const Offset(110, 68),
          const Offset(30, 177),
        ]) {
          canvas.drawCircle(p, 3, brush..style = PaintingStyle.fill);
        }
      case 4:
        for (int i = 0; i < 11; i++) {
          canvas.drawArc(
            Rect.fromCircle(
              center: const Offset(78, 175),
              radius: 100.0 - i * 8,
            ),
            math.pi,
            math.pi,
            false,
            brush
              ..style = PaintingStyle.stroke
              ..color = i == 5 ? sun : mid
              ..strokeWidth = 4,
          );
        }
    }
    if (!ink) {
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 6, 200),
        Paint()..color = const Color(0x28000000),
      );
    }
  }

  @override
  bool shouldRepaint(_CoverArt old) => index != old.index || ink != old.ink;
}
