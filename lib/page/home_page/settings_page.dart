import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/bookshelf_folder_style.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/iap_page.dart';
import 'package:anx_reader/page/settings_page/advanced.dart';
import 'package:anx_reader/page/settings_page/ai.dart';
import 'package:anx_reader/page/settings_page/appearance.dart';
import 'package:anx_reader/page/settings_page/developer/developer_options_page.dart';
import 'package:anx_reader/page/settings_page/display_eink.dart';
import 'package:anx_reader/page/settings_page/home_bookshelf_settings.dart';
import 'package:anx_reader/page/settings_page/interaction.dart';
import 'package:anx_reader/page/settings_page/narrate.dart';
import 'package:anx_reader/page/settings_page/reading.dart';
import 'package:anx_reader/page/settings_page/settings_page.dart';
import 'package:anx_reader/page/settings_page/storege.dart';
import 'package:anx_reader/page/settings_page/sync.dart';
import 'package:anx_reader/page/settings_page/translate.dart';
import 'package:anx_reader/page/settings_page/wireless_transfer.dart';
import 'package:anx_reader/providers/ai_providers.dart';
import 'package:anx_reader/providers/iap.dart';
import 'package:anx_reader/service/dictionary/local_dictionary.dart';
import 'package:anx_reader/service/iap/iap_service.dart';
import 'package:anx_reader/service/wireless_transfer_server.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/widgets/settings/about.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:anx_reader/widgets/settings/settings_section.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsx_plus/iconsx_plus.dart';
import 'package:pubspec_parse/pubspec_parse.dart';

class _SettingsEntry {
  const _SettingsEntry({
    required this.id,
    required this.groupId,
    required this.title,
    required this.icon,
    required this.badgeColor,
    required this.keywords,
    required this.pageBuilder,
    this.valueText,
    this.standalonePage = false,
  });

  final String id;
  final String groupId;
  final String title;
  final IconData icon;
  final Color badgeColor;
  final List<String> keywords;
  final WidgetBuilder pageBuilder;
  final String? valueText;
  final bool standalonePage;

  String? matchedKeyword(String normalizedQuery) {
    if (title.toLowerCase().contains(normalizedQuery)) return null;
    for (final kw in keywords) {
      if (kw.toLowerCase().contains(normalizedQuery)) return kw;
    }
    return null;
  }

  bool matches(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (title.toLowerCase().contains(normalizedQuery)) return true;
    return keywords.any((kw) => kw.toLowerCase().contains(normalizedQuery));
  }
}

class _SettingsGroup {
  const _SettingsGroup({
    required this.id,
    required this.title,
  });

  final String id;
  final String title;
}

