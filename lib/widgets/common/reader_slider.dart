import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// Maps the app's existing discrete double ranges to the library's steps.
class ReaderSlider extends StatelessWidget {
  const ReaderSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.format,
  });

  final String label;
  final double value, min, max;
  final int divisions;
  final ValueChanged<double>? onChanged;
  final String Function(double)? format;

  @override
  Widget build(BuildContext context) {
    final displayed = value.clamp(min, max).toDouble();
    final change = onChanged;
    if (change == null) {
      return Slider(
        value: displayed,
        min: min,
        max: max,
        divisions: divisions,
        label: label,
        onChanged: null,
      );
    }
    final l10n = L10n.of(context);
    final step = (max - min) / divisions;
    double at(int i) => i == divisions ? max : min + i * step;
    return ReaderComponentTheme.ensure(
      context,
      ui.AnxSlider(
        label: label,
        value: ((displayed - min) / step).round().clamp(0, divisions),
        divisions: divisions,
        format: (i) => format?.call(at(i)) ?? at(i).toStringAsFixed(0),
        decreaseLabel: l10n.componentDecrease,
        increaseLabel: l10n.componentIncrease,
        onChanged: (i) => change(at(i)),
      ),
    );
  }
}
