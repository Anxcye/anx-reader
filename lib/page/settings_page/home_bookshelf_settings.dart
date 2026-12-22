import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/bookshelf_folder_style.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/widgets/common/anx_segmented_button.dart';
import 'package:anx_reader/widgets/settings/settings_section.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:anx_reader/widgets/settings/settings_title.dart';
import 'package:flutter/material.dart';

/// Home Navigation, Bottom Bar Behavior & Bookshelf Display Settings (Settings 1.3).
class HomeBookshelfSettings extends StatefulWidget {
  const HomeBookshelfSettings({super.key});

  @override
  State<HomeBookshelfSettings> createState() => _HomeBookshelfSettingsState();
}

class _HomeBookshelfSettingsState extends State<HomeBookshelfSettings> {
  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final isEInk = Prefs().isEInkMode;
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');

    return settingsSections(
      sections: [
        SettingsSection(
          title: Text(l10n.settingsAppearanceBottomNavigatorShow),
          tiles: [
            SettingsTile.switchTile(
              key: const ValueKey('home-settings-auto-hide-bar'),
              title: Text(l10n.settingsAdvancedAutoHideBottomBar),
              leading: const Icon(Icons.vertical_align_bottom),
              enabled: !isEInk,
              description: isEInk ? Text(l10n.eInkSettingDisabledTip) : null,
              initialValue: isEInk ? false : Prefs().autoHideBottomBar,
              onToggle: (value) {
                setState(() => Prefs().autoHideBottomBar = value);
              },
            ),
            if (EnvVar.enableAIFeature)
              SettingsTile.switchTile(
                title: Text(l10n.navBarAI),
                description: Text(
                  isZh
                      ? '控制顶栏与侧边栏的全局 AI 快捷入口'
                      : 'Controls the global AI quick-entry in the top bar and rail',
                ),
                initialValue: Prefs().bottomNavigatorShowAI,
                onToggle: (value) {
                  setState(() => Prefs().bottomNavigatorShowAI = value);
                },
              ),
            SettingsTile.switchTile(
              title: Text(l10n.navBarStatistics),
              initialValue: Prefs().bottomNavigatorShowStatistics,
              onToggle: (value) {
                setState(() => Prefs().bottomNavigatorShowStatistics = value);
              },
            ),
            SettingsTile.switchTile(
              title: Text(l10n.navBarNotes),
              initialValue: Prefs().bottomNavigatorShowNote,
              onToggle: (value) {
                setState(() => Prefs().bottomNavigatorShowNote = value);
              },
            ),
            SettingsTile.switchTile(
              title: Text(l10n.vocabularyTitle),
              description: Text(
                isZh
                    ? '控制阅读器划词收藏与 WebDAV 生词同步（笔记页内保留生词本标签）'
                    : 'Controls in-reader vocabulary capture & WebDAV sync (tab stays in Notes Hub)',
              ),
              initialValue: Prefs().bottomNavigatorShowVocabulary,
              onToggle: (value) {
                setState(() => Prefs().bottomNavigatorShowVocabulary = value);
              },
            ),
          ],
        ),
        SettingsSection(
          title: Text(l10n.settingsBookshelfCover),
          tiles: [
            CustomSettingsTile(
              child: ListTile(
                title: Text(l10n.settingsBookshelfCoverWidth),
                subtitle: Row(
                  children: [
                    Text(Prefs().bookCoverWidth.toStringAsFixed(0)),
                    Expanded(
                      child: Slider(
                        value: Prefs().bookCoverWidth,
                        onChanged: (value) {
                          setState(() => Prefs().bookCoverWidth = value);
                        },
                        max: 260,
                        min: 80,
                        divisions: 18,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            CustomSettingsTile(
              child: ListTile(
                title: Text(l10n.settingsBookshelfFolderStyle),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: AnxSegmentedButton<BookshelfFolderStyle>(
                    segments: [
                      SegmentButtonItem(
                        label: l10n.settingsBookshelfFolderStyleOverlap,
                        value: BookshelfFolderStyle.stacked,
                        icon: const Icon(Icons.layers),
                      ),
                      SegmentButtonItem(
                        label: l10n.settingsBookshelfFolderStyleGrid,
                        value: BookshelfFolderStyle.grid2x2,
                        icon: const Icon(Icons.grid_view),
                      ),
                    ],
                    selected: {Prefs().bookshelfFolderStyle},
                    onSelectionChanged: (value) {
                      setState(() => Prefs().bookshelfFolderStyle = value.first);
                    },
                  ),
                ),
              ),
            ),
            SettingsTile.switchTile(
              title: Text(l10n.settingsBookshelfDefaultCoverShowTitle),
              leading: const Icon(Icons.title),
              initialValue: Prefs().showBookTitleOnDefaultCover,
              onToggle: (value) {
                setState(() => Prefs().showBookTitleOnDefaultCover = value);
              },
            ),
            SettingsTile.switchTile(
              title: Text(l10n.settingsBookshelfDefaultCoverShowAuthor),
              leading: const Icon(Icons.person),
              initialValue: Prefs().showAuthorOnDefaultCover,
              onToggle: (value) {
                setState(() => Prefs().showAuthorOnDefaultCover = value);
              },
            ),
          ],
        ),
      ],
    );
  }
}
