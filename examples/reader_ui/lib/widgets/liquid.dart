import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart' show kPressTimeout;
import 'package:flutter/widgets.dart';

import '../src/third_party/liquid_glass_widgets/lens_inner_shadow_painter.dart';
import 'liquid_motion.dart';
import 'material_surface.dart';
import 'tab_lens.dart';
import 'theme.dart';

export 'liquid_motion.dart';

enum LensKind { handle, segment, tab, bar }

/// The only layer that reads pixels behind a control. A floating bar frosts
/// the page. A moving lens keeps the track and glyphs underneath it sharp.
class LiquidLens extends StatelessWidget {
  const LiquidLens({
    super.key,
    required this.radius,
    required this.lift,
    this.base,
    this.light = 0,
    this.programs,
    this.kind = LensKind.handle,
    this.child = const SizedBox.expand(),
  });

  final BorderRadius radius;
  final double lift, light;
  final Color? base;
  final LensKind kind;
  final TabLensPrograms? programs;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    final t = lift.clamp(0.0, 1.0);
    final optics = AnxMaterial.of(context);
    final contrast = optics == AnxOptics.solid;
    final bar = kind == LensKind.bar;
    if (kind == LensKind.tab) {
      final program = optics == AnxOptics.refracted ? programs?.backdrop : null;
      if (program == null) {
        return DecoratedBox(
          decoration: BoxDecoration(borderRadius: radius, color: s.accent),
        );
      }
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            width: .8,
            strokeAlign: BorderSide.strokeAlignOutside,
            color: const Color(0xff142039).withValues(alpha: t * .28),
          ),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: TabLensBackdrop(
            program: program,
            radius: radius.topLeft.x,
            lift: 1 - (1 - t) * (1 - t),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  width: .8,
                  color: const Color(0xffffffff).withValues(alpha: .54 * t),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final tint = bar
        ? s.panel.withValues(
            alpha: contrast
                ? 1
                : s.dark
                ? .46
                : .32,
          )
        : Color.lerp(
            base ?? const Color(0x00ffffff),
            s.panel.withValues(alpha: contrast && base != null ? 1 : .08),
            t,
          )!;
    const white = Color(0xffffffff);
    final opacity = bar || base != null ? 1.0 : t;
    final shine = (base == null ? .14 : .46) * t;
    final rim = bar
        ? (s.dark ? .19 : .24)
        : (s.dark ? .22 + t * .32 : .42 + .21 * t);
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        gradient: bar
            ? LinearGradient(
                begin: Alignment(light * .36, -1),
                end: Alignment(-light * .12, 1),
                colors: [
                  Color.alphaBlend(
                    white.withValues(alpha: s.dark ? .1 : .23),
                    tint,
                  ),
                  tint,
                  Color.alphaBlend(
                    white.withValues(alpha: s.dark ? .06 : .16),
                    tint,
                  ),
                ],
              )
            : RadialGradient(
                center: Alignment(light * .78, -1),
                radius: 1.1,
                colors: [
                  Color.alphaBlend(
                    white.withValues(alpha: shine * (s.dark ? .35 : .68)),
                    tint,
                  ),
                  tint,
                ],
              ),
        borderRadius: radius,
        border: Border.all(
          width: bar ? .8 : .65,
          color: white.withValues(alpha: rim * opacity),
        ),
      ),
      child: child,
    );
    // A resting thumb is a plain painted surface, including in long lists.
    if (!contrast && (bar || t > 0)) {
      body = AnxMaterialBackdrop(
        radius: radius,
        band: bar ? 16 : 9,
        bend: bar ? 18 : (kind == LensKind.segment ? 7 : 6.5) * t,
        magnify: bar ? 1 : 1 + .14 * t,
        dispersion: bar ? .025 : .055,
        specular: bar ? .4 : .62 * t,
        frost: bar ? 1.8 : 0,
        diffusion: bar ? .55 : 0,
        saturation: bar ? 1.75 : 1,
        dim: bar && s.dark ? .39 : 0,
        fallbackSigma: bar ? 13 : .85,
        child: body,
      );
    }
    return CustomPaint(
      painter: _LensShadow(radius, bar, t, opacity),
      child: body,
    );
  }
}

/// Exclude the interior before the backdrop is sampled. Otherwise the shadow
/// darkens the glyphs and track seen through the lens.
class _LensShadow extends CustomPainter {
  const _LensShadow(this.radius, this.bar, this.lift, this.opacity);
  final BorderRadius radius;
  final bool bar;
  final double lift, opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final shape = radius.toRRect(bounds).scaleRadii();
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(bounds.inflate(44))
        ..addRRect(shape),
    );
    final shadow = BoxShadow(
      color: const Color(
        0xff091329,
      ).withValues(alpha: (bar ? .09 : .12 - .025 * lift) * opacity),
      blurRadius: bar ? 18 : 5 + 7 * lift,
      offset: Offset(0, bar ? 3 : 1.5 + .5 * lift),
    );
    canvas.drawRRect(shape.shift(shadow.offset), shadow.toPaint());
    canvas.drawRRect(
      shape.inflate(.55),
      Paint()
        ..color = const Color(
          0xff11172c,
        ).withValues(alpha: (bar ? .24 : .28) * opacity),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LensShadow old) =>
      old.radius != radius ||
      old.bar != bar ||
      old.lift != lift ||
      old.opacity != opacity;
}

