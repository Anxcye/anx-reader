import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'l10n/generated/strings.dart';
import 'widgets/theme.dart';

String bookTitle(Strings l, int index) =>
    '${l.books},${l.sampleTitles}'.split(',')[index];
String bookAuthor(Strings l, int index) =>
    '${l.authors},${l.sampleAuthors}'.split(',')[index];

/// Small print jackets. Keep their proportions independent of UI text scale.
class BookJacket extends StatelessWidget {
  const BookJacket(this.index, {super.key});
  final int index;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final l = Strings.of(context);
    final radius = s.corners(s.paper ? 2 : 9, scale: .31);
    final fg = s.ink ? const Color(0xff111111) : const Color(0xfffffaea);
    return AspectRatio(
      aspectRatio: .70,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: s.ink
              ? null
              : [
                  BoxShadow(
                    color: const Color(
                      0xff1c2528,
                    ).withValues(alpha: s.airy ? .085 : .18),
                    blurRadius: s.paper ? 5 : 9,
                    offset: Offset(1, s.airy ? 2 : 4),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: 140,
              height: 200,
              child: CustomPaint(
                painter: _JacketArt(index, s.ink),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(15, 21, 10, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          bookTitle(l, index),
                          textScaler: TextScaler.noScaling,
                          style: type(23, weight: 720, spacing: 1, color: fg),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        bookAuthor(l, index),
                        textScaler: TextScaler.noScaling,
                        style: type(10, spacing: 1, color: fg),
                      ),
                      const Spacer(),
                      Text(
                        "ANX     ${(index + 1).toString().padLeft(2, '0')}",
                        textScaler: TextScaler.noScaling,
                        style: type(8, weight: 700, spacing: 1.5, color: fg),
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

class _JacketArt extends CustomPainter {
  const _JacketArt(this.index, this.ink);
  final int index;
  final bool ink;
  static const colors = [
    [0xff133e57, 0xff4998a8, 0xfffbd18c],
    [0xff204c38, 0xff8cb687, 0xffdfe9ad],
    [0xff8d3525, 0xffe6794d, 0xffffd983],
    [0xff302852, 0xff867bbd, 0xfff7cd8c],
    [0xffb05322, 0xfff29748, 0xffffe8c4],
    [0xff132e44, 0xff507899, 0xffbaf6eb],
    [0xff5e3c61, 0xffbd86a9, 0xffffd4bd],
    [0xff12605d, 0xff55a897, 0xffffda92],
    [0xff544030, 0xffb3825a, 0xffefd1a8],
    [0xff274c64, 0xff9dcae3, 0xfff6d8ad],
    [0xff385537, 0xff839963, 0xfff6d8ad],
    [0xff892f45, 0xffff998f, 0xfff6d8ad],
  ];
  @override
  void paint(Canvas c, Size size) {
    final bg = ink ? const Color(0xffffffff) : Color(colors[index][0]);
    final mid = ink ? const Color(0xffbbbbbb) : Color(colors[index][1]);
    final sun = ink ? const Color(0xff141414) : Color(colors[index][2]);
    final brush = Paint();
    c.drawRect(Offset.zero & size, brush..color = bg);
    if (index == 0 || index == 5 || index == 8) {
      c.drawCircle(
        Offset(index == 0 ? 97 : 61, 106),
        index == 0 ? 24 : 31,
        brush..color = sun,
      );
      for (int k = 0; k < 6; k++) {
        final path = Path()..moveTo(-6, 215);
        for (int i = -1; i <= 30; i++) {
          final x = i * 5.0;
          final y =
              116 +
              k * 13 +
              math.cos(i / 6.5 + k * 2) * 13 +
              math.sin(i / 2.2 + k) * 3;
          path.lineTo(x, y);
        }
        path
          ..lineTo(150, 215)
          ..close();
        c.drawPath(path, brush..color = Color.lerp(mid, bg, k / 5)!);
      }
    } else if (index == 9) {
      // A paper envelope in gently falling snow.
      for (int i = 0; i < 44; i++) {
        c.drawCircle(
          Offset((i * 41) % 141 + 1, 64 + (i * 29) % 110),
          i % 5 == 0 ? 1.8 : .95,
          brush..color = mid,
        );
      }
      c.save();
      c.translate(70, 126);
      c.rotate(-.17);
      c.drawRect(const Rect.fromLTWH(-45, -28, 90, 56), brush..color = mid);
      c.drawPath(
        Path()
          ..moveTo(-45, 28)
          ..lineTo(0, -5)
          ..lineTo(45, 28)
          ..close(),
        brush..color = Color.lerp(mid, sun, .42)!,
      );
      c.drawPath(
        Path()
          ..moveTo(-45, -28)
          ..lineTo(0, 7)
          ..lineTo(45, -28)
          ..close(),
        brush..color = sun,
      );
      c.drawCircle(const Offset(0, 5), 6, brush..color = bg);
      c.restore();
    } else if (index == 10) {
      c.drawCircle(const Offset(77, 107), 28, brush..color = sun);
      for (int i = 0; i < 5; i++) {
        final y = 88.0 + i * 16;
        final x = i.isEven ? 88.0 : 59.0;
        c.drawPath(
          Path()
            ..moveTo(-2, y)
            ..lineTo(x, y + 52)
            ..lineTo(142, y - 13)
            ..lineTo(142, 202)
            ..lineTo(-2, 202)
            ..close(),
          brush..color = Color.lerp(mid, bg, i / 4)!,
        );
      }
    } else if (index == 1) {
      for (int i = 0; i < 9; i++) {
        c.save();
        c.translate(70 - i * 5, 175 - i * 9);
        c.rotate((i.isEven ? 1 : -1) * (1.2 - i * .06));
        c.drawPath(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(-24, -39, 0, -60)
            ..quadraticBezierTo(22, -25, 0, 0),
          brush..color = i % 3 == 0 ? sun : mid,
        );
        c.restore();
      }
      c.drawLine(
        const Offset(78, 191),
        const Offset(21, 80),
        brush
          ..color = sun
          ..strokeWidth = 1.5,
      );
    } else if (index == 2) {
      c.drawCircle(const Offset(85, 97), 32, brush..color = sun);
      for (int i = 0; i < 9; i++) {
        final top = 119.0 + math.sin(i * 7) * 29;
        c.drawRect(
          Rect.fromLTWH(i * 17 - 5, top, 17, 100),
          brush..color = i.isEven ? mid : bg,
        );
        for (int j = 0; j < 4; j++) {
          c.drawRect(
            Rect.fromLTWH(i * 17, top + 6 + j * 10, 4, 4),
            brush..color = j % 3 == 1 ? sun : bg,
          );
        }
      }
    } else if (index == 4) {
      c.drawCircle(const Offset(70, 131), 48, brush..color = sun);
      for (int i = 0; i < 9; i++) {
        final x = 15.0 + i * 8;
        c.drawPath(
          Path()
            ..moveTo(x, 200)
            ..lineTo(80.0 + i * 6, 73)
            ..lineTo(85.0 + i * 6, 73)
            ..lineTo(x + 6, 200)
            ..close(),
          brush..color = i.isEven ? mid : bg,
        );
      }
    } else if (index == 7) {
      c.drawCircle(const Offset(98, 96), 22, brush..color = sun);
      for (int i = 0; i < 12; i++) {
        final y = 127.0 + i * 5;
        c.drawLine(
          Offset(0, y),
          Offset(140, y),
          brush
            ..strokeWidth = 2
            ..color = mid,
        );
      }
      c.drawPath(
        Path()
          ..moveTo(8, 132)
          ..quadraticBezierTo(48, 63, 91, 142)
          ..lineTo(15, 142)
          ..close(),
        brush..color = mid,
      );
      c.drawPath(
        Path()
          ..moveTo(60, 162)
          ..lineTo(98, 155)
          ..lineTo(140, 161)
          ..close(),
        brush..color = sun,
      );
    } else if (index == 3) {
      c.drawCircle(const Offset(72, 130), 40, brush..color = mid);
      c.drawCircle(const Offset(89, 111), 35, brush..color = bg);
      for (int i = 0; i < 24; i++) {
        c.drawCircle(
          Offset((i * 39) % 139 + 1, 67 + (i * 77) % 104),
          i % 5 == 0 ? 2.1 : 1,
          brush..color = sun,
        );
      }
      c.save();
      c.translate(70, 128);
      c.rotate(-.42);
      c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 144, height: 27),
        brush
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      c.restore();
    } else {
      for (int i = 0; i < 16; i++) {
        final d = i * 6.0;
        c.drawPath(
          Path()
            ..moveTo(-5, 172 - d)
            ..cubicTo(45, 195 - d, 78, 32 + d, 150, 116 + d),
          brush
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = i % 4 == 0 ? sun : mid,
        );
      }
    }
    if (ink) {
      c.drawRect(
        const Rect.fromLTWH(.8, .8, 138.4, 198.4),
        brush
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = sun,
      );
    } else {
      c.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = const LinearGradient(
            colors: [
              Color(0x32000000),
              Color(0x1bffffff),
              Color(0x29000000),
              Color(0x00000000),
            ],
            stops: [0, .03, .05, .09],
          ).createShader(Offset.zero & size),
      );
    }
  }

  @override
  bool shouldRepaint(_JacketArt old) => old.index != index || old.ink != ink;
}
