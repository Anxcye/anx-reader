import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

/// Keep row geometry stable while revealing shortcuts. Long press stays with
/// the row, e.g. for note selection. A secondary click opens the same actions.
class ReaderSwipeRow extends StatelessWidget {
  const ReaderSwipeRow({super.key, required this.actions, required this.child});
  final List<ui.AnxMenuItem> actions;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ReaderComponentTheme.ensure(
      context,
      ui.AnxContextMenu(
        items: actions,
        label: l10n.componentShowActions,
        closeLabel: MaterialLocalizations.of(context).closeButtonTooltip,
        longPress: false,
        anchorBuilder: (context, open) => ui.AnxSwipeActions(
          actions: actions,
          bothDirections: true,
          maintainChildWidth: true,
          showLabel: l10n.componentShowActions,
          hideLabel: l10n.componentHideActions,
          child: child,
        ),
      ),
    );
  }
}