/// Navigation and segments share one continuous indicator. Buttons still own
/// taps, focus and semantics. A horizontal drag only commits on release.
class LiquidSelector extends StatefulWidget {
  const LiquidSelector({
    super.key,
    required this.selected,
    required this.count,
    required this.onChanged,
    required this.itemBuilder,
    this.tabContent,
    this.programs,
  });

  final int selected, count;
  final ValueChanged<int> onChanged;
  final Widget Function(int index, double strength, RRect? cutout) itemBuilder;
  final Widget Function(int index)? tabContent;
  final TabLensPrograms? programs;
  bool get navigation => tabContent != null;

  @override
  State<LiquidSelector> createState() => _LiquidSelectorState();
}

class _LiquidSelectorState extends State<LiquidSelector> {
  Offset? pointer;
  double _origin = 0;
  Timer? _previewDelay;
  bool _preview = false;

  void press(DragDownDetails details) {
    setState(() {
      pointer = details.localPosition;
      _origin = details.localPosition.dx;
      _preview = !widget.navigation;
    });
    // Lift on contact. Wait for the tap deadline before travelling so that
    // a quick scrub does not first lunge towards the tab under the finger.
    if (widget.navigation) {
      _previewDelay?.cancel();
      _previewDelay = Timer(kPressTimeout, () {
        if (pointer != null && !dragging) setState(() => _preview = true);
      });
    }
  }

  @override
  void dispose() {
    _previewDelay?.cancel();
    super.dispose();
  }

  bool dragging = false;

  void clear() {
    if (pointer == null) return;
    _previewDelay?.cancel();
    setState(() {
      pointer = null;
      dragging = false;
    });
  }

