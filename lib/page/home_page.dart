import 'dart:math' as math;
import 'dart:ui';

import 'package:anx_reader/dao/database.dart';
import 'package:anx_reader/enums/sync_direction.dart';
import 'package:anx_reader/enums/sync_trigger.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/service/book_player/reader_runtime.dart';
import 'package:anx_reader/service/initialization_check.dart';
import 'package:anx_reader/page/home_page/bookshelf_page.dart';
import 'package:anx_reader/page/home_page/settings_page.dart';
import 'package:anx_reader/page/home_page/statistics_page.dart';
import 'package:anx_reader/service/receive_file/receive_share.dart';
import 'package:anx_reader/service/vibration_service.dart';
import 'package:anx_reader/utils/check_update.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/utils/load_default_font.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/providers/sync.dart';
import 'package:anx_reader/providers/iap.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/ai/global_ai_sheet.dart';
import 'package:anx_reader/widgets/common/container/filled_container.dart';
import 'package:anx_reader/widgets/reading_page/global_tts_mini_bar.dart';
import 'package:anx_reader/widgets/settings/about.dart';
import 'package:anx_reader/page/home_page/knowledge_hub_page.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_floating_bottom_bar/flutter_floating_bottom_bar.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:iconsx_plus/iconsx_plus.dart';
import 'package:url_launcher/url_launcher.dart';

WebViewEnvironment? webViewEnvironment;

class HomePage extends ConsumerStatefulWidget {
  const HomePage({
    super.key,
    this.enableStartupChecks = true,
  });

  final bool enableStartupChecks;

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  String _currentTab = 'bookshelf';

  bool? _expanded;
  late var _lastPrefsSnapshot = _homePrefsSnapshot();

  (bool, bool, bool, bool, bool) _homePrefsSnapshot() => (
        Prefs().bottomNavigatorShowNote,
        Prefs().bottomNavigatorShowStatistics,
        Prefs().bottomNavigatorShowAI,
        Prefs().autoHideBottomBar,
        Prefs().isEInkMode,
      );

