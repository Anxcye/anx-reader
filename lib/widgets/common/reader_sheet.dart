import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

Future<T?> showReaderSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double initialHeight = .46,
}) {
  final theme = ui.AnxTheme.maybeOf(context);
  final l10n = L10n.of(context);
  final close = MaterialLocalizations.of(context).closeButtonTooltip;
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: false,
    barrierLabel: close,
    barrierColor: Colors.transparent,
    barrierDismissible: true,
    transitionDuration: theme?.motion == false
        ? Duration.zero
        : const Duration(milliseconds: 310),
    pageBuilder: (context, animation, _) => ReaderComponentTheme.ensure(
      context,
      Builder(builder: (context) {
        final motion = ui.AnxTheme.of(context).motion;
        void dismiss() => Navigator.of(context).pop();
        return SafeArea(
          minimum: const EdgeInsets.all(8),
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: ui.AnxSheetLayer(
              animation: motion ? animation : const AlwaysStoppedAnimation(1.0),
              dismissLabel: close,
              onDismiss: dismiss,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Material(
                  type: MaterialType.transparency,
                  child: ui.AnxSnapSheet(
                    initialHeight: initialHeight,
                    expandLabel: l10n.aiHintExpand,
                    collapseLabel: l10n.aiHintCollapse,
                    onDismiss: dismiss,
                    children: [Builder(builder: builder)],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    ),
  );
}