/// Unified Apple (iOS / iPadOS) Inset Grouped Settings center.
/// Eliminates the legacy "Settings -> More Settings" intermediary screen,
/// provides instant keyword search across consolidated categories, adapts to
/// iPadOS Master-Detail split view on wide screens (>= 720dp), and degrades to
/// crisp monochrome print styling in E-INK mode.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({
    super.key,
    this.controller,
    this.showBackButton = false,
  });

  final ScrollController? controller;
  final bool showBackButton;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  static const double _splitBreakpoint = 720.0;

  late final ScrollController _scrollController =
      widget.controller ?? ScrollController();
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _selectedEntryId = 'appearance';
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final pubspecContent = await rootBundle.loadString('pubspec.yaml');
      final pubspec = Pubspec.parse(pubspecContent);
      if (mounted) {
        setState(() => _appVersion = 'v${pubspec.version}');
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _scrollController.dispose();
    }
    _searchController.dispose();
    super.dispose();
  }

  String _appearanceSummary(L10n l10n) {
    if (Prefs().isEInkMode) return l10n.deviceDisplayEInk;
    return switch (Prefs().themeMode) {
      ThemeMode.dark => l10n.settingsDarkMode,
      ThemeMode.light => l10n.settingsLightMode,
      ThemeMode.system => l10n.settingsSystemMode,
    };
  }

  String _displayEInkSummary(BuildContext context, L10n l10n) {
    if (Prefs().isEInkMode) {
      final interval = Prefs().eInkFullRefreshInterval;
      if (interval == 0) {
        return '${l10n.deviceDisplayEInk} · ${l10n.settingsRefreshManual}';
      }
      return '${l10n.deviceDisplayEInk} · $interval';
    }
    return l10n.deviceDisplayStandard;
  }

  String _homeBookshelfSummary(L10n l10n) {
    return Prefs().bookshelfFolderStyle == BookshelfFolderStyle.grid2x2
        ? l10n.settingsBookshelfFolderStyleGrid
        : l10n.settingsBookshelfFolderStyleOverlap;
  }

  String _interactionSummary(L10n l10n) {
    return Prefs().swipeToTurnPage
        ? (l10n.settingsClassicTurn)
        : (l10n.settingsPrecisionSelect);
  }

  String _aiSummary(L10n l10n) {
    final providers = ref.watch(aiProvidersProvider);
    final selectedId = Prefs().selectedAiService;
    for (final p in providers) {
      if (p.id == selectedId && p.enabled) {
        return p.title;
      }
    }
    return l10n.commonNotSet;
  }

  String _translateDictionarySummary(L10n l10n) {
    final dictCount = LocalDictionaryService.dictionaryPaths.length;
    if (dictCount > 0) {
      return '${l10n.settingsDictionary} $dictCount';
    }
    return '';
  }

  String _syncSummary(L10n l10n) {
    final anyEnabled = Prefs().webdavStatus ||
        Prefs().cloudBaseSyncEnabled ||
        Prefs().selfHostedProgressSyncEnabled;
    return anyEnabled
        ? l10n.settingsStatusEnabled
        : l10n.settingsStatusDisabled;
  }

  String _wirelessSummary(L10n l10n) {
    return WirelessTransferServer().isRunning
        ? l10n.settingsStatusRunning
        : l10n.settingsStatusDisabled;
  }

  bool _isChinese(BuildContext context) => Localizations.localeOf(context)
      .languageCode
      .toLowerCase()
      .startsWith('zh');

  List<_SettingsGroup> _buildGroups(BuildContext context, L10n l10n) {
    return [
      _SettingsGroup(
        id: 'visual_display',
        title: l10n.settingsVisualDisplay,
      ),
      _SettingsGroup(
        id: 'reading_interaction',
        title: l10n.settingsReadingInteraction,
      ),
      _SettingsGroup(
        id: 'ai_language',
        title: l10n.settingsGroupAiAndLanguage,
      ),
      _SettingsGroup(
        id: 'sync_data',
        title: l10n.settingsGroupSyncAndData,
      ),
      _SettingsGroup(
        id: 'system_about',
        title: l10n.settingsGroupSystemAndAbout,
      ),
    ];
  }

  List<_SettingsEntry> _buildEntries(BuildContext context, L10n l10n) {
    final iapSubtitle = EnvVar.enableInAppPurchase
        ? ref.watch(iapProvider).maybeWhen(
              data: (state) => state.status.title(context),
              orElse: () => l10n.iapStatusUnknown,
            )
        : null;

    return [
      // Group 1: Visual & Display
      _SettingsEntry(
        id: 'appearance',
        groupId: 'visual_display',
        title: l10n.settingsAppearanceAndTheme,
        icon: Icons.palette_outlined,
        badgeColor: const Color(0xFF007AFF),
        valueText: _appearanceSummary(l10n),
        keywords: [
          l10n.settingsAppearance,
          l10n.settingsDisplayAndAppearance,
          l10n.settingsColorAppearance,
          l10n.settingsAppearanceThemeColor,
          l10n.oledPureBlack,
          l10n.settingsAppearanceLanguage,
          l10n.readingPageAutoAdjustReadingTheme,
          '深色',
          '浅色',
          '主题',
          '配色',
          '语言',
        ],
        pageBuilder: (_) => const AppearanceSetting(),
      ),
      _SettingsEntry(
        id: 'display_eink',
        groupId: 'visual_display',
        title: l10n.settingsDeviceEink,
        icon: Icons.contrast_rounded,
        badgeColor: const Color(0xFF1C1C1E),
        valueText: _displayEInkSummary(context, l10n),
        keywords: [
          l10n.settingsDeviceDisplayProfile,
          l10n.deviceDisplayEInk,
          l10n.deviceDisplayStandard,
          '墨水屏',
          'e-ink',
          'eink',
          'E-INK',
          '刷新',
          '残影',
        ],
        pageBuilder: (_) => const DisplayEInkSettings(),
      ),
      _SettingsEntry(
        id: 'home_bookshelf',
        groupId: 'visual_display',
        title: l10n.settingsHomeBookshelf,
        icon: Icons.dashboard_customize_outlined,
        badgeColor: const Color(0xFF34C759),
        valueText: _homeBookshelfSummary(l10n),
        keywords: [
          l10n.settingsBookshelfCover,
          l10n.settingsBookshelfCoverWidth,
          l10n.settingsBookshelfFolderStyle,
          l10n.settingsAppearanceBottomNavigatorShow,
          l10n.settingsAdvancedAutoHideBottomBar,
          '书架',
          '封面',
          '文件夹',
          '底栏',
          '导航栏',
        ],
        pageBuilder: (_) => const HomeBookshelfSettings(),
      ),

      // Group 2: Reading & Interaction
      _SettingsEntry(
        id: 'interaction',
        groupId: 'reading_interaction',
        title: l10n.settingsInteractionGestures,
        icon: Icons.touch_app_rounded,
        badgeColor: const Color(0xFFFF9500),
        valueText: _interactionSummary(l10n),
        keywords: [
          l10n.readingPageSwipeToTurnPage,
          l10n.readingPagePageTurningMethod,
          l10n.selectionMenuSettingsTitle,
          l10n.reduceVibrationFeedback,
          l10n.readingPageVolumeKeyTurnPage,
          l10n.readingPageFullScreen,
          '手势',
          '翻页',
          '翻页手势',
          '划句',
          '热区',
          '九宫格',
          '气泡',
          '震动',
          '触感',
          '音量键',
          '全屏',
          '常亮',
          '半框',
        ],
        pageBuilder: (_) => const InteractionSettings(),
      ),
      _SettingsEntry(
        id: 'reading',
        groupId: 'reading_interaction',
        title: l10n.settingsTypographyRules,
        icon: Icons.menu_book_rounded,
        badgeColor: const Color(0xFF5856D6),
        keywords: [
          l10n.settingsReading,
          l10n.readingPageReading,
          l10n.readingPageStyle,
          l10n.downloadFonts,
          l10n.chapterSplitting,
          l10n.eBookProcess,
          '字体',
          '分章',
          '行距',
          'CSS',
          '排版',
          '页眉',
          '页脚',
        ],
        pageBuilder: (_) => const ReadingSettings(),
      ),
      _SettingsEntry(
        id: 'narrate',
        groupId: 'reading_interaction',
        title: l10n.settingsNarrateAndListen,
        icon: EvaIcons.headphones,
        badgeColor: const Color(0xFFFF2D55),
        keywords: [
          l10n.settingsNarrate,
          l10n.settingsNarrateVoice,
          l10n.settingsNarrateVoiceModel,
          '听书',
          '朗读',
          'TTS',
          '语音',
          '发音替换',
        ],
        pageBuilder: (_) => const NarrateSettings(),
      ),

      // Group 3: AI, Dictionary & Translation
      if (EnvVar.enableAIFeature)
        _SettingsEntry(
          id: 'ai',
          groupId: 'ai_language',
          title: l10n.settingsAiAssistant,
          icon: Icons.auto_awesome,
          badgeColor: const Color(0xFFAF52DE),
          valueText: _aiSummary(l10n),
          keywords: [
            l10n.settingsAi,
            l10n.settingsAiServices,
            l10n.settingsAiPrompt,
            l10n.settingsAiCache,
            'AI',
            '模型',
            'Token',
            'Agent',
            '提示词',
            '专家',
            '联网',
          ],
          pageBuilder: (_) => const AISettings(),
        ),
      _SettingsEntry(
        id: 'translate_dictionary',
        groupId: 'ai_language',
        title: l10n.settingsTranslateAndDictionary,
        icon: Icons.translate_rounded,
        badgeColor: const Color(0xFF30B0C7),
        valueText: _translateDictionarySummary(l10n),
        keywords: [
          l10n.settingsTranslate,
          l10n.settingsDictionary,
          l10n.dictionaryImport,
          l10n.underlineTranslation,
          l10n.fullTextTranslation,
          '翻译',
          '双语',
          '词典',
          'MDict',
          'mdx',
          '查词',
          'DeepL',
        ],
        pageBuilder: (_) => const TranslateSetting(),
      ),

      // Group 4: Sync & Data
      _SettingsEntry(
        id: 'sync',
        groupId: 'sync_data',
        title: l10n.settingsSyncAndBackup,
        icon: Icons.cloud_sync_rounded,
        badgeColor: const Color(0xFF34C759),
        valueText: _syncSummary(l10n),
        keywords: [
          l10n.settingsSync,
          l10n.settingsSyncWebdav,
          l10n.exportAndImport,
          l10n.cloudBaseReadingSync,
          l10n.selfHostedProgressSync,
          'WebDAV',
          '备份',
          '恢复',
          '导出',
          '导入',
          '同步',
        ],
        pageBuilder: (_) => const SyncSetting(),
      ),
      _SettingsEntry(
        id: 'wireless',
        groupId: 'sync_data',
        title: l10n.settingsWirelessTransfer,
        icon: Icons.wifi_rounded,
        badgeColor: const Color(0xFF32ADE6),
        valueText: _wirelessSummary(l10n),
        keywords: [
          l10n.settingsWirelessTransfer,
          l10n.settingsWirelessTransferStatus,
          l10n.settingsWirelessTransferAddress,
          '无线传书',
          '局域网',
          '传书',
        ],
        pageBuilder: (_) => const WirelessTransferPage(embedded: true),
      ),
      _SettingsEntry(
        id: 'storage',
        groupId: 'sync_data',
        title: l10n.settingsStorageAndFiles,
        icon: Icons.sd_storage_outlined,
        badgeColor: const Color(0xFF8E8E93),
        keywords: [
          l10n.storage,
          l10n.storageInfo,
          l10n.storageDataFileDetails,
          l10n.md5Management,
          l10n.duplicateFile,
          '存储',
          '缓存',
          '空间',
          'MD5',
          '去重',
          '数据文件',
        ],
        pageBuilder: (_) => const StorageSettings(),
      ),

      // Group 5: System & About
      _SettingsEntry(
        id: 'advanced',
        groupId: 'system_about',
        title: l10n.settingsGeneralAndAdvanced,
        icon: Icons.tune_rounded,
        badgeColor: const Color(0xFF636366),
        keywords: [
          l10n.settingsAdvanced,
          l10n.settingsAdvancedLog,
          l10n.settingsAdvancedJavascript,
          l10n.settingsAdvancedNetwork,
          l10n.settingsAdvancedHttpProxyConfig,
          l10n.viewChangelog,
          l10n.viewOnboarding,
          '代理',
          'proxy',
          '日志',
          'log',
          'JavaScript',
          '提示',
          '更新日志',
          '新手引导',
        ],
        pageBuilder: (_) => const AdvancedSetting(),
      ),
      if (EnvVar.enableInAppPurchase)
        _SettingsEntry(
          id: 'iap',
          groupId: 'system_about',
          title: l10n.iapPageTitle,
          icon: Icons.star_rounded,
          badgeColor: const Color(0xFFFFCC00),
          valueText: iapSubtitle,
          keywords: [l10n.iapPageTitle, '订阅', '会员', 'IAP'],
          pageBuilder: (_) => const IAPPage(),
          standalonePage: true,
        ),
      if (Prefs().developerOptionsEnabled)
        _SettingsEntry(
          id: 'developer',
          groupId: 'system_about',
          title: l10n.developerOptions,
          icon: Icons.developer_mode_rounded,
          badgeColor: const Color(0xFFFF3B30),
          keywords: [l10n.developerOptions, 'Developer', '开发者', '调试'],
          pageBuilder: (_) => const DeveloperOptionsPage(),
          standalonePage: true,
        ),
      _SettingsEntry(
        id: 'about',
        groupId: 'system_about',
        title: l10n.appAbout,
        icon: Icons.info_outline_rounded,
        badgeColor: const Color(0xFF5AC8FA),
        valueText: _appVersion.isNotEmpty ? _appVersion : null,
        keywords: [
          l10n.appAbout,
          l10n.appVersion,
          l10n.aboutCheckForUpdates,
          l10n.appLicense,
          l10n.aboutPrivacyPolicy,
          '关于',
          '版本',
          '更新',
          '隐私',
          '开源',
        ],
        pageBuilder: (_) => const AboutSettingsPage(),
      ),
    ];
  }

  void _openEntry(
    BuildContext context,
    _SettingsEntry entry,
    bool isSplit,
  ) {
    if (isSplit) {
      setState(() => _selectedEntryId = entry.id);
      return;
    }

    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (routeContext) => entry.standalonePage
            ? entry.pageBuilder(routeContext)
            : SettingsPageBody(
                title: entry.title,
                isMobile: true,
                sections: entry.pageBuilder(routeContext),
              ),
      ),
    );
  }

  SettingsTile _buildEntryTile(
    BuildContext context,
    _SettingsEntry entry, {
    required bool isSplit,
    required String normalizedQuery,
  }) {
    final matched =
        normalizedQuery.isEmpty ? null : entry.matchedKeyword(normalizedQuery);
    return SettingsTile.navigation(
      key: ValueKey('settings-entry-${entry.id}'),
      selected: isSplit && _selectedEntryId == entry.id,
      leading: SettingsIconBadge(
        icon: entry.icon,
        color: entry.badgeColor,
      ),
      title: Text(entry.title),
      description: matched != null ? Text(matched) : null,
      value: (entry.valueText != null && entry.valueText!.isNotEmpty)
          ? Text(entry.valueText!)
          : null,
      onPressed: (ctx) => _openEntry(ctx, entry, isSplit),
    );
  }

  List<Widget> _buildGroupedSections(
    BuildContext context,
    L10n l10n,
    List<_SettingsGroup> groups,
    List<_SettingsEntry> entries, {
    required bool isSplit,
  }) {
    final normalizedQuery = _query.trim().toLowerCase();
    if (normalizedQuery.isNotEmpty) {
      final matched = entries.where((e) => e.matches(normalizedQuery)).toList();
      if (matched.isEmpty) {
        final isZh = _isChinese(context);
        final suggestions = isZh
            ? const ['翻页手势', 'E-INK', 'WebDAV', 'AI']
            : const ['Gestures', 'E-INK', 'WebDAV', 'AI'];
        return [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
            child: Column(
              children: [
                Text(
                  l10n.settingsSearchNoResults,
                  style: TextStyle(
                    fontSize: 15,
                    color: appleSecondaryLabelColor(context),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final tag in suggestions)
                      ActionChip(
                        key: ValueKey('settings-search-suggestion-$tag'),
                        label: Text(tag),
                        onPressed: () {
                          _searchController.text = tag;
                          setState(() => _query = tag);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ];
      }
      return [
        SettingsSection(
          tiles: [
            for (final entry in matched)
              _buildEntryTile(
                context,
                entry,
                isSplit: isSplit,
                normalizedQuery: normalizedQuery,
              ),
          ],
        ),
      ];
    }

    final widgets = <Widget>[];
    for (final group in groups) {
      final groupEntries =
          entries.where((e) => e.groupId == group.id).toList(growable: false);
      if (groupEntries.isEmpty) continue;
      widgets.add(
        SettingsSection(
          key: ValueKey('settings-group-${group.id}'),
          title: Text(group.title),
          tiles: [
            for (final entry in groupEntries)
              _buildEntryTile(
                context,
                entry,
                isSplit: isSplit,
                normalizedQuery: '',
              ),
          ],
        ),
      );
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AnimatedBuilder(
      animation: Prefs(),
      builder: (context, _) {
        final isEInk = isSettingsEInkMode(context);
        final bgColor = appleGroupedBackgroundColor(context);
        final onSurface =
            isEInk ? Colors.black : Theme.of(context).colorScheme.onSurface;
        final groups = _buildGroups(context, l10n);
        final entries = _buildEntries(context, l10n);

        final activeEntry = entries.firstWhere(
          (e) => e.id == _selectedEntryId,
          orElse: () => entries.first,
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            final isSplit = constraints.maxWidth >= _splitBreakpoint;

            if (isSplit) {
              return Scaffold(
                backgroundColor: bgColor,
                body: Row(
                  children: [
                    SizedBox(
                      width: constraints.maxWidth >= 1100 ? 360 : 320,
                      child: SafeArea(
                        right: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                              child: Row(
                                children: [
                                  if (widget.showBackButton) ...[
                                    IconButton(
                                      icon: const Icon(Icons.arrow_back),
                                      onPressed: () => Navigator.pop(context),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    l10n.navBarSettings,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: onSurface,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                              child: AppleSettingsSearchBar(
                                controller: _searchController,
                                placeholder: l10n.settingsSearchPlaceholder,
                                onChanged: (value) =>
                                    setState(() => _query = value),
                              ),
                            ),
                            Expanded(
                              child: ListView(
                                key: const ValueKey('settings-master-list'),
                                controller: _scrollController,
                                padding: const EdgeInsets.only(bottom: 48),
                                physics: isEInk
                                    ? const ClampingScrollPhysics()
                                    : const BouncingScrollPhysics(
                                        parent: AlwaysScrollableScrollPhysics(),
                                      ),
                                children: _buildGroupedSections(
                                  context,
                                  l10n,
                                  groups,
                                  entries,
                                  isSplit: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    VerticalDivider(
                      width: isEInk ? 1.2 : 0.5,
                      thickness: isEInk ? 1.2 : 0.5,
                      color: appleGroupedDividerColor(context),
                    ),
                    Expanded(
                      child: KeyedSubtree(
                        key: ValueKey('settings-detail-${activeEntry.id}'),
                        child: activeEntry.standalonePage
                            ? activeEntry.pageBuilder(context)
                            : SettingsPageBody(
                                title: activeEntry.title,
                                isMobile: false,
                                sections: activeEntry.pageBuilder(context),
                              ),
                      ),
                    ),
                  ],
                ),
              );
            }

            // Mobile iOS Inset Grouped layout with Large Title + Search Bar
            return Scaffold(
              backgroundColor: bgColor,
              body: CustomScrollView(
                controller: _scrollController,
                physics: isEInk
                    ? const ClampingScrollPhysics()
                    : const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                slivers: [
                  CupertinoSliverNavigationBar(
                    automaticallyImplyLeading: widget.showBackButton,
                    largeTitle: Text(
                      l10n.navBarSettings,
                      style: TextStyle(color: onSurface),
                    ),
                    backgroundColor: bgColor,
                    border: isEInk
                        ? const Border(
                            bottom: BorderSide(color: Colors.black, width: 1.2),
                          )
                        : null,
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                      child: AppleSettingsSearchBar(
                        controller: _searchController,
                        placeholder: l10n.settingsSearchPlaceholder,
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),
                  ),
                  SliverList(
                    delegate: SliverChildListDelegate(
                      _buildGroupedSections(
                        context,
                        l10n,
                        groups,
                        entries,
                        isSplit: false,
                      ),
                    ),
                  ),
                  const SliverPadding(padding: EdgeInsets.only(bottom: 112)),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
