import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'anx_ui.dart';

/// Only the Liquid column loads a program and allocates a texture.
class GlassSample extends StatefulWidget {
  const GlassSample({
    required this.child,
    required this.fallback,
    required this.embedded,
    super.key,
  });
  final Widget child, fallback;
  final bool embedded;
  @override
  State<GlassSample> createState() => _GlassSampleState();
}

class _GlassSampleState extends State<GlassSample> {
  late final program = ui.FragmentProgram.fromAsset(
    widget.embedded ? 'packages/anx_reader_ui/shaders/lens.frag' : 'shaders/lens.frag',
  );

  ui.Image? image;
  bool? dark;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = AnxTheme.of(context).dark;
    if (next != dark) {
      dark = next;
      image?.dispose();
      image = _ribbons(next);
    }
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: program,
      builder: (context, result) {
        if (!result.hasData) {
          final theme = AnxTheme.of(context);
          return AnxTheme(
            display: Display.soft,
            dark: theme.dark,
            motion: theme.motion,
            child: result.hasError ? widget.fallback : widget.child,
          );
        }
        return AnxBackdrop(
          image: image!,
          program: result.data!,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RawImage(image: image, fit: BoxFit.fill),
              widget.child,
            ],
          ),
        );
      },
    );
  }
}

/// Paint a fixed wallpaper once per brightness. The lens and its background
/// read the same texture so the contours align at every viewport size.
ui.Image _ribbons(bool dark) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(2.5);
  const rect = Rect.fromLTWH(0, 0, 320, 600);
  void band(
    Path? path,
    Offset a,
    Offset b,
    List<int> colors,
    List<double> stops, {
    double glow = 0,
  }) {
    final paint = Paint()..shader = ui.Gradient.linear(a, b, colors.map(Color.new).toList(), stops);
    if (path == null) {
      canvas.drawRect(rect, paint);
    } else {
      path
        ..lineTo(345, 650)
        ..lineTo(-25, 650)
        ..close();
      if (glow > 0) {
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0x626455fc)
            ..maskFilter = MaskFilter.blur(BlurStyle.outer, glow),
        );
      }
      canvas.drawPath(path, paint);
    }
  }

  band(
    null,
    const Offset(-30, 0),
    const Offset(278, 176),
    [0xff708ffb, 0xffabbafd, 0xfff6e7ff, 0xffffd8ed],
    [0, .36, .71, 1],
  );
  band(
    Path()
      ..moveTo(-25, 240)
      ..cubicTo(98, 211, 228, 95, 345, -4),
    const Offset(146, 121),
    const Offset(252, 289),
    [0xfffbfaff, 0xffc8eeff, 0xff83c4ff, 0xff4a6bfe, 0xff4043df],
    [0, .095, .28, .68, 1],
    glow: 15,
  );
  band(
    Path()
      ..moveTo(-25, 160)
      ..cubicTo(108, 256, 226, 317, 345, 148),
    const Offset(202, 235),
    const Offset(142, 366),
    [0x77e3faff, 0xffc9edff, 0xff72c4ff, 0xff7770ec],
    [0, .19, .49, 1],
  );
  band(
    Path()
      ..moveTo(-25, 207)
      ..cubicTo(69, 206, 122, 347, 345, 392),
    const Offset(165, 320),
    const Offset(68, 449),
    [0xfff5f1ff, 0xffd8ddff, 0xff8f91ff, 0xff5055d6],
    [0, .28, .74, 1],
    glow: 10,
  );
  band(
    Path()
      ..moveTo(-25, 543)
      ..cubicTo(122, 301, 243, 519, 345, 230),
    const Offset(158, 375),
    const Offset(221, 538),
    [0xffdbddff, 0xffbaa5fc, 0xff7879ef, 0xff89c2ff],
    [0, .21, .53, 1],
    glow: 25,
  );
  band(
    Path()
      ..moveTo(-25, 545)
      ..cubicTo(89, 409, 167, 557, 345, 332),
    const Offset(153, 476),
    const Offset(189, 614),
    [0xffe1fcff, 0xffbde9ff, 0xff78b0ff, 0xff7d75f9],
    [0, .18, .63, 1],
    glow: 7,
  );
  canvas.drawRect(
    rect,
    Paint()
      ..shader = ui.Gradient.radial(const Offset(330, 320), 190, [
        const Color(0xaffad8ff),
        const Color(0x00f7d3ff),
      ]),
  );
  if (dark) {
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          const Offset(270, 480),
          [const Color(0xff464da6), const Color(0xff7b6fea), const Color(0xff373e81)],
          const [0, .5, 1],
        )
        ..blendMode = BlendMode.multiply,
    );
    canvas.drawColor(const Color(0x55081034), BlendMode.srcOver);
  }
  final picture = recorder.endRecording();
  final image = picture.toImageSync(800, 1500);
  picture.dispose();
  return image;
}
