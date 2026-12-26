import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

class StatisticsTips extends StatelessWidget {
  const StatisticsTips({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ReaderComponentTheme.ensure(
        context,
        Center(
            child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ui.AnxStatusView(
              title: l10n.statisticsTips_1,
              detail: l10n.statisticsTips_2,
              glyph: ui.AnxGlyph.chart),
        )));
  }
}