  @override
  void didUpdateWidget(LiquidSelector old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count) {
      _previewDelay?.cancel();
      pointer = null;
      dragging = false;
    }
  }

  double get inset => 4;
  double get height => widget.navigation ? 54 : 40;
  int get last => widget.count - 1;

  void follow(Offset local) {
    if (pointer == null) return;
    setState(() {
      dragging = true;
      pointer = local;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(
      builder: (context, constraints) {
        final slot = math.max(
          1.0,
          (constraints.maxWidth - 2 * inset) / widget.count,
        );
        double index(Offset local) {
          final x = rtl ? constraints.maxWidth - local.dx : local.dx;
          return (x - inset) / slot - .5;
        }

        final raw = pointer == null || (!dragging && !_preview)
            ? widget.selected.toDouble()
            : index(pointer!);
        final clamped = raw.clamp(0.0, last.toDouble());
        // Limit overscroll in pixels even on a wide two-item bar.
        final over = (raw - clamped) * slot;
        final rubber = over / (1 + over.abs() / 9);
        final target = dragging
            ? clamped + rubber / slot
            : clamped.roundToDouble();
        return Listener(
          onPointerCancel: (_) => clear(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragDown: press,
            onHorizontalDragStart: (e) {
              if (pointer == null) return;
              // With no scrollable ancestor the horizontal recognizer may win
              // by default when vertical movement rejects a child tap.
              final delta = e.localPosition - pointer!;
              if (delta.dy.abs() > delta.dx.abs()) {
                clear();
              } else {
                follow(e.localPosition);
              }
            },
            onHorizontalDragUpdate: (e) => follow(e.localPosition),
            onHorizontalDragCancel: clear,
            onHorizontalDragEnd: (_) {
              if (!dragging || pointer == null) return;
              final next = index(pointer!).round().clamp(0, last);
              clear();
              if (next != widget.selected) widget.onChanged(next);
            },
            child: SizedBox(
              height: height + inset * 2,
              child: LiquidMotion(
                position: target,
                unitWidth: slot,
                pressed: pointer != null,
                tracking: dragging,
                itemCount: widget.count,
                dragOffset: widget.navigation && dragging
                    ? pointer!.dx - _origin
                    : 0,
                builder: (motion) => frame(constraints.maxWidth, slot, motion),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget frame(double width, double slot, LensFrame motion) {
    final s = AnxTheme.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final nav = widget.navigation;
    final programs = widget.programs;
    final glass = programs != null;
    final lift = motion.lift.clamp(0.0, 1.0);
    final x = motion.position.clamp(-9 / slot, last + 9 / slot);
    final center = (x + .5) * slot + inset;
    final radius = s.corners(nav ? 32 : 24);
    final jelly = rtl ? motion.jelly.mirrored : motion.jelly;
    final base = Rect.fromCenter(
      center: Offset(rtl ? width - center : center, height / 2 + inset),
      width: slot + (nav ? 24 : 10) * lift,
      height: height + (nav ? 16 : 10) * lift,
    );
    final transformed = MatrixUtils.transformRect(jelly.matrixFor(base), base);
    // Only the outside edge is pinned, including on a narrow RTL bar.
    final indicator = nav
        ? Rect.fromLTRB(
            transformed.left.clamp(0.0, width),
            transformed.top,
            transformed.right.clamp(0.0, width),
            transformed.bottom,
          )
        : transformed;
    final lensRadius = nav && !glass
        ? s.corners(24, scale: .78)
        : s.corners(32, scale: .84 + .16 * lift);
    final shape = lensRadius.toRRect(indicator).scaleRadii();
    final light = 2 * indicator.center.dx / math.max(1.0, width) - 1;
    // A solid selection also needs two colours when its edge crosses
    // a label. Blending the whole label would wash out the uncovered half.
    final masked = nav && (lift > 0 || (x - x.round()).abs() > .001);
    final padding = EdgeInsets.all(inset);

    Widget item(int i) {
      final strength = masked ? 0.0 : (1 - (x - i).abs()).clamp(0.0, 1.0);
      final origin = Offset(inset + (rtl ? last - i : i) * slot, inset);
      final cutout = masked ? shape.shift(-origin) : null;
      return Expanded(child: widget.itemBuilder(i, strength, cutout));
    }

    final swell = (nav ? .04 : .018) * motion.pressure;
    // The home bar has a minimum of 10 logical pixels on either side.
    final growth = nav ? math.min(14.0, width * swell) : width * swell;
    final barScale = 1 + growth / math.max(1.0, width);
    final background = nav
        ? (glass
              ? s.accent.withValues(
                  alpha: .16 * (1 - lift / .15).clamp(0.0, 1.0),
                )
              : s.accent)
        : s.panel.withValues(alpha: 1 - lift);

    return Transform.translate(
      offset: Offset(motion.sway.clamp(-2.0, 2.0), 0),
      transformHitTests: false,
      child: Transform.scale(
        scaleX: barScale,
        scaleY: 1 + swell,
        transformHitTests: false,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            if (glass)
              LiquidLens(
                kind: LensKind.bar,
                radius: radius,
                lift: lift,
                light: light,
              )
            else
              _FallbackTrack(
                nav: nav,
                radius: radius,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: nav
                        ? AnxMaterial.tint(context, opacity: .9)
                        : s.wash.withValues(alpha: .89),
                    borderRadius: radius,
                    border: Border.all(color: s.line),
                    boxShadow: nav && !s.ink
                        ? [
                            BoxShadow(
                              color: s.text.withValues(alpha: .055),
                              offset: const Offset(0, 5),
                              blurRadius: 20,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            Positioned.fromRect(
              rect: indicator,
              child: nav && !glass && lift > 0
                  ? LiquidLens(
                      kind: LensKind.tab,
                      radius: lensRadius,
                      lift: lift,
                    )
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        color: background,
                        borderRadius: lensRadius,
                        boxShadow: nav
                            ? null
                            : [
                                BoxShadow(
                                  color: const Color(
                                    0xff0e1631,
                                  ).withValues(alpha: .12 * (1 - lift)),
                                  blurRadius: 5,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                    ),
            ),
            Padding(
              key: const ValueKey('selector-buttons'),
              padding: padding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (var i = 0; i < widget.count; i++) item(i)],
              ),
            ),
            if (lift > 0 && (!nav || glass))
              Positioned.fromRect(
                rect: indicator,
                child: IgnorePointer(
                  child: LiquidLens(
                    kind: nav ? LensKind.tab : LensKind.segment,
                    radius: lensRadius,
                    lift: lift,
                    light: light,
                    programs: programs,
                  ),
                ),
              ),
            if (masked)
              TabLensContent(
                shape: shape,
                padding: padding,
                lift: lift,
                dark: s.dark,
                programs: programs,
                count: widget.count,
                content: widget.tabContent!,
              ),
            if (glass && lift > 0)
              Positioned.fromRect(
                rect: indicator,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: LensInnerShadowPainter(
                      borderRadius: shape.tlRadiusX,
                      opacity: lift,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FallbackTrack extends StatelessWidget {
  const _FallbackTrack({
    required this.nav,
    required this.radius,
    required this.child,
  });
  final bool nav;
  final BorderRadius radius;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!nav || AnxMaterial.of(context) == AnxOptics.solid) return child;
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: child,
      ),
    );
  }
}