  void _onPrefsChanged() {
    final next = _homePrefsSnapshot();
    if (next != _lastPrefsSnapshot && mounted) {
      setState(() {
        _lastPrefsSnapshot = next;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    Prefs().addListener(_onPrefsChanged);
    if (widget.enableStartupChecks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => initAnx());
    }
  }

  @override
  void dispose() {
    Prefs().removeListener(_onPrefsChanged);
    super.dispose();
  }

  Future<void> _checkWindowsWebview() async {
    final availableVersion = await WebViewEnvironment.getAvailableVersion();
    AnxLog.info('WebView2 version: $availableVersion');

    if (availableVersion == null) {
      SmartDialog.show(
        builder: (context) => AlertDialog(
          title: const Icon(Icons.error),
          content: Text(L10n.of(context).webview2NotInstalled),
          actions: [
            TextButton(
              onPressed: () => {
                launchUrl(
                    Uri.parse(
                        'https://developer.microsoft.com/en-us/microsoft-edge/webview2'),
                    mode: LaunchMode.externalApplication)
              },
              child: Text(L10n.of(context).webview2Install),
            ),
          ],
        ),
      );
    } else {
      await ReaderRuntime.ensureReady();
    }
  }

  void _showDbUpdatedDialog() {
    SmartDialog.show(
      clickMaskDismiss: false,
      builder: (context) => AlertDialog(
        title: Text(L10n.of(context).commonAttention),
        content: Text(L10n.of(context).dbUpdatedTip),
        actions: [
          TextButton(
            onPressed: () {
              SmartDialog.dismiss();
            },
            child: Text(L10n.of(context).commonOk),
          ),
        ],
      ),
    );
  }

  Future<void> initAnx() async {
    if (EnvVar.enableInAppPurchase) {
      ref.read(iapProvider.future);
    }
    AnxToast.init(context);
    checkUpdate(false);
    InitializationCheck.check();
    if (Prefs().webdavStatus || Prefs().cloudBaseSyncEnabled) {
      if (Prefs().webdavStatus) await Sync().init();
      await Sync().syncData(SyncDirection.both, ref, trigger: SyncTrigger.auto);
    }
    loadDefaultFont();

    if (AnxPlatform.isWindows) {
      await _checkWindowsWebview();
    }

    if (AnxPlatform.isAndroid || AnxPlatform.isIOS || AnxPlatform.isOhos) {
      receiveShareIntent(ref);
    }

    if (DBHelper.updatedDB) {
      _showDbUpdatedDialog();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = tokens.isEInk;
    final l10n = L10n.of(context);

    // Strictly converged 4-Tab global navigation skeleton:
    // Bookshelf | Knowledge Hub (Notes / Vocabulary / Outcomes) | Statistics | Settings.
    // Global AI is accessed directly from the top bar / wide rail via ProgressiveSheet.
    final navBarItems = <Map<String, dynamic>>[
      {
        'icon': EvaIcons.book_open,
        'label': l10n.navBarBookshelf,
        'identifier': 'bookshelf',
      },
      if (Prefs().bottomNavigatorShowNote)
        {
          'icon': Icons.note_outlined,
          'label': l10n.navBarNotes,
          'identifier': 'notes',
        },
      if (Prefs().bottomNavigatorShowStatistics)
        {
          'icon': Icons.show_chart,
          'label': l10n.navBarStatistics,
          'identifier': 'statistics',
        },
      {
        'icon': EvaIcons.settings_2,
        'label': l10n.navBarSettings,
        'identifier': 'settings',
      },
    ];

    int currentIndex = navBarItems
        .indexWhere((element) => element['identifier'] == _currentTab);
    if (currentIndex == -1) {
      currentIndex = 0;
      _currentTab = 'bookshelf';
    }

    Widget pages(
      int index,
      BoxConstraints constraints,
      ScrollController? controller,
    ) {
      final page = [
        BookshelfPage(controller: controller),
        if (Prefs().bottomNavigatorShowNote)
          KnowledgeHubPage(controller: controller),
        if (Prefs().bottomNavigatorShowStatistics)
          StatisticPage(controller: controller),
        SettingsPage(controller: controller),
      ];
      return page[index];
    }

    void onBottomTap(int index, bool fromRail) {
      VibrationService.heavy();
      setState(() {
        _currentTab = navBarItems[index]['identifier'] as String;
      });
    }

    final railBarItems = navBarItems
        .map(
          (item) => NavigationRailDestination(
            icon: Icon(item['icon'] as IconData),
            label: Text(item['label'] as String),
          ),
        )
        .toList(growable: false);

    final bottomBarItems = navBarItems
        .map(
          (item) => BottomNavigationBarItem(
            icon: Icon(item['icon'] as IconData),
            label: item['label'] as String,
          ),
        )
        .toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        _expanded ??= constraints.maxWidth > 1000;
        if (constraints.maxWidth > 600) {
          return Scaffold(
            extendBody: true,
            body: Row(
              children: [
                SafeArea(
                  bottom: false,
                  child: FilledContainer(
                    margin: const EdgeInsets.all(16),
                    color: isEInk ? Colors.white : tokens.bgSurface,
                    radius: isEInk ? 0 : tokens.sheetRadius,
                    child: SafeArea(
                      child: NavigationRail(
                        leading: InkWell(
                          onTap: () => openAboutDialog(),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 2.0),
                            child: Image.asset(
                              width: 32,
                              height: 32,
                              'assets/icon/Anx-logo-tined.png',
                              color: isEInk
                                  ? Colors.black
                                  : Theme.of(context).colorScheme.secondary,
                            ),
                          ),
                        ),
                        trailing: EnvVar.enableAIFeature &&
                                Prefs().bottomNavigatorShowAI
                            ? Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: IconButton(
                                  key: const ValueKey('rail-global-ai-btn'),
                                  tooltip: l10n.navBarAI,
                                  color: tokens.textPrimary,
                                  icon: const Icon(Icons.auto_awesome_outlined),
                                  onPressed: () =>
                                      openGlobalAiProgressiveSheet(context),
                                ),
                              )
                            : null,
                        groupAlignment: 1,
                        extended: false,
                        selectedIndex: currentIndex,
                        onDestinationSelected: (int index) =>
                            onBottomTap(index, true),
                        destinations: railBarItems,
                        labelType: NavigationRailLabelType.all,
                        backgroundColor: Colors.transparent,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Stack(
                    children: [
                      pages(currentIndex, constraints, null),
                      const Positioned(
                        right: 20,
                        bottom: 20,
                        child: GlobalTtsMiniBar(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        final bottomNavWidget = BottomNavigationBar(
          key: const ValueKey('home-bottom-nav-bar'),
          selectedFontSize: 12,
          unselectedFontSize: 12,
          selectedItemColor: tokens.accentPrimary,
          unselectedItemColor: tokens.textSecondary,
          enableFeedback: !isEInk,
          type: BottomNavigationBarType.fixed,
          landscapeLayout: BottomNavigationBarLandscapeLayout.linear,
          currentIndex: currentIndex,
          onTap: (int index) => onBottomTap(index, false),
          items: bottomBarItems,
          backgroundColor: Colors.transparent,
          elevation: 0,
        );

        if (isEInk) {
          return Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      pages(currentIndex, constraints, null),
                      const Positioned(
                        left: 16,
                        right: 16,
                        bottom: 12,
                        child: Center(child: GlobalTtsMiniBar()),
                      ),
                    ],
                  ),
                ),
                Container(
                  key: const ValueKey('home-eink-bottom-bar'),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: Colors.black, width: 1.5),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(height: 60, child: bottomNavWidget),
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          extendBody: true,
          body: Stack(
            children: [
              BottomBar(
                width: math.min(340, constraints.maxWidth - 32),
                body: (_, controller) =>
                    pages(currentIndex, constraints, controller),
                hideOnScroll: Prefs().autoHideBottomBar,
                scrollOpposite: false,
                curve: Curves.easeOutCubic,
                barColor: Colors.transparent,
                iconDecoration: BoxDecoration(
                  color: Prefs().autoHideBottomBar
                      ? tokens.accentPrimary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(500),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(tokens.sheetRadius),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10.0, sigmaY: 10.0),
                    child: Container(
                      key: const ValueKey('home-floating-bottom-bar'),
                      height: 60,
                      decoration: BoxDecoration(
                        color: tokens.bgSheet,
                        borderRadius: BorderRadius.circular(tokens.sheetRadius),
                        border: Border.all(
                          color: tokens.borderHairline,
                          width: tokens.borderWidth,
                        ),
                      ),
                      child: bottomNavWidget,
                    ),
                  ),
                ),
              ),
              Positioned(
                key: const ValueKey('home-tts-mini-bar-slot'),
                left: 16,
                right: 16,
                bottom: MediaQuery.paddingOf(context).bottom + 82,
                child: const Center(child: GlobalTtsMiniBar()),
              ),
            ],
          ),
        );
      },
    );
  }
}
