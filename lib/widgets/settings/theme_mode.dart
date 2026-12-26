import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/utils/theme_mode_to_string.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/widgets/common/anx_segmented_button.dart';
import 'package:flutter/material.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;

class ChangeThemeMode extends StatelessWidget {
  const ChangeThemeMode({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = Prefs();
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => AnxSegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          SegmentButtonItem(
            value: 'auto',
            label: L10n.of(context).settingsSystemMode,
            icon: const ui.AnxLineIcon(ui.AnxGlyph.contrast, size: 17),
          ),
          SegmentButtonItem(
            value: 'dark',
            label: L10n.of(context).settingsDarkMode,
            icon: const ui.AnxLineIcon(ui.AnxGlyph.moon, size: 17),
          ),
          SegmentButtonItem(
            value: 'light',
            label: L10n.of(context).settingsLightMode,
            icon: const ui.AnxLineIcon(ui.AnxGlyph.sun, size: 17),
          ),
        ],
        selected: {themeModeToString(prefs.themeMode)},
        onSelectionChanged: (selection) =>
            prefs.saveThemeModeToPrefs(selection.first),
      ),
    );
  }
}
