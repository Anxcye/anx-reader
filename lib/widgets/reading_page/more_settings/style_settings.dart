import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/text_alignment.dart';
import 'package:anx_reader/enums/writing_mode.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book_style.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/widgets/common/reader_slider.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/custom_css_editor.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';

// Reusable style slider widget that can be disabled
class StyleSlider extends StatelessWidget {
  final ui.AnxGlyph icon;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final int divisions;
  final String Function(double) labelFormatter;
  final bool enabled;

  const StyleSlider({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    required this.divisions,
    required this.labelFormatter,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final s = ui.AnxTheme.of(context);
    final tint = enabled ? s.accent : s.secondary;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          ExcludeSemantics(
              child: Row(
            children: [
              ui.AnxLineIcon(icon, size: 17, color: s.secondary),
              const SizedBox(width: 9),
              Expanded(
                  child: Text(label,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: enabled ? s.text : s.secondary))),
              const SizedBox(width: 6),
              Text(labelFormatter(value),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tint,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          )),
          ReaderSlider(
            value: value,
            onChanged: enabled ? onChanged : null,
            min: min,
            max: max,
            divisions: divisions,
            label: label,
            format: labelFormatter,
          ),
        ],
      ),
    );
  }
}

class StyleSettings extends StatefulWidget {
  const StyleSettings({super.key});

  @override
  State<StyleSettings> createState() => _StyleSettingsState();
}

