import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

class AnxToast {
  static final host = GlobalKey<ui.AnxToasterState>();

  static Widget wrap(BuildContext context, Widget child) => ui.AnxToaster(
        key: host,
        bottom: MediaQuery.paddingOf(context).bottom + 72,
        dismissLabel: MaterialLocalizations.of(context).closeButtonTooltip,
        expandLabel: L10n.of(context).aiHintExpand,
        foldLabel: L10n.of(context).aiHintCollapse,
        child: child,
      );

  static void show(String message, {Icon? icon, int duration = 2000}) {
    void deliver() {
      host.currentState?.show(
        message,
        icon: ui.AnxGlyph.info,
        leading: icon == null
            ? null
            : Builder(builder: (context) {
                final theme = ui.AnxTheme.of(context);
                return Icon(icon.icon,
                    size: 16, color: icon.color ?? theme.onAccent);
              }),
        duration: Duration(milliseconds: duration),
      );
    }

    if (host.currentState != null) {
      deliver();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => deliver());
    }
  }
}
