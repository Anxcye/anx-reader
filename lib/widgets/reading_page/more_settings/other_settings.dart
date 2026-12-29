import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/page_turn_mode.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/ui/status_bar.dart';
import 'package:anx_reader/widgets/common/anx_segmented_button.dart';
import 'package:anx_reader/widgets/common/reader_slider.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/page_turning/diagram.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/page_turning/page_turn_dropdown.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/page_turning/types_and_icons.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/reading_settings_list.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

class OtherSettings extends StatefulWidget {
  const OtherSettings({super.key});

  @override
  State<OtherSettings> createState() => _OtherSettingsState();
}

class _OtherSettingsState extends State<OtherSettings> {
  @override
  Widget build(BuildContext context) {
    Widget screenTimeout() {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          L10n.of(context).readingPageScreenTimeout,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        leadingAndTrailingTextStyle: TextStyle(
          fontSize: 16,
          color: Theme.of(context).textTheme.bodyLarge!.color,
        ),
        subtitle: Row(
          children: [
            Text(L10n.of(context).commonMinutes(Prefs().awakeTime)),
            Expanded(
              child: ReaderSlider(
                  min: 0,
                  max: 60,
                  label: L10n.of(context).readingPageScreenTimeout,
                  divisions: 60,
                  value: Prefs().awakeTime.toDouble(),
                  onChangeEnd: (value) => setState(() {
                        readingPageKey.currentState
                            ?.setAwakeTimer(value.toInt());
                      }),
                  onChanged: (value) => setState(() {
                        Prefs().awakeTime = value.toInt();
                      })),
            ),
          ],
        ),
      );
    }

