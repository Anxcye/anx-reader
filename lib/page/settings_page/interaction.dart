import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/ai_panel_position.dart';
import 'package:anx_reader/enums/long_press_selection_mode.dart';
import 'package:anx_reader/enums/page_turn_mode.dart';
import 'package:anx_reader/enums/selection_menu_action.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/utils/ui/status_bar.dart';
import 'package:anx_reader/widgets/common/anx_segmented_button.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/page_turning/diagram.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/page_turning/types_and_icons.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/selection_menu_settings_dialog.dart';
import 'package:anx_reader/widgets/reading_page/style_widget.dart';
import 'package:anx_reader/widgets/settings/settings_section.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:anx_reader/widgets/settings/settings_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Dedicated Interactive Gestures, Tap Zones, Selection Bubble, and Ergonomic
/// Preferences module (Settings 2.1).
class InteractionSettings extends StatefulWidget {
  const InteractionSettings({super.key});

  @override
  State<InteractionSettings> createState() => _InteractionSettingsState();
}

class _InteractionSettingsState extends State<InteractionSettings> {
  List<int> _safeCustomConfig() {
    final raw = Prefs().customPageTurnConfig;
    final maxIdx = PageTurningType.values.length - 1;
    return List<int>.generate(9, (i) {
      final fallback = type1[i].index;
      final value = i < raw.length ? raw[i] : fallback;
      return value.clamp(0, maxIdx).toInt();
    });
  }

  String _tapActionLabel(PageTurningType type, bool isZh) {
    return switch (type) {
      PageTurningType.prev => isZh ? '上一页' : 'Prev',
      PageTurningType.next => isZh ? '下一页' : 'Next',
      PageTurningType.menu => isZh ? '呼出菜单' : 'Menu',
      PageTurningType.none => isZh ? '无动作' : 'None',
    };
  }

  String _selectionActionShortLabel(
    BuildContext context,
    SelectionMenuAction action,
  ) {
    final l10n = L10n.of(context);
    return switch (action) {
      SelectionMenuAction.highlight => l10n.selectionHighlight,
      SelectionMenuAction.bringToQuestion => l10n.selectionBringToQuestion,
      SelectionMenuAction.lookupOrTranslate => l10n.selectionMenuLookupOrTranslate,
      SelectionMenuAction.addToVocabulary => l10n.contextMenuAddToVocabulary,
      SelectionMenuAction.ai => l10n.navBarAI,
      SelectionMenuAction.copy => l10n.contextMenuCopy,
      SelectionMenuAction.webSearch => l10n.contextMenuWebSearch,
      SelectionMenuAction.paragraphTranslate =>
        l10n.contextMenuParagraphTranslate,
      SelectionMenuAction.narrate => l10n.contextMenuNarrate,
      SelectionMenuAction.saveDifficulty => l10n.selectionMenuSaveDifficulty,
      SelectionMenuAction.note => l10n.contextMenuWriteIdea,
      SelectionMenuAction.share => l10n.contextMenuShare,
    };
  }

