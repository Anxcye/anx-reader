import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../src/third_party/liquid_glass_widgets/indicator_lens.dart';
import '../src/third_party/liquid_glass_widgets/lens_content_warp.dart';
import '../src/third_party/liquid_glass_widgets/shader_image_filter.dart';

/// Both passes must be ready before replacing the soft material. Programs
/// are shared, but every visible lens owns its own shader uniforms.
class TabLensPrograms {
  const TabLensPrograms._(this.content, this.backdrop);

  final ui.FragmentProgram content, backdrop;
  static final Future<TabLensPrograms?> _loaded = _load();
  static TabLensPrograms? _ready;
  static TabLensPrograms? get ready => _ready;

  static Future<TabLensPrograms?>? get supported =>
      ui.ImageFilter.isShaderFilterSupported ? _loaded : null;

  static Future<ui.FragmentProgram> _program(String file) async {
    try {
      return await ui.FragmentProgram.fromAsset(
        'packages/anx_reader_ui/shaders/$file.frag',
      );
    } catch (_) {
      // The standalone component preview is the root package.
      return ui.FragmentProgram.fromAsset('shaders/$file.frag');
    }
  }

  static Future<TabLensPrograms?> _load() async {
    try {
      final programs = await Future.wait([
        _program('lens_content_warp'),
        _program('lens_backdrop'),
      ]);
      return _ready = TabLensPrograms._(programs.first, programs.last);
    } catch (error) {
      debugPrint('Tab lens unavailable, using the standard material. $error');
      return null;
    }
  }
}

/// The moving lens has a separate backdrop pass below the warped glyphs.
/// The backdrop texture is in view pixels, including any ancestor transforms.
class TabLensBackdrop extends SingleChildRenderObjectWidget {
  const TabLensBackdrop({
    super.key,
    required this.program,
    required this.radius,
    required this.lift,
    required super.child,
  });

  final ui.FragmentProgram program;
  final double radius, lift;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderTabLens(program, (View.of(context).devicePixelRatio, radius, lift));

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderTabLens renderObject,
  ) {
    renderObject.settings = (View.of(context).devicePixelRatio, radius, lift);
  }
}

class RenderTabLens extends RenderProxyBox {
  RenderTabLens(ui.FragmentProgram program, this._settings)
    : _shaders = [program.fragmentShader(), program.fragmentShader()];

  final List<ui.FragmentShader> _shaders;
  int _next = 0;
  (double, double, double) _settings;
  set settings((double, double, double) value) {
    if (value == _settings) return;
    _settings = value;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty) return;
    const optics = IndicatorLensOptics.native;
    final (dpr, radius, lift) = _settings;
    final bounds = MatrixUtils.transformRect(
      getTransformTo(null),
      Offset.zero & size,
    );
    final ratio = dpr * bounds.height / size.height;
    final shader = _shaders[_next];
    _next = 1 - _next;
    final bilinear = probeShaderFilterQuality(shader);
    // The engine supplies the first two floats (backdrop texture size).
    shader
      ..setFloat(2, bounds.left * dpr)
      ..setFloat(3, bounds.top * dpr)
      ..setFloat(4, bounds.width * dpr)
      ..setFloat(5, bounds.height * dpr)
      ..setFloat(6, radius * ratio)
      ..setFloat(7, ratio)
      ..setFloat(8, optics.backdropDisplacement * ratio * lift)
      ..setFloat(9, optics.backdropBevel * ratio)
      ..setFloat(10, optics.ovalization)
      ..setFloat(11, optics.aberration * ratio * lift)
      ..setFloat(12, optics.aberrationBand * ratio)
      ..setFloat(13, bilinear ? 1 : 0);
    final backdrop = layer as BackdropFilterLayer? ?? BackdropFilterLayer();
    layer = backdrop
      ..filter = createShaderImageFilter(
        shader,
        filterQuality: FilterQuality.low,
      );
    context.pushLayer(backdrop, super.paint, offset);
  }

  @override
  void dispose() {
    for (final shader in _shaders) {
      shader.dispose();
    }
    super.dispose();
  }
}

/// A paint-only selection layer. Both materials keep the original row of
/// buttons as the sole owners of pointer, focus and accessibility actions.
class TabLensContent extends StatelessWidget {
  const TabLensContent({
    super.key,
    required this.shape,
    required this.padding,
    required this.lift,
    required this.dark,
    required this.programs,
    required this.count,
    required this.content,
  });

  final RRect shape;
  final EdgeInsets padding;
  final double lift;
  final bool dark;
  final TabLensPrograms? programs;
  final int count;
  final Widget Function(int index) content;

  @override
  Widget build(BuildContext context) {
    final program = programs?.content;
    // Leave enough texture above and below the track for the raised lens.
    final bleed = program == null ? 0.0 : 12.0;
    final row = Padding(
      padding: padding + EdgeInsets.symmetric(vertical: bleed),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < count; i++)
            Expanded(
              child: Transform.scale(
                scale: program == null ? 1 : 1 + .16 * lift,
                child: content(i),
              ),
            ),
        ],
      ),
    );
    return Positioned(
      top: -bleed,
      bottom: -bleed,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: program == null
              ? ClipPath(clipper: TabLensClipper(shape), child: row)
              : LensContentWarp(
                  program: program,
                  optics: IndicatorLensOptics.native,
                  lift: lift,
                  backdrop: dark
                      ? const Color(0xff2a2a2c)
                      : const Color(0xfff5f5f7),
                  lensGeometry: (_) => (
                    rrect: shape.shift(Offset(0, bleed)),
                    transform: Matrix4.identity(),
                  ),
                  child: row,
                ),
        ),
      ),
    );
  }
}

class TabLensClipper extends CustomClipper<Path> {
  const TabLensClipper(this.shape, {this.inverse = false});

  final RRect shape;
  final bool inverse;

  @override
  Path getClip(Size size) {
    final path = Path()..addRRect(shape);
    if (inverse) {
      path
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size);
    }
    return path;
  }

  @override
  bool shouldReclip(TabLensClipper old) =>
      old.shape != shape || old.inverse != inverse;
}
