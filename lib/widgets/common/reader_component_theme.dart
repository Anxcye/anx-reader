import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:anx_reader_ui/widgets/theme.dart' show readableAccent;
import 'package:flutter/material.dart';

/// Keeps the library's surface and motion settings in sync with the host.
class ReaderComponentTheme extends StatelessWidget {
  const ReaderComponentTheme({
    super.key,
    required this.child,
    this.ink = false,
    this.motion = true,
    this.highMaterial = true,
    this.radius,
    this.iconStrokeWidth,
    this.seed,
  });

  final Widget child;
  final bool ink, motion, highMaterial;
  final double? radius;
  final double? iconStrokeWidth;
  final Color? seed;

  static Widget ensure(BuildContext context, Widget child) =>
      ui.AnxTheme.maybeOf(context) == null
          ? ReaderComponentTheme(child: child)
          : child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return ui.AnxIconStrokeTheme(
      strokeWidth: ui.AnxIconStrokeTheme.normalize(
          iconStrokeWidth ?? ui.AnxIconStrokeTheme.of(context)),
      child: ui.AnxTheme(
        display: ink
            ? ui.Display.ink
            : highMaterial
                ? ui.Display.liquid
                : ui.Display.soft,
        motion: motion && !MediaQuery.disableAnimationsOf(context),
        dark: dark,
        accentColor: readableAccent(seed ?? scheme.primary, dark),
        cornerRadius: radius ?? ui.AnxTheme.defaultCornerRadius,
        child: child,
      ),
    );
  }
}
