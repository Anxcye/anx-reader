import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/settings_page/developer/vibration_test_page.dart';
import 'package:anx_reader_ui/line_icon_gallery.dart';
import 'package:anx_reader_ui/preview.dart' as lab;
import 'package:anx_reader_ui/settings_preview.dart';
import 'package:anx_reader_ui/widgets/line_icon.dart';
import 'package:anx_reader_ui/widgets/paper_palette.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class DeveloperOptionsPage extends StatelessWidget {
  const DeveloperOptionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Developer Options')),
      body: AnimatedBuilder(
        animation: Prefs(),
        builder: (context, _) {
          final enabled = Prefs().developerOptionsEnabled;
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              SwitchListTile(
                title: const Text('Enable Developer Options'),
                subtitle: const Text(
                  'Toggle off to hide developer entries in settings',
                ),
                value: enabled,
                onChanged: (value) {
                  Prefs().developerOptionsEnabled = value;
                  if (!value && Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.widgets_outlined),
                title: Text(l10n.developerUiPreview),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  final ink = Prefs().eInkMode;
                  final dark = Theme.of(context).brightness == Brightness.dark;
                  Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => lab.PreviewPage(
                        initialMode: ink ? lab.Display.ink : lab.Display.liquid,
                        initiallyDark: dark,
                        embedded: true,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const AnxLineIcon(AnxGlyph.settings),
                title: Text(l10n.developerSettingsPreview),
                subtitle: Text(l10n.developerSettingsPreviewHint),
                trailing: const AnxLineIcon(AnxGlyph.forward),
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => AnxSettingsPreview(ink: Prefs().eInkMode),
                  ),
                ),
              ),
              ListTile(
                leading: const AnxLineIcon(AnxGlyph.sliders),
                title: Text(l10n.developerIconGallery),
                subtitle: Text(l10n.developerIconGalleryHint),
                trailing: const AnxLineIcon(AnxGlyph.forward),
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (context) {
                      final palette = paperPreviewColors(
                        dark: Theme.of(context).brightness == Brightness.dark,
                        highContrast: MediaQuery.highContrastOf(context),
                      );
                      return Scaffold(
                        backgroundColor: palette.surface,
                        appBar: AppBar(
                          title: Text(l10n.developerIconGallery),
                          backgroundColor: palette.surface,
                          foregroundColor: palette.onSurface,
                          scrolledUnderElevation: 0,
                          leading: IconButton(
                            tooltip: MaterialLocalizations.of(context)
                                .backButtonTooltip,
                            icon: const AnxLineIcon(AnxGlyph.back),
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        ),
                        body: const SafeArea(
                          top: false,
                          child: LineIconGallery(),
                        ),
                      );
                    },
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.vibration_outlined),
                title: const Text('Vibration Test'),
                subtitle: const Text(
                  'Inspect device support and trigger presets',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).push(
                    CupertinoPageRoute(
                      builder: (context) => const VibrationTestPage(),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
