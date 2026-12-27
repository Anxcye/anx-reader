import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/settings_page/developer/vibration_test_page.dart';
import 'package:anx_reader/service/book.dart' show allowBookExtensions;
import 'package:anx_reader_ui/advanced_samples.dart';
import 'package:anx_reader_ui/reader_pages.dart';
import 'package:anx_reader_ui/line_icon_gallery.dart';
import 'package:anx_reader_ui/preview.dart' as lab;
import 'package:anx_reader_ui/widgets/line_icon.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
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
                leading: const AnxLineIcon(AnxGlyph.grid),
                title: Text(l10n.developerUiPreview),
                trailing: const AnxLineIcon(AnxGlyph.forward),
                onTap: () {
                  final ink = Prefs().eInkMode;
                  final dark = Theme.of(context).brightness == Brightness.dark;
                  Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => lab.PreviewPage(
                        initialMode: ink ? lab.Display.ink : lab.Display.liquid,
                        initiallyDark: dark,
                        embedded: true,
                        initialMotion: Prefs().componentMotion,
                        cornerRadius: Prefs().componentRadius,
                        seed: Theme.of(context).colorScheme.primary,
                        extensions: allowBookExtensions,
                        pickFiles: () async {
                          final result = await FilePicker.platform.pickFiles(
                            allowMultiple: true,
                          );
                          return result?.names.whereType<String>().toList() ??
                              [];
                        },
                        dropBuilder: (child, hover, drop) => DropTarget(
                          onDragEntered: (_) => hover(true),
                          onDragExited: (_) => hover(false),
                          onDragDone: (details) => drop(
                            details.files.map((file) => file.name).toList(),
                          ),
                          child: child,
                        ),
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const AnxLineIcon(AnxGlyph.spark),
                title: Text(l10n.developerAdvancedControls),
                trailing: const AnxLineIcon(AnxGlyph.forward),
                onTap: () {
                  final theme = Theme.of(context);
                  Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => AdvancedSamples(
                        ink: Prefs().eInkMode,
                        dark: theme.brightness == Brightness.dark,
                        motion: Prefs().componentMotion,
                        radius: Prefs().componentRadius,
                        seed: theme.colorScheme.primary,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const AnxLineIcon(AnxGlyph.palette),
                title: Text(l10n.developerVisualStudy),
                trailing: const AnxLineIcon(AnxGlyph.forward),
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => ReaderPagesPreview(
                      compareStyles: true,
                      ink: Prefs().eInkMode,
                      motion: Prefs().componentMotion,
                    ),
                  ),
                ),
              ),
              ListTile(
                leading: const AnxLineIcon(AnxGlyph.shelf),
                title: Text(l10n.developerPagePreview),
                subtitle: Text(l10n.developerPagePreviewHint),
                trailing: const AnxLineIcon(AnxGlyph.forward),
                onTap: () {
                  final color = Theme.of(context).colorScheme.primary;
                  Navigator.of(context).push(
                    CupertinoPageRoute<void>(
                      builder: (_) => ReaderPagesPreview(
                        ink: Prefs().eInkMode,
                        highMaterial: Prefs().componentHighMaterial,
                        motion: Prefs().componentMotion,
                        initialRadius: Prefs().componentRadius.round(),
                        seedColor: color,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const AnxLineIcon(AnxGlyph.sliders),
                title: Text(l10n.developerIconGallery),
                subtitle: Text(l10n.developerIconGalleryHint),
                trailing: const AnxLineIcon(AnxGlyph.forward),
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => LineIconGallery(ink: Prefs().eInkMode),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.vibration_outlined),
                title: const Text('Vibration Test'),
                subtitle: const Text(
                  'Inspect device support and trigger presets',
                ),
                trailing: const AnxLineIcon(AnxGlyph.forward),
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
