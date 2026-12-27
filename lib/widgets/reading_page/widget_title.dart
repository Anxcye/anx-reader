import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:anx_reader/widgets/reading_page/more_settings/more_settings.dart';
import 'package:flutter/material.dart';

Widget widgetTitle(String title, ReadingSettings? settings) {
  Widget settingsButton = settings == null
      ? const SizedBox(
          height: 48,
        )
      : SizedBox(
          height: 48,
          child: IconButton(
              onPressed: () => showMoreSettings(settings),
              icon: const ui.AnxLineIcon(ui.AnxGlyph.settings)),
        );

  return Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 28,
                fontFamily: 'SourceHanSerif',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          settingsButton,
        ],
      ),
      const Divider(),
    ],
  );
}
