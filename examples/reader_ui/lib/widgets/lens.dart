import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'theme.dart';
import 'material_surface.dart';

/// The host owns the image. Sampling it avoids screen captures and works
/// with CanvasKit as well as Impeller. It must cover the whole control group.
class AnxBackdrop extends InheritedWidget {
  const AnxBackdrop({
    required this.image,
    required this.program,
    required super.child,
    super.key,
  });
  final ui.Image image;
  final ui.FragmentProgram program;

  @override
  bool updateShouldNotify(AnxBackdrop oldWidget) =>
      oldWidget.image != image || oldWidget.program != program;
}

/// Sends pointer coordinates to the nearest lens, without moving its label.
class LensTouch extends InheritedWidget {
  const LensTouch(this.pressure, this.point, {required super.child, super.key});
  final double pressure;
  final Offset point;
  @override
  bool updateShouldNotify(LensTouch oldWidget) =>
      pressure != oldWidget.pressure || point != oldWidget.point;
}

enum Finish { primary, neutral, inset, handle }

class AnxSurface extends StatelessWidget {
  const AnxSurface({
    this.finish = Finish.neutral,
    required this.child,
    super.key,
  });
  final Finish finish;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final backdrop = AnxMaterial.of(context) != AnxOptics.solid
        ? context.dependOnInheritedWidgetOfExactType<AnxBackdrop>()
        : null;
    final primary = finish == Finish.primary;
    final inset = finish == Finish.inset;
    final handle = finish == Finish.handle;
    final tint = switch (finish) {
      Finish.primary => s.accent.withValues(alpha: .88),
      Finish.neutral => s.panel.withValues(alpha: s.dark ? .48 : .38),
      Finish.inset => s.panel.withValues(alpha: .29),
      Finish.handle => s.panel.withValues(alpha: .76),
    };
    final base = primary
        ? s.accent
        : inset
        ? s.wash
        : s.panel;
    final shadow = primary ? s.accent : const Color(0xff10142f);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backdrop == null ? base : null,
        borderRadius: s.corners(100, scale: handle ? .68 : .82),
        border: s.ink ? Border.all(color: s.text, width: 1.45) : null,
        boxShadow: s.ink || inset || s.paper || s.airy
            ? null
            : [
                BoxShadow(
                  color: shadow.withValues(alpha: s.liquid ? .16 : .08),
                  blurRadius: handle ? 5 : 12,
                  offset: Offset(0, handle ? 2 : 4),
                ),
                BoxShadow(
                  color: shadow.withValues(alpha: .10),
                  blurRadius: 2,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
      child: backdrop != null
          ? _Lens(backdrop: backdrop, tint: tint, child: child)
          : DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: s.corners(100, scale: handle ? .68 : .82),
                border: s.study != null && !primary
                    ? Border.all(color: s.line)
                    : s.ink || inset
                    ? null
                    : Border.all(
                        color: const Color(0xffffffff).withValues(
                          alpha: primary
                              ? .22
                              : s.dark
                              ? .105
                              : .65,
                        ),
                        width: 1,
                      ),
              ),
              child: child,
            ),
    );
  }
}

class _Lens extends StatefulWidget {
  const _Lens({
    required this.backdrop,
    required this.tint,
    required this.child,
  });
  final AnxBackdrop backdrop;
  final Color tint;
  final Widget child;
  @override
  State<_Lens> createState() => _LensState();
}

class _LensState extends State<_Lens> {
  late ui.FragmentShader shader = widget.backdrop.program.fragmentShader();
  @override
  void didUpdateWidget(_Lens oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.backdrop.program != oldWidget.backdrop.program) {
      shader.dispose();
      shader = widget.backdrop.program.fragmentShader();
    }
  }

  @override
  void dispose() {
    shader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final touch = context.dependOnInheritedWidgetOfExactType<LensTouch>();
    final origin = context
        .getElementForInheritedWidgetOfExactType<AnxBackdrop>()!;
    return CustomPaint(
      painter: _GlassPainter(
        context,
        origin,
        shader,
        widget.backdrop.image,
        widget.tint,
        touch?.point ?? Offset.zero,
        touch?.pressure ?? 0,
      ),
      child: widget.child,
    );
  }
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(
    this.element,
    this.origin,
    this.shader,
    this.image,
    this.tint,
    this.touch,
    this.pressure,
  );
  final BuildContext element, origin;
  final ui.FragmentShader shader;
  final ui.Image image;
  final Color tint;
  final Offset touch;
  final double pressure;
  @override
  void paint(Canvas canvas, Size size) {
    final box = element.findRenderObject()! as RenderBox;
    final parent = origin.findRenderObject()! as RenderBox;
    final offset = box.localToGlobal(Offset.zero, ancestor: parent);
    final values = [
      size.width,
      size.height,
      offset.dx,
      offset.dy,
      parent.size.width,
      parent.size.height,
      tint.r,
      tint.g,
      tint.b,
      tint.a,
      touch.dx,
      touch.dy,
      pressure,
    ];
    for (final (i, value) in values.indexed) {
      shader.setFloat(i, value);
    }
    shader.setImageSampler(0, image);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_GlassPainter old) => true;
}
