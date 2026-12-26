import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_progress.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// Discrete preferences use exact step indices. Continuous values and seeks
/// can commit separately from the lightweight drag preview.
class ReaderSlider extends StatelessWidget {
  const ReaderSlider({
    super.key,
    required this.label,
    required this.value,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.onChanged,
    this.onChangeEnd,
    this.format,
  })  : assert(min < max),
        assert(divisions == null || divisions > 0);

  final String label;
  final double value, min, max;
  final int? divisions;
  final ValueChanged<double>? onChanged, onChangeEnd;
  final String Function(double)? format;

  @override
  Widget build(BuildContext context) {
    final displayed = value.clamp(min, max);
    final change = onChanged;
    final steps = divisions;
    final l10n = L10n.of(context);
    String text(double v) => format?.call(v) ?? v.toStringAsFixed(0);
    if (change == null && onChangeEnd == null) {
      return Semantics(
          label: label,
          value: text(displayed),
          enabled: false,
          child: ExcludeSemantics(
            child: SizedBox(
                height: 46,
                child: Center(
                    child: ReaderProgress(
                        label: label, value: (displayed - min) / (max - min)))),
          ));
    }
    if (steps == null || onChangeEnd != null || change == null) {
      return ReaderComponentTheme.ensure(
          context,
          ui.AnxContinuousSlider(
            label: label,
            value: displayed,
            min: min,
            max: max,
            divisions: steps,
            format: text,
            onChanged: change,
            onChangeEnd: onChangeEnd,
            decreaseLabel: l10n.componentDecrease,
            increaseLabel: l10n.componentIncrease,
          ));
    }
    final step = (max - min) / steps;
    double at(int i) => i == steps ? max : min + i * step;
    return ReaderComponentTheme.ensure(
        context,
        ui.AnxSlider(
          label: label,
          value: ((displayed - min) / step).round().clamp(0, steps),
          divisions: steps,
          format: (i) => text(at(i)),
          decreaseLabel: l10n.componentDecrease,
          increaseLabel: l10n.componentIncrease,
          onChanged: (i) => change(at(i)),
        ));
  }
}
