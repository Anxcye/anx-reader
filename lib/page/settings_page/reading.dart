import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/settings_page/subpage/chapter_split_rules_page.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/reading_settings.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/style_settings.dart';
import 'package:anx_reader/widgets/settings/settings_section.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:anx_reader/widgets/settings/settings_title.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ReadingSettings extends ConsumerStatefulWidget {
  const ReadingSettings({super.key});

  @override
  ConsumerState<ReadingSettings> createState() => _ReadingSettingsState();
}

class _ReadingSettingsState extends ConsumerState<ReadingSettings> {
  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return settingsSections(sections: [
      SettingsSection(title: Text(l10n.readingPageReading), tiles: [
        CustomSettingsTile(child: ReadingMoreSettings()),
      ]),
      SettingsSection(title: Text(l10n.readingPageStyle), tiles: [
        CustomSettingsTile(child: StyleSettings()),
      ]),
      SettingsSection(title: Text(l10n.eBookProcess), tiles: [
        SettingsTile.navigation(
          key: const ValueKey('reading-chapter-splitting-tile'),
          leading: const Icon(Icons.auto_stories_outlined),
          title: Text(l10n.chapterSplitting),
          onPressed: (_) {
            Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (context) => const ChapterSplitRulesPage(),
              ),
            );
          },
        ),
      ]),
    ]);
  }
}
