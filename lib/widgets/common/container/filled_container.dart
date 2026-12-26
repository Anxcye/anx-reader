import 'package:anx_reader_ui/anx_ui.dart' show AnxTheme;
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/widgets/common/container/base_rounded_container.dart';
import 'package:anx_reader/widgets/common/container/outlined_container.dart';
import 'package:flutter/material.dart';

class FilledContainer extends BaseRoundedContainer {
  const FilledContainer({
    super.key,
    required super.child,
    super.width,
    super.height,
    super.padding,
    super.margin,
    this.color,
    this.fill = false,
    super.radius,
    super.constraints,
    super.animationDuration,
    super.animationCurve,
  });

  final Color? color;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    if (Prefs().eInkMode && !fill) {
      return OutlinedContainer(
        width: width,
        height: height,
        padding: padding,
        margin: margin,
        radius: radius,
        constraints: constraints,
        animationDuration: animationDuration,
        animationCurve: animationCurve,
        child: child,
      );
    }

    return super.build(context);
  }

  @override
  ShapeDecoration decoration(
    BuildContext context,
    BorderRadiusGeometry borderRadius,
  ) {
    final theme = AnxTheme.maybeOf(context);
    final Color effectiveColor =
        color ?? theme?.panel ?? Theme.of(context).colorScheme.surfaceContainer;

    return buildShapeDecoration(
      color: effectiveColor,
      borderSide: BorderSide(
          color: color == null && !fill
              ? theme?.line ?? Colors.transparent
              : Colors.transparent,
          width: .8,
          strokeAlign: BorderSide.strokeAlignOutside),
      borderRadius: borderRadius,
    );
  }
}
