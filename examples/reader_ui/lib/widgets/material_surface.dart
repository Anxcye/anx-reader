import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:liquid_glass_shader/liquid_glass_shader.dart';

import 'theme.dart';

/// A surface requests live pixels only when the compositor can supply them.
enum AnxOptics { solid, frosted, refracted }

/// Mark content presented over native views (e.g. the reader's WebView) or
/// other layers that are not guaranteed to be in Flutter's backdrop texture.
/// The restriction follows descendants, including controls in those overlays.
class AnxBackdropScope extends InheritedWidget {
  const AnxBackdropScope({
    super.key,
    required super.child,
    required this.canSample,
  });

  final bool canSample;

  static bool allows(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AnxBackdropScope>()
          ?.canSample ??
      true;

  @override
  bool updateShouldNotify(AnxBackdropScope oldWidget) =>
      canSample != oldWidget.canSample;
}

class AnxMaterial {
  const AnxMaterial._();

  static AnxOptics choose({
    required Display display,
    required bool highContrast,
    required bool canSample,
    required bool supportsShader,
  }) {
    if (display != Display.liquid || highContrast || !canSample) {
      return AnxOptics.solid;
    }
    return supportsShader ? AnxOptics.refracted : AnxOptics.frosted;
  }

  static AnxOptics of(BuildContext context) => choose(
    display: AnxTheme.of(context).display,
    highContrast: MediaQuery.highContrastOf(context),
    canSample: AnxBackdropScope.allows(context),
    supportsShader: ImageFilter.isShaderFilterSupported,
  );

  static bool motion(BuildContext context) =>
      AnxTheme.of(context).motion && !MediaQuery.disableAnimationsOf(context);

  /// Keep the text legible over a busy backdrop. Tint does not depend on
  /// motion or shader readiness, and unsupported platforms remain usable.
  static Color tint(BuildContext context, {double opacity = .88}) {
    final theme = AnxTheme.of(context);
    return of(context) == AnxOptics.solid
        ? theme.panel
        : theme.panel.withValues(alpha: opacity);
  }
}

/// The single live-backdrop primitive. Its clip bounds the work to the
/// floating surface; ordinary rows and resting controls never instantiate it.
/// If the shader fails to load, GlassBackdrop itself uses [fallbackSigma].
/// Docked surfaces have asymmetric corners and use the simpler frost pass.
class AnxMaterialBackdrop extends StatefulWidget {
  const AnxMaterialBackdrop({
    super.key,
    required this.radius,
    required this.child,
    this.band = 14,
    this.bend = 8,
    this.magnify = 1,
    this.dispersion = .018,
    this.specular = .36,
    this.frost = 2,
    this.diffusion = .45,
    this.saturation = 1.15,
    this.dim = 0,
    this.fallbackSigma = 12,
    this.allowRefraction = true,
  });

  final BorderRadius radius;
  final Widget child;
  final double band,
      bend,
      magnify,
      dispersion,
      specular,
      frost,
      diffusion,
      saturation,
      dim,
      fallbackSigma;
  final bool allowRefraction;

  @override
  State<AnxMaterialBackdrop> createState() => _AnxMaterialBackdropState();
}

class _AnxMaterialBackdropState extends State<AnxMaterialBackdrop> {
  // Keep the same ScrollPosition, text focus and gestures when settings
  // change while a modal is open. The keyed content moves between branches.
  final _contentKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final mode = AnxMaterial.of(context);
    final child = KeyedSubtree(key: _contentKey, child: widget.child);
    if (mode == AnxOptics.solid) return child;
    final radius = widget.radius;
    final fallbackSigma = widget.fallbackSigma;
    final symmetric =
        radius.topLeft == radius.topRight &&
        radius.topLeft == radius.bottomLeft &&
        radius.topLeft == radius.bottomRight;
    final fallback = fallbackSigma > 0
        ? ImageFilter.blur(sigmaX: fallbackSigma, sigmaY: fallbackSigma)
        : null;
    return ClipRRect(
      borderRadius: radius,
      child: GlassBackdrop(
        refract:
            mode == AnxOptics.refracted && widget.allowRefraction && symmetric,
        radius: radius.topLeft.x,
        band: widget.band,
        bend: widget.bend,
        magnify: widget.magnify,
        dispersion: widget.dispersion,
        specular: widget.specular,
        frost: widget.frost,
        diffusion: widget.diffusion,
        saturation: widget.saturation,
        dim: widget.dim,
        fallback: fallback,
        child: child,
      ),
    );
  }
}