class _StyleSettingsState extends State<StyleSettings> {
  @override
  Widget build(BuildContext context) {
    Widget useBookStylesSwitch() {
      final s = ui.AnxTheme.of(context);
      final l10n = L10n.of(context);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
              child: Text(l10n.useBookStyles,
                  style: TextStyle(
                      color: s.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600))),
          ui.AnxSwitch(
            label: l10n.useBookStyles,
            compact: true,
            value: Prefs().useBookStyles,
            onChanged: (bool value) {
              setState(() {
                Prefs().useBookStyles = value;
                epubPlayerKey.currentState?.changeStyle(Prefs().bookStyle);
              });
            },
          )
        ]),
        Text(l10n.useBookStylesDescription,
            style: TextStyle(fontSize: 13, color: s.secondary, height: 1.5)),
        const SizedBox(height: 12),
      ]);
    }

    Widget textIndent(BookStyle bookStyle, StateSetter setState) {
      bool enabled = !Prefs().useBookStyles;
      return StyleSlider(
        icon: ui.AnxGlyph.indent,
        label: L10n.of(context).readingPageIndent,
        value: bookStyle.indent,
        onChanged: (double value) {
          setState(() {
            bookStyle.indent = value;
            epubPlayerKey.currentState?.changeStyle(bookStyle);
            Prefs().saveBookStyleToPrefs(bookStyle);
          });
        },
        min: -0.5,
        max: 8,
        divisions: 17,
        labelFormatter: (value) => value < 0
            ? L10n.of(context).readingPageIndentNoChange
            : value.toStringAsFixed(1),
        enabled: enabled,
      );
    }

    Widget sideMarginSlider(BookStyle bookStyle, StateSetter setState) {
      return StyleSlider(
        icon: Prefs().writingMode == WritingModeEnum.verticalRl
            ? ui.AnxGlyph.height
            : ui.AnxGlyph.width,
        label: Prefs().writingMode == WritingModeEnum.verticalRl
            ? L10n.of(context).readingPageVerticleMargin
            : L10n.of(context).readingPageSideMargin,
        value: bookStyle.sideMargin,
        onChanged: (double value) {
          setState(() {
            bookStyle.sideMargin = value;
            epubPlayerKey.currentState?.changeStyle(bookStyle);
            Prefs().saveBookStyleToPrefs(bookStyle);
          });
        },
        min: 0,
        max: 20,
        divisions: 20,
        labelFormatter: (value) => value.toStringAsFixed(1),
        enabled: true, // Side margin is always enabled
      );
    }

    Widget letterSpacingSlider(BookStyle bookStyle, StateSetter setState) {
      bool enabled = !Prefs().useBookStyles;
      return StyleSlider(
        icon: ui.AnxGlyph.swap,
        label: L10n.of(context).readingPageLetterSpacing,
        value: bookStyle.letterSpacing,
        onChanged: (double value) {
          setState(() {
            bookStyle.letterSpacing = value;
            epubPlayerKey.currentState?.changeStyle(bookStyle);
            Prefs().saveBookStyleToPrefs(bookStyle);
          });
        },
        min: -3,
        max: 7,
        divisions: 10,
        labelFormatter: (value) => value.toStringAsFixed(0),
        enabled: enabled,
      );
    }

    Widget topBottomMarginSlider(BookStyle bookStyle, StateSetter update) {
      final vertical = Prefs().writingMode == WritingModeEnum.verticalRl;
      final l10n = L10n.of(context);
      Widget edge(bool first) => StyleSlider(
            icon: first
                ? (vertical ? ui.AnxGlyph.jumpRight : ui.AnxGlyph.jumpTop)
                : (vertical ? ui.AnxGlyph.jumpLeft : ui.AnxGlyph.jumpBottom),
            label: first
                ? (vertical
                    ? l10n.readingPageRightMargin
                    : l10n.readingPageTopMargin)
                : (vertical
                    ? l10n.readingPageLeftMargin
                    : l10n.readingPageBottomMargin),
            value: first ? bookStyle.topMargin : bookStyle.bottomMargin,
            onChanged: (value) {
              update(() {
                if (first) {
                  bookStyle.topMargin = value;
                } else {
                  bookStyle.bottomMargin = value;
                }
                epubPlayerKey.currentState?.changeStyle(bookStyle);
                Prefs().saveBookStyleToPrefs(bookStyle);
              });
            },
            min: 0,
            max: 200,
            divisions: 10,
            labelFormatter: (v) => (v / 20).toStringAsFixed(0),
          );
      return LayoutBuilder(
          builder: (context, box) => box.maxWidth <
                  MediaQuery.textScalerOf(context).scale(280)
              ? Column(children: [edge(true), edge(false)])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: edge(true)),
                  const SizedBox(width: 24),
                  Expanded(child: edge(false))
                ]));
    }

    Widget fontWeightSlider(BookStyle bookStyle, StateSetter setState) {
      bool enabled = !Prefs().useBookStyles;
      return StyleSlider(
        icon: ui.AnxGlyph.bold,
        label: L10n.of(context).readingPageFontWeight,
        value: bookStyle.fontWeight,
        onChanged: (double value) {
          setState(() {
            bookStyle.fontWeight = value;
            epubPlayerKey.currentState?.changeStyle(bookStyle);
            Prefs().saveBookStyleToPrefs(bookStyle);
          });
        },
        min: 100,
        max: 900,
        divisions: 8,
        labelFormatter: (value) => value.toStringAsFixed(0),
        enabled: enabled,
      );
    }

    Widget headingFontSizeSlider(BookStyle bookStyle, StateSetter setState) {
      bool enabled = !Prefs().useBookStyles;
      return StyleSlider(
        icon: ui.AnxGlyph.heading,
        label: L10n.of(context).headingFontSize,
        value: bookStyle.headingFontSize,
        onChanged: (double value) {
          setState(() {
            bookStyle.headingFontSize = value;
            epubPlayerKey.currentState?.changeStyle(bookStyle);
            Prefs().saveBookStyleToPrefs(bookStyle);
          });
        },
        min: 0.5,
        max: 2.0,
        divisions: 15,
        labelFormatter: (value) => value.toStringAsFixed(1),
        enabled: enabled,
      );
    }

    Widget textAlignment() {
      final l10n = L10n.of(context);
      final items = {
        TextAlignmentEnum.auto: (l10n.textAlignmentAuto, ui.AnxGlyph.spark),
        TextAlignmentEnum.left: (l10n.textAlignmentLeft, ui.AnxGlyph.alignLeft),
        TextAlignmentEnum.center: (
          l10n.textAlignmentCenter,
          ui.AnxGlyph.alignCenter
        ),
        TextAlignmentEnum.right: (
          l10n.textAlignmentRight,
          ui.AnxGlyph.alignRight
        ),
        TextAlignmentEnum.justify: (
          l10n.textAlignmentJustify,
          ui.AnxGlyph.alignJustify
        ),
      };
      final selected = items[Prefs().textAlignment]!;
      return Row(children: [
        Expanded(child: Text(l10n.textAlignment)),
        const SizedBox(width: 8),
        Flexible(
            child: ui.AnxContextMenu(
          label: l10n.textAlignment,
          closeLabel: MaterialLocalizations.of(context).closeButtonTooltip,
          items: [
            for (final entry in items.entries)
              ui.AnxMenuItem(entry.value.$1, entry.value.$2, () {
                setState(() => Prefs().textAlignment = entry.key);
                epubPlayerKey.currentState?.changeStyle(Prefs().bookStyle);
              }),
          ],
          anchorBuilder: (context, open) => ui.AnxButton(
              label: selected.$1,
              glyph: selected.$2,
              style: ui.AnxButtonStyle.secondary,
              onTap: open),
        )),
      ]);
    }

    Widget sliders() {
      BookStyle bookStyle = Prefs().bookStyle;
      return StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) => Column(
          children: [
            textIndent(bookStyle, setState),
            sideMarginSlider(bookStyle, setState),
            topBottomMarginSlider(bookStyle, setState),
            letterSpacingSlider(bookStyle, setState),
            fontWeightSlider(bookStyle, setState),
            headingFontSizeSlider(bookStyle, setState),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(8.0),
      child: Column(
        children: [
          useBookStylesSwitch(),
          Divider(color: ui.AnxTheme.of(context).line, thickness: 1),
          // A cached style page must see writing mode and column changes
          // before the next slider edit saves the whole book style.
          ListenableBuilder(listenable: Prefs(), builder: (_, __) => sliders()),
          Divider(color: ui.AnxTheme.of(context).line, thickness: 1),
          textAlignment(),
          CustomCSSEditor(),
        ],
      ),
    );
  }
}