    ListTile fullScreen() {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        trailing: ui.AnxSwitch(
            compact: true,
            label: L10n.of(context).readingPageFullScreen,
            value: Prefs().hideStatusBar,
            onChanged: (bool? value) => setState(() {
                  Prefs().saveHideStatusBar(value!);
                  if (value) {
                    hideStatusBar();
                  } else {
                    showStatusBar();
                  }
                })),
        title: Text(L10n.of(context).readingPageFullScreen),
      );
    }

    Widget pageTurningControl() {
      final prefs = Prefs();
      final currentMode = PageTurnMode.fromCode(prefs.pageTurnMode);
      final config = prefs.customPageTurnConfig;
      final l10n = L10n.of(context);
      Widget cell(int index) => Expanded(
            child: PageTurnDropdown(
              value: PageTurningType.values[config[index]],
              onChanged: (type) => setState(() {
                config[index] = type.index;
                prefs.customPageTurnConfig = config;
              }),
            ),
          );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.readingPagePageTurningMethod,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          AnxSegmentedButton<PageTurnMode>(
            showSelectedIcon: false,
            segments: [
              SegmentButtonItem(
                  value: PageTurnMode.simple, label: l10n.pageTurnModeSimple),
              SegmentButtonItem(
                  value: PageTurnMode.custom, label: l10n.pageTurnModeCustom),
            ],
            selected: {currentMode},
            onSelectionChanged: (value) =>
                setState(() => prefs.pageTurnMode = value.first.code),
          ),
          const SizedBox(height: 12),
          if (currentMode == PageTurnMode.simple) ...[
            LayoutBuilder(builder: (context, box) {
              final columns = ((box.maxWidth + 8) / 90)
                  .floor()
                  .clamp(2, pageTurningTypes.length);
              final size = (box.maxWidth - (columns - 1) * 8) / columns;
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < pageTurningTypes.length; i++)
                  SizedBox.square(
                      dimension: size,
                      child: getPageTurningDiagram(
                        context,
                        pageTurningTypes[i],
                        pageTurningIcons[i],
                        prefs.pageTurningType == i,
                        () => setState(() => prefs.pageTurningType = i),
                        "${l10n.readingPagePageTurningMethod} ${i + 1}",
                      )),
              ]);
            }),
          ] else ...[
            Text(
              L10n.of(context).customPageTurnConfig,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            for (var row = 0; row < 3; row++) ...[
              Row(
                spacing: 8,
                children: [
                  for (var col = 0; col < 3; col++) cell(row * 3 + col)
                ],
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      );
    }

    Widget autoTranslateSelection() {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        trailing: ui.AnxSwitch(
          compact: true,
          label: L10n.of(context).readingPageAutoTranslateSelection,
          value: Prefs().autoTranslateSelection,
          onChanged: (bool value) => setState(() {
            Prefs().autoTranslateSelection = value;
          }),
        ),
        title: Text(L10n.of(context).readingPageAutoTranslateSelection),
      );
    }

    Widget autoSummaryPreviousContent() {
      final delayLabels = [
        L10n.of(context).readingPageAutoSummaryDelayEveryTime,
        L10n.of(context).readingPageAutoSummaryDelay30Minutes,
        L10n.of(context).readingPageAutoSummaryDelay3Hours,
        L10n.of(context).readingPageAutoSummaryDelayNextDay,
        L10n.of(context).readingPageAutoSummaryDelay3Days,
        L10n.of(context).readingPageAutoSummaryDelay1Week,
      ];
      return Column(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(L10n.of(context).readingPageAutoSummaryPreviousContent),
            trailing: ui.AnxSwitch(
              compact: true,
              label: L10n.of(context).readingPageAutoSummaryPreviousContent,
              value: Prefs().autoSummaryPreviousContent,
              onChanged: (bool value) => setState(() {
                Prefs().autoSummaryPreviousContent = value;
              }),
            ),
          ),
          if (Prefs().autoSummaryPreviousContent)
            Padding(
              padding: const EdgeInsets.only(left: 16.0),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 56,
                        child: Text(
                          delayLabels[Prefs().autoSummaryDelayLevel],
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      Expanded(
                        child: ReaderSlider(
                          min: 0,
                          max: 5,
                          divisions: 5,
                          label: L10n.of(context)
                              .readingPageAutoSummaryPreviousContent,
                          format: (v) => delayLabels[v.round()],
                          value: Prefs().autoSummaryDelayLevel.toDouble(),
                          onChanged: (value) => setState(() {
                            Prefs().autoSummaryDelayLevel = value.toInt();
                          }),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Text(
                      L10n.of(context).readingPageAutoSummaryDelaySubtitle(
                          delayLabels[Prefs().autoSummaryDelayLevel]),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    Widget autoMarkSelection() {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        trailing: ui.AnxSwitch(
          compact: true,
          label: L10n.of(context).readingPageAutoMarkSelection,
          value: Prefs().autoMarkSelection,
          onChanged: (bool value) => setState(() {
            Prefs().autoMarkSelection = value;
          }),
        ),
        title: Text(L10n.of(context).readingPageAutoMarkSelection),
        subtitle: Text(L10n.of(context).readingPageAutoMarkSelectionTips),
      );
    }

    ListTile autoAdjustReadingTheme() {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(L10n.of(context).readingPageAutoAdjustReadingTheme),
        subtitle: Text(L10n.of(context).readingPageAutoAdjustReadingThemeTips),
        trailing: ui.AnxSwitch(
          compact: true,
          label: L10n.of(context).readingPageAutoAdjustReadingTheme,
          value: Prefs().autoAdjustReadingTheme,
          onChanged: (bool value) => setState(() {
            Prefs().autoAdjustReadingTheme = value;
          }),
        ),
      );
    }

    ListTile keyboardTurnPage() {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(L10n.of(context).readingPageVolumeKeyTurnPage),
        trailing: ui.AnxSwitch(
          compact: true,
          label: L10n.of(context).readingPageVolumeKeyTurnPage,
          value: Prefs().volumeKeyTurnPage,
          onChanged: (bool value) => setState(() {
            Prefs().volumeKeyTurnPage = value;
          }),
        ),
      );
    }

    ListTile swapPageTurnArea() {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(L10n.of(context).readingPageSwapPageTurnArea),
        subtitle: Text(L10n.of(context).readingPageSwapPageTurnAreaTips),
        trailing: ui.AnxSwitch(
          compact: true,
          label: L10n.of(context).readingPageSwapPageTurnArea,
          value: Prefs().swapPageTurnArea,
          onChanged: (bool value) => setState(() {
            Prefs().swapPageTurnArea = value;
          }),
        ),
      );
    }

    ListTile showMenuOnHover() {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(L10n.of(context).readingPageShowMenuOnHover),
        subtitle: Text(L10n.of(context).readingPageShowMenuOnHoverTips),
        trailing: ui.AnxSwitch(
          compact: true,
          label: L10n.of(context).readingPageShowMenuOnHover,
          value: Prefs().showMenuOnHover,
          onChanged: (bool value) => setState(() {
            Prefs().showMenuOnHover = value;
          }),
        ),
      );
    }

    ListTile keyboardShortcutTurnPage() {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(L10n.of(context).readingPageKeyboardShortcutTurnPage),
        subtitle:
            Text(L10n.of(context).readingPageKeyboardShortcutTurnPageTips),
        trailing: ui.AnxSwitch(
          compact: true,
          label: L10n.of(context).readingPageKeyboardShortcutTurnPage,
          value: Prefs().keyboardShortcutTurnPage,
          onChanged: (bool value) => setState(() {
            Prefs().keyboardShortcutTurnPage = value;
          }),
        ),
      );
    }

    return ReadingSettingsList(
      padding: const EdgeInsets.all(8.0),
      children: [
        fullScreen(),
        if (AnxPlatform.isAndroid) keyboardTurnPage(),
        swapPageTurnArea(),
        showMenuOnHover(),
        if (AnxPlatform.isDesktop) keyboardShortcutTurnPage(),
        autoAdjustReadingTheme(),
        autoTranslateSelection(),
        autoMarkSelection(),
        autoSummaryPreviousContent(),
        screenTimeout(),
        pageTurningControl(),
      ],
    );
  }
}
