import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

AppBar settingsAppBar(String title, BuildContext context) {
  return AppBar(
    leading: IconButton(
      icon: const ui.AnxLineIcon(ui.AnxGlyph.back),
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: () {
        Navigator.pop(context);
      },
    ),
    title: Text(title),
  );
}
