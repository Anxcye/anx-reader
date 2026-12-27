import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// Host adapter for the unified selection field. The current value is always
/// controlled by the caller, so rebuilding after a preference change updates it.
class ReaderDropdown<T extends Object> extends StatelessWidget {
  const ReaderDropdown({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.description,
    this.showLabel = true,
    this.singleLineAnchor = false,
    this.optionGlyphs = const {},
    this.actionOptions = const {},
    this.minMenuWidth = 240,
  });

  final String label;
  final String? description;
  final Map<T, String> options;
  final T? value;
  final ValueChanged<T>? onChanged;
  final bool showLabel;
  final bool singleLineAnchor;
  final Map<T, ui.AnxGlyph> optionGlyphs;
  final Set<T> actionOptions;
  final double minMenuWidth;

  @override
  Widget build(BuildContext context) => ReaderComponentTheme.ensure(
        context,
        ui.AnxDropdown<T>(
          label: label,
          closeLabel: MaterialLocalizations.of(context).closeButtonTooltip,
          options: options,
          value: value,
          onChanged: onChanged,
          description: description,
          showLabel: showLabel,
          singleLineAnchor: singleLineAnchor,
          optionGlyphs: optionGlyphs,
          actionOptions: actionOptions,
          minMenuWidth: minMenuWidth,
        ),
      );
}
