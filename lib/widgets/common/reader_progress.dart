import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/widgets.dart';

class ReaderProgress extends StatelessWidget {
  const ReaderProgress({super.key, this.label, this.value});
  final String? label;
  final double? value;

  @override
  Widget build(BuildContext context) => ReaderComponentTheme.ensure(
        context,
        ui.AnxProgress(
          label: label ?? L10n.of(context).bookshelfProgress,
          value: value?.clamp(0.0, 1.0),
        ),
      );
}