  Future<void> _pickTapZoneAction(
    BuildContext context,
    int zoneIndex,
    bool isZh,
  ) async {
    final config = _safeCustomConfig();
    final current = PageTurningType.values[config[zoneIndex]];
    await showProgressiveSheet<void>(
      context: context,
      title: isZh ? '设置区域 #${zoneIndex + 1} 动作' : 'Zone #${zoneIndex + 1} Action',
      initialDetent: SheetDetent.half,
      halfFraction: 0.42,
      fullFraction: 0.56,
      showBuiltInChrome: true,
      builder: (sheetContext) {
        final tokens = AnxEditorialTokens.of(sheetContext);
        return ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          children: [
            for (final type in PageTurningType.values)
              ListTile(
                minVerticalPadding: tokens.isEInk ? 14 : 8,
                leading: Icon(
                  type == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: type == current
                      ? tokens.accentPrimary
                      : tokens.textSecondary,
                ),
                title: Text(_tapActionLabel(type, isZh)),
                onTap: () {
                  config[zoneIndex] = type.index;
                  Prefs().customPageTurnConfig = config;
                  Navigator.of(sheetContext).pop();
                  if (mounted) setState(() {});
                },
              ),
          ],
        );
      },
    );
  }

  Future<void> _confirmResetDefaults(BuildContext context, bool isZh) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isZh ? '恢复默认交互设置？' : 'Reset interaction defaults?'),
        content: Text(
          isZh
              ? '仅重置翻页方式、点击热区、长按选区与震动设置，不会删除书籍或笔记。'
              : 'Resets page turn, tap zones, selection mode, and haptics only. Books and notes are preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(L10n.of(dialogContext).commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(L10n.of(dialogContext).commonConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    Prefs().swipeToTurnPage = true;
    Prefs().pageTurnMode = PageTurnMode.simple.code;
    Prefs().pageTurningType = 0;
    Prefs().customPageTurnConfig = type1.map((e) => e.index).toList();
    Prefs().pageTurnStyle = PageTurn.slide;
    Prefs().swapPageTurnArea = false;
    Prefs().longPressSelectionMode = LongPressSelectionMode.word;
    Prefs().reduceVibrationFeedback = false;
    Prefs().openBookAnimation = true;
    if (!mounted) return;
    setState(() {});
    if (context.mounted) {
      _showFeedback(
        context,
        isZh ? '已恢复默认交互设置' : 'Interaction defaults restored',
      );
    }
  }

  void _showFeedback(BuildContext context, String message) {
    if (AnxToast.fToast.context != null) {
      AnxToast.show(message);
    } else {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final tokens = AnxEditorialTokens.of(context);
    final isEInk = Prefs().isEInkMode || tokens.isEInk;
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    final currentPageTurnMode = PageTurnMode.fromCode(Prefs().pageTurnMode);
    final currentPageTurnStyle =
        isEInk ? PageTurn.noAnimation : Prefs().pageTurnStyle;
    final primaryActions = Prefs()
        .selectionMenuActionOrder
        .where((a) => Prefs().enabledSelectionMenuActions.contains(a))
        .take(5)
        .toList(growable: false);
    final showHardwareSection =
        AnxPlatform.isAndroid || isEInk || AnxPlatform.isDesktop;

    return settingsSections(
      sections: [
        // 1. Page Turn & Selection Mutual-Exclusion Cards + Animation
        SettingsSection(
          title: Text(isZh ? '翻页与选区核心手势' : 'Page Turn & Selection'),
          tiles: [
            CustomSettingsTile(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ExclusiveModeCard(
                      key: const ValueKey('interaction-mode-classic'),
                      selected: Prefs().swipeToTurnPage,
                      title: isZh ? '经典翻页模式（推荐）' : 'Classic Page Turn Mode',
                      subtitle: isZh
                          ? '左右滑动与点击边缘翻页 · 长按文字进入选区'
                          : 'Swipe or tap edges to turn pages · Long-press text to select',
                      tokens: tokens,
                      onTap: () => setState(() => Prefs().swipeToTurnPage = true),
                    ),
                    const SizedBox(height: 8),
                    _ExclusiveModeCard(
                      key: const ValueKey('interaction-mode-select'),
                      selected: !Prefs().swipeToTurnPage,
                      title: isZh ? '精读划句模式' : 'Precision Highlight Mode',
                      subtitle: isZh
                          ? '横滑正文直接选中句子 · 仅点击热区或按键翻页'
                          : 'Drag across text to select sentences directly · Tap zones or keys to turn pages',
                      tokens: tokens,
                      onTap: () =>
                          setState(() => Prefs().swipeToTurnPage = false),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isZh ? '翻页动画' : 'Page Turn Animation',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    if (isEInk) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.eInkSettingDisabledTip,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final style in PageTurn.values)
                          ChoiceChip(
                            key: ValueKey('interaction-animation-${style.name}'),
                            label: Text(style.getLabel(context)),
                            selected: currentPageTurnStyle == style,
                            onSelected: isEInk
                                ? null
                                : (_) => setState(
                                      () => Prefs().pageTurnStyle = style,
                                    ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        // 2. Interactive Tap Zone Simulator
        SettingsSection(
          title: Text(isZh ? '点击热区模拟器' : 'Tap Zone Simulator'),
          tiles: [
            CustomSettingsTile(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnxSegmentedButton<PageTurnMode>(
                      segments: [
                        SegmentButtonItem(
                          value: PageTurnMode.simple,
                          label: l10n.pageTurnModeSimple,
                        ),
                        SegmentButtonItem(
                          value: PageTurnMode.custom,
                          label: l10n.pageTurnModeCustom,
                        ),
                      ],
                      selected: {currentPageTurnMode},
                      onSelectionChanged: (selected) => setState(() {
                        Prefs().pageTurnMode = selected.first.code;
                      }),
                    ),
                    const SizedBox(height: 12),
                    if (currentPageTurnMode == PageTurnMode.simple) ...[
                      SizedBox(
                        height: 120,
                        child: ListView.builder(
                          itemCount: pageTurningTypes.length,
                          scrollDirection: Axis.horizontal,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.all(6),
                            child: getPageTurningDiagram(
                              context,
                              pageTurningTypes[index],
                              pageTurningIcons[index],
                              Prefs().pageTurningType == index,
                              () => setState(
                                () => Prefs().pageTurningType = index,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ] else ...[
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: AspectRatio(
                            aspectRatio: 0.78,
                            child: GridView.builder(
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                crossAxisSpacing: 6,
                                mainAxisSpacing: 6,
                              ),
                              itemCount: 9,
                              itemBuilder: (context, index) {
                                final config = _safeCustomConfig();
                                final type =
                                    PageTurningType.values[config[index]];
                                return Semantics(
                                  button: true,
                                  label:
                                      'Zone ${index + 1}: ${_tapActionLabel(type, isZh)}',
                                  child: InkWell(
                                    key: ValueKey('interaction-tap-zone-$index'),
                                    onTap: () =>
                                        _pickTapZoneAction(context, index, isZh),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isEInk
                                            ? Colors.white
                                            : tokens.bgSubtle,
                                        borderRadius: BorderRadius.circular(
                                          tokens.innerCardRadius,
                                        ),
                                        border: Border.all(
                                          color: isEInk
                                              ? Colors.black
                                              : tokens.borderHairline,
                                          width: isEInk ? 1.5 : 1.0,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.all(4),
                                      child: Text(
                                        _tapActionLabel(type, isZh),
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SettingsTile.switchTile(
              title: Text(l10n.readingPageSwapPageTurnArea),
              description: Text(l10n.readingPageSwapPageTurnAreaTips),
              initialValue: Prefs().swapPageTurnArea,
              onToggle: (value) =>
                  setState(() => Prefs().swapPageTurnArea = value),
            ),
          ],
        ),

        // 3. Selection & Floating Bubble Menu
        SettingsSection(
          title: Text(isZh ? '选区与气泡菜单' : 'Selection & Bubble Menu'),
          tiles: [
            CustomSettingsTile(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.readingPageLongPressSelection,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final mode in LongPressSelectionMode.values)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: Size(48, tokens.minTapTarget),
                            ),
                            icon: Icon(
                              Prefs().longPressSelectionMode == mode
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                            ),
                            label: Text(
                              mode == LongPressSelectionMode.word
                                  ? l10n.selectionRangeWord
                                  : l10n.selectionRangeSentence,
                            ),
                            onPressed: () => setState(
                              () => Prefs().longPressSelectionMode = mode,
                            ),
                          ),
                      ],
                    ),
                    if (primaryActions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isEInk
                              ? Colors.white
                              : const Color(0xFF1F2329),
                          borderRadius: BorderRadius.circular(
                            tokens.bubbleRadius,
                          ),
                          border: isEInk
                              ? Border.all(color: Colors.black, width: 1.5)
                              : null,
                        ),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            for (final action in primaryActions)
                              Text(
                                _selectionActionShortLabel(context, action),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isEInk ? Colors.black : Colors.white,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SettingsTile.navigation(
              leading: const Icon(Icons.tune_rounded),
              title: Text(l10n.selectionMenuSettingsTitle),
              description: Text(l10n.selectionMenuSettingsTips),
              onPressed: (ctx) async {
                await showSelectionMenuSettingsDialog(ctx);
                if (mounted) setState(() {});
              },
            ),
          ],
        ),

        // 4. Immersive Display, Motion, Split Pane & Haptics
        SettingsSection(
          title: Text(isZh ? '沉浸、分栏与触感反馈' : 'Immersion, Split & Haptics'),
          tiles: [
            SettingsTile.switchTile(
              leading: const Icon(Icons.fullscreen_rounded),
              title: Text(l10n.readingPageFullScreen),
              initialValue: Prefs().hideStatusBar,
              onToggle: (value) {
                Prefs().saveHideStatusBar(value);
                if (value) {
                  hideStatusBar();
                } else {
                  showStatusBar();
                }
                setState(() {});
              },
            ),
            CustomSettingsTile(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${l10n.readingPageScreenTimeout} · ${l10n.commonMinutes(Prefs().awakeTime)}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final mins in const [0, 5, 15, 30, 60])
                          ChoiceChip(
                            label: Text(
                              mins == 0
                                  ? (isZh ? '系统' : 'System')
                                  : l10n.commonMinutes(mins),
                            ),
                            selected: Prefs().awakeTime == mins,
                            onSelected: (_) {
                              Prefs().awakeTime = mins;
                              readingPageKey.currentState?.setAwakeTimer(mins);
                              setState(() {});
                            },
                          ),
                      ],
                    ),
                    Slider(
                      min: 0,
                      max: 60,
                      value: Prefs().awakeTime.toDouble().clamp(0.0, 60.0),
                      onChanged: (value) => setState(
                        () => Prefs().awakeTime = value.toInt(),
                      ),
                      onChangeEnd: (value) => readingPageKey.currentState
                          ?.setAwakeTimer(value.toInt()),
                    ),
                  ],
                ),
              ),
            ),
            SettingsTile.switchTile(
              leading: const Icon(Icons.animation_rounded),
              title: Text(l10n.settingsAppearanceOpenBookAnimation),
              enabled: !isEInk,
              description: isEInk ? Text(l10n.eInkSettingDisabledTip) : null,
              initialValue: isEInk ? false : Prefs().openBookAnimation,
              onToggle: (value) =>
                  setState(() => Prefs().openBookAnimation = value),
            ),
            SettingsTile.switchTile(
              leading: const Icon(Icons.subtitles_outlined),
              title: Text(l10n.readingPageShowActionLabels),
              description: Text(l10n.readingPageShowActionLabelsTips),
              initialValue: Prefs().showActionLabels,
              onToggle: (value) =>
                  setState(() => Prefs().showActionLabels = value),
            ),
            CustomSettingsTile(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isZh ? '宽屏伴读停靠位置（>= 840dp）' : 'Wide Split Panel Dock',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AnxSegmentedButton<AiPanelPositionEnum>(
                      segments: [
                        SegmentButtonItem(
                          value: AiPanelPositionEnum.right,
                          label: isZh ? '右侧分栏' : 'Right Split',
                          icon: const Icon(Icons.view_sidebar_outlined),
                        ),
                        SegmentButtonItem(
                          value: AiPanelPositionEnum.bottom,
                          label: isZh ? '底部分栏' : 'Bottom Dock',
                          icon: const Icon(Icons.splitscreen_outlined),
                        ),
                      ],
                      selected: {Prefs().aiPanelPosition},
                      onSelectionChanged: (value) => setState(
                        () => Prefs().aiPanelPosition = value.first,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SettingsTile.switchTile(
              leading: const Icon(Icons.vibration_rounded),
              title: Text(l10n.reduceVibrationFeedback),
              initialValue: Prefs().reduceVibrationFeedback,
              onToggle: (value) =>
                  setState(() => Prefs().reduceVibrationFeedback = value),
            ),
            CustomSettingsTile(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('interaction-haptic-test-btn'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: Size(48, tokens.minTapTarget),
                    ),
                    onPressed: () {
                      if (!Prefs().reduceVibrationFeedback) {
                        HapticFeedback.lightImpact();
                      }
                      _showFeedback(
                        context,
                        Prefs().reduceVibrationFeedback
                            ? (isZh ? '当前已开启减弱震动' : 'Reduced haptics active')
                            : (isZh ? '已触发轻触反馈' : 'Haptic pulse triggered'),
                      );
                    },
                    icon: const Icon(Icons.touch_app_outlined, size: 18),
                    label: Text(isZh ? '点按试震' : 'Test Haptic'),
                  ),
                ),
              ),
            ),
          ],
        ),

        // 5. Platform Hardware & Peripherals
        if (showHardwareSection)
          SettingsSection(
            title: Text(isZh ? '物理按键与外设' : 'Hardware & Peripherals'),
            tiles: [
              if (AnxPlatform.isAndroid || isEInk)
                SettingsTile.switchTile(
                  leading: const Icon(Icons.volume_up_outlined),
                  title: Text(l10n.readingPageVolumeKeyTurnPage),
                  initialValue: Prefs().volumeKeyTurnPage,
                  onToggle: (value) =>
                      setState(() => Prefs().volumeKeyTurnPage = value),
                ),
              if (AnxPlatform.isDesktop) ...[
                SettingsTile.switchTile(
                  leading: const Icon(Icons.keyboard_outlined),
                  title: Text(l10n.readingPageKeyboardShortcutTurnPage),
                  description: Text(l10n.readingPageKeyboardShortcutTurnPageTips),
                  initialValue: Prefs().keyboardShortcutTurnPage,
                  onToggle: (value) =>
                      setState(() => Prefs().keyboardShortcutTurnPage = value),
                ),
                SettingsTile.switchTile(
                  leading: const Icon(Icons.mouse_outlined),
                  title: Text(l10n.readingPageShowMenuOnHover),
                  description: Text(l10n.readingPageShowMenuOnHoverTips),
                  initialValue: Prefs().showMenuOnHover,
                  onToggle: (value) =>
                      setState(() => Prefs().showMenuOnHover = value),
                ),
              ],
            ],
          ),

        // 6. Safe Reset
        SettingsSection(
          tiles: [
            SettingsTile(
              key: const ValueKey('interaction-reset-btn'),
              leading: Icon(
                Icons.restart_alt_rounded,
                color: isEInk ? Colors.black : Colors.redAccent,
              ),
              title: Text(
                isZh ? '恢复默认交互设置' : 'Reset Interaction Defaults',
                style: TextStyle(
                  color: isEInk ? Colors.black : Colors.redAccent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: (ctx) => _confirmResetDefaults(ctx, isZh),
            ),
          ],
        ),
      ],
    );
  }
}

class _ExclusiveModeCard extends StatelessWidget {
  const _ExclusiveModeCard({
    super.key,
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.tokens,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final AnxEditorialTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isEInk = tokens.isEInk;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.innerCardRadius),
      splashFactory: isEInk ? NoSplash.splashFactory : null,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected && !isEInk
              ? tokens.accentPrimary.withValues(alpha: 0.08)
              : tokens.bgSurface,
          borderRadius: BorderRadius.circular(tokens.innerCardRadius),
          border: Border.all(
            color: selected ? tokens.accentPrimary : tokens.borderHairline,
            width: selected ? 1.5 : tokens.borderWidth,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? tokens.accentPrimary : tokens.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
