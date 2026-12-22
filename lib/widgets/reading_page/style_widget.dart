import 'dart:async';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book_style.dart';
import 'package:anx_reader/models/font_model.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/page/settings_page/subpage/fonts.dart';
import 'package:anx_reader/service/book_player/book_player_server.dart';
import 'package:anx_reader/service/font.dart';
import 'package:anx_reader/utils/font_parser.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/widgets/icon_and_text.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/more_settings.dart';
import 'package:anx_reader/widgets/reading_page/reading_line_settings.dart';
import 'package:anx_reader/widgets/reading_page/widget_title.dart';
import 'package:anx_reader/dao/theme.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/read_theme.dart';
import 'package:anx_reader/page/book_player/epub_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

enum PageTurn {
  noAnimation,
  cover,
  slide,
  scroll;

  String getLabel(BuildContext context) {
    switch (this) {
      case PageTurn.noAnimation:
        return L10n.of(context).noAnimation;
      case PageTurn.cover:
        return L10n.of(context).pageTurnCover;
      case PageTurn.slide:
        return L10n.of(context).slide;
      case PageTurn.scroll:
        return L10n.of(context).scroll;
    }
  }
}

class StyleWidget extends StatefulWidget {
  const StyleWidget({
    super.key,
    required this.themes,
    required this.epubPlayerKey,
    required this.setCurrentPage,
    required this.hideAppBarAndBottomBar,
  });

  final List<ReadTheme> themes;
  final GlobalKey<EpubPlayerState> epubPlayerKey;
  final Function setCurrentPage;
  final Function hideAppBarAndBottomBar;

  @override
  StyleWidgetState createState() => StyleWidgetState();
}

class StyleWidgetState extends State<StyleWidget> {
  BookStyle bookStyle = Prefs().bookStyle;
  int? currentThemeId = Prefs().readTheme.id;

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          widgetTitle(l.readingBarLayout, ReadingSettings.style),
          sliders(),
          const SizedBox(height: 10),
          pageTurnSegmented(),
          const SizedBox(height: 10),
          ReadingLineQuickRow(
            bookStyle: bookStyle,
            onSelectStyle: (style) {
              setState(() {
                bookStyle = bookStyle.copyWith(readingLineStyle: style.code);
              });
              Prefs().saveBookStyleToPrefs(bookStyle);
              widget.epubPlayerKey.currentState?.updateReadingLines(bookStyle);
            },
            onOpenDetail: () {
              BookStyle initial = Prefs().bookStyle;
              if (initial.readingLineStyleEnum == ReadingLineStyle.none) {
                initial = initial.copyWith(
                  readingLineStyle: ReadingLineStyle.dotted.code,
                );
                Prefs().saveBookStyleToPrefs(initial);
                widget.epubPlayerKey.currentState?.updateReadingLines(initial);
              }
              widget.setCurrentPage(
                ReadingLineSettingsPanel(
                  initialBookStyle: initial,
                  onBack: () {
                    widget.setCurrentPage(
                      StyleWidget(
                        themes: widget.themes,
                        epubPlayerKey: widget.epubPlayerKey,
                        setCurrentPage: widget.setCurrentPage,
                        hideAppBarAndBottomBar: widget.hideAppBarAndBottomBar,
                      ),
                    );
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          fontSelectorRow(),
        ],
      ),
    );
  }

  List<FontModel> fonts() {
    Directory fontDir = getFontDir();
    List<FontModel> fontList = [
      FontModel(
        label: L10n.of(context).downloadFonts,
        name: 'download',
        path: 'download',
      ),
      FontModel(
        label: L10n.of(context).addNewFont,
        name: 'newFont',
        path: 'newFount',
      ),
      FontModel(
        label: L10n.of(context).followBook,
        name: 'book',
        path: 'book',
      ),
      FontModel(
        label: L10n.of(context).systemFont,
        name: 'system',
        path: 'system',
      ),
    ];
    try {
      if (!fontDir.existsSync()) return fontList;
      final files = fontDir.listSync().whereType<File>().toList();
      for (var i = 0; i < files.length; i++) {
        final file = files[i];
        fontList.add(FontModel(
          label: getFontNameFromFile(file),
          name: 'customFont$i',
          path:
              'http://127.0.0.1:${Server().port}/fonts/${file.path.split(Platform.pathSeparator).last}',
        ));
      }
    } on FileSystemException catch (error, stackTrace) {
      AnxLog.warning('Unable to list custom fonts', error, stackTrace);
    }

    return fontList;
  }

  Widget pageTurnSegmented() {
    final l10n = L10n.of(context);
    final isEInk = Prefs().eInkMode;
    final current =
        isEInk ? Prefs().effectivePageTurnStyle : Prefs().pageTurnStyle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final mode in PageTurn.values)
              ChoiceChip(
                key: ValueKey('page-turn-chip-${mode.name}'),
                label: Text(
                  mode.getLabel(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                selected: current == mode,
                showCheckmark: false,
                color: isEInk
                    ? WidgetStateProperty.resolveWith((states) =>
                        states.contains(WidgetState.selected)
                            ? Colors.black
                            : Colors.white)
                    : null,
                shape: isEInk
                    ? const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      )
                    : null,
                side: isEInk
                    ? BorderSide(
                        color: mode == PageTurn.noAnimation
                            ? Colors.black
                            : Colors.black54,
                        width: mode == PageTurn.noAnimation ? 1.4 : 1.0,
                      )
                    : null,
                labelStyle: isEInk
                    ? TextStyle(
                        color: current == mode
                            ? Colors.white
                            : (mode == PageTurn.noAnimation
                                ? Colors.black
                                : Colors.black54),
                        fontWeight:
                            current == mode ? FontWeight.w700 : FontWeight.w500,
                      )
                    : null,
                onSelected: isEInk
                    ? null
                    : (_) {
                        setState(() {
                          Prefs().pageTurnStyle = mode;
                          widget.epubPlayerKey.currentState
                              ?.changePageTurnStyle(mode);
                        });
                      },
              ),
          ],
        ),
        if (isEInk) ...[
          const SizedBox(height: 8),
          Container(
            key: const ValueKey('eink-page-turn-locked-banner'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.black, width: 1.2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.eInkPageTurnLockedTip,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.black,
                        height: 1.35,
                      ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const ValueKey('style-eink-manual-refresh-btn'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: Colors.black,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: Colors.black, width: 1.2),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                  onPressed: () {
                    unawaited(
                      widget.epubPlayerKey.currentState
                          ?.triggerEInkFullRefresh(manual: true),
                    );
                  },
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(l10n.eInkManualFullRefresh),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget fontSelectorRow() {
    final availableFonts = fonts();
    FontModel font = availableFonts.firstWhere(
        (element) => element.path == Prefs().font.path,
        orElse: () => FontModel(
            label: L10n.of(context).followBook, name: 'book', path: 'book'));

    Widget? leadingIcon(String name) {
      if (name == 'download') {
        return const Icon(Icons.download);
      } else if (name == 'newFont') {
        return const Icon(Icons.add);
      }
      return null;
    }

    return SizedBox(
      width: double.infinity,
      child: DropdownMenu<FontModel>(
        label: Text(L10n.of(context).font),
        expandedInsets: EdgeInsets.zero,
        initialSelection: font,
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Prefs().eInkMode ? 0 : 12),
          ),
          enabledBorder: Prefs().eInkMode
              ? const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Colors.black, width: 1.2),
                )
              : null,
          focusedBorder: Prefs().eInkMode
              ? const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Colors.black, width: 1.8),
                )
              : null,
        ),
        onSelected: (FontModel? selected) async {
          if (selected == null) return;
          if (selected.name == 'newFont') {
            widget.hideAppBarAndBottomBar(false);
            await importFont();
            return;
          } else if (selected.name == 'download') {
            widget.hideAppBarAndBottomBar(false);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const FontsSettingPage(),
              ),
            );
            return;
          } else {
            epubPlayerKey.currentState!.changeFont(selected);
            Prefs().font = selected;
          }
        },
        dropdownMenuEntries: availableFonts
            .map((item) => DropdownMenuEntry(
                  value: item,
                  label: item.label,
                  leadingIcon: leadingIcon(item.name),
                ))
            .toList(),
      ),
    );
  }

  Padding sliders() {
    return Padding(
      padding: const EdgeInsets.all(3.0),
      child: Column(
        children: [
          fontSizeSlider(),
          lineHeightAndParagraphSpacingSlider(),
        ],
      ),
    );
  }

  Row lineHeightAndParagraphSpacingSlider() {
    bool enabled = !Prefs().useBookStyles;
    return Row(
      children: [
        IconAndText(
          icon: const Icon(Icons.line_weight),
          text: L10n.of(context).readingPageLineSpacing,
        ),
        Expanded(
          child: Slider(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              value: bookStyle.lineHeight,
              onChanged: enabled
                  ? (double value) {
                      setState(() {
                        bookStyle.lineHeight = value;
                        widget.epubPlayerKey.currentState!
                            .changeStyle(bookStyle);
                        Prefs().saveBookStyleToPrefs(bookStyle);
                      });
                    }
                  : null,
              min: 0,
              max: 3,
              divisions: 10,
              label: (bookStyle.lineHeight / 3 * 10).round().toString()),
        ),
        IconAndText(
          icon: const Icon(Icons.height),
          text: L10n.of(context).readingPageParagraphSpacing,
        ),
        Expanded(
          child: Slider(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            value: bookStyle.paragraphSpacing,
            onChanged: enabled
                ? (double value) {
                    setState(() {
                      bookStyle.paragraphSpacing = value;
                      widget.epubPlayerKey.currentState!.changeStyle(bookStyle);
                      Prefs().saveBookStyleToPrefs(bookStyle);
                    });
                  }
                : null,
            min: 0,
            max: 5,
            divisions: 10,
            label: (bookStyle.paragraphSpacing / 5 * 10).round().toString(),
          ),
        ),
      ],
    );
  }

  Row fontSizeSlider() {
    final isEInk = Prefs().eInkMode;
    bool enabled = !Prefs().useBookStyles;
    void applyFontSize(double next) {
      final clamped = (next.clamp(0.5, 3.0) * 10).round() / 10.0;
      setState(() {
        bookStyle.fontSize = clamped;
        widget.epubPlayerKey.currentState?.changeStyle(bookStyle);
        Prefs().saveBookStyleToPrefs(bookStyle);
      });
    }

    final stepBtnStyle = OutlinedButton.styleFrom(
      minimumSize: Size(isEInk ? 52 : 44, isEInk ? 48 : 36),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      side: isEInk ? const BorderSide(color: Colors.black, width: 1.2) : null,
      shape: isEInk
          ? const RoundedRectangleBorder(borderRadius: BorderRadius.zero)
          : null,
    );

    return Row(
      children: [
        OutlinedButton(
          onPressed:
              enabled ? () => applyFontSize(bookStyle.fontSize - 0.1) : null,
          style: stepBtnStyle,
          child: const Text('A-'),
        ),
        Expanded(
          child: Slider(
            value: bookStyle.fontSize.clamp(0.5, 3.0),
            onChanged: enabled ? applyFontSize : null,
            min: 0.5,
            max: 3.0,
            divisions: 25,
            label: bookStyle.fontSize.toStringAsFixed(1),
          ),
        ),
        OutlinedButton(
          onPressed:
              enabled ? () => applyFontSize(bookStyle.fontSize + 0.1) : null,
          style: stepBtnStyle,
          child: const Text('A+'),
        ),
      ],
    );
  }

  SizedBox themeSelector() {
    const size = 40.0;
    const paddingSize = 5.0;
    EdgeInsetsGeometry padding = const EdgeInsets.all(paddingSize);
    return SizedBox(
      height: size + paddingSize * 2,
      child: ListView.builder(
        itemCount: widget.themes.length + 1,
        scrollDirection: Axis.horizontal,
        itemBuilder: (context, index) {
          if (index == widget.themes.length) {
            // add a new theme
            return Padding(
              padding: padding,
              child: Container(
                  padding: padding,
                  width: size,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(50),
                    border: Border.all(
                      color: Colors.black45,
                      width: 1,
                    ),
                  ),
                  child: InkWell(
                    onTap: () async {
                      int currId = await themeDao.insertTheme(ReadTheme(
                          backgroundColor: 'ff121212',
                          textColor: 'ffcccccc',
                          backgroundImagePath: ''));
                      widget.setCurrentPage(ThemeChangeWidget(
                        readTheme: ReadTheme(
                            id: currId,
                            backgroundColor: 'ff121212',
                            textColor: 'ffcccccc',
                            backgroundImagePath: ''),
                        setCurrentPage: widget.setCurrentPage,
                      ));
                    },
                    child: Icon(Icons.add,
                        size: size / 2,
                        color: Color(int.parse('0x${'ffcccccc'}'))),
                  )),
            );
          }
          // theme list
          return Padding(
            padding: padding,
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                color: Color(
                    int.parse('0x${widget.themes[index].backgroundColor}')),
                borderRadius: BorderRadius.circular(50),
                border: Border.all(
                  color: index + 1 == currentThemeId
                      ? Theme.of(context).primaryColor
                      : Colors.black45,
                  width: index + 1 == currentThemeId ? 3 : 1,
                ),
              ),
              height: size,
              width: size,
              child: InkWell(
                onTap: () {
                  Prefs().saveReadThemeToPrefs(widget.themes[index]);
                  widget.epubPlayerKey.currentState!
                      .changeTheme(widget.themes[index]);
                  setState(() {
                    currentThemeId = widget.themes[index].id;
                  });
                },
                onSecondaryTap: () {
                  setState(() {
                    widget.setCurrentPage(ThemeChangeWidget(
                      readTheme: widget.themes[index],
                      setCurrentPage: widget.setCurrentPage,
                    ));
                  });
                },
                onLongPress: () {
                  setState(() {
                    widget.setCurrentPage(ThemeChangeWidget(
                      readTheme: widget.themes[index],
                      setCurrentPage: widget.setCurrentPage,
                    ));
                  });
                },
                child: Center(
                  child: Text(
                    "A",
                    style: TextStyle(
                      color: Color(
                          int.parse('0x${widget.themes[index].textColor}')),
                      fontSize: size / 3,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class ThemeChangeWidget extends StatefulWidget {
  const ThemeChangeWidget({
    super.key,
    required this.readTheme,
    required this.setCurrentPage,
  });

  final ReadTheme readTheme;
  final Function setCurrentPage;

  @override
  State<ThemeChangeWidget> createState() => _ThemeChangeWidgetState();
}

class _ThemeChangeWidgetState extends State<ThemeChangeWidget> {
  late ReadTheme readTheme;

  @override
  void initState() {
    super.initState();
    readTheme = widget.readTheme;
  }

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      IconButton(
        onPressed: () async {
          String? pickingColor =
              await showColorPickerDialog(readTheme.backgroundColor);
          if (pickingColor != '') {
            setState(() {
              readTheme.backgroundColor = pickingColor!;
            });
            themeDao.updateTheme(readTheme);
          }
        },
        icon: Icon(Icons.circle,
            size: 80,
            color: Color(int.parse('0x${readTheme.backgroundColor}'))),
      ),
      IconButton(
          onPressed: () async {
            String? pickingColor =
                await showColorPickerDialog(readTheme.textColor);
            if (pickingColor != '') {
              setState(() {
                readTheme.textColor = pickingColor!;
              });
              themeDao.updateTheme(readTheme);
            }
          },
          icon: Icon(Icons.text_fields,
              size: 60, color: Color(int.parse('0x${readTheme.textColor}')))),
      const Expanded(
        child: SizedBox(),
      ),
      IconButton(
        onPressed: () {
          themeDao.deleteTheme(readTheme.id!);
          widget.setCurrentPage(const SizedBox(height: 1));
          // setState(() {});
        },
        icon: const Icon(
          Icons.delete,
          size: 40,
        ),
      ),
    ]);
  }

  Future<String?> showColorPickerDialog(String currColor) async {
    Color pickedColor = Color(int.parse('0x$currColor'));

    await showDialog<void>(
      context: navigatorKey.currentState!.overlay!.context,
      builder: (BuildContext context) {
        return AlertDialog(
          content: SingleChildScrollView(
            child: ColorPicker(
              hexInputBar: true,
              pickerColor: pickedColor,
              onColorChanged: (Color color) {
                pickedColor = color;
              },
              pickerAreaHeightPercent: 0.8,
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: const Text('OK'),
              onPressed: () {
                Navigator.of(context)
                    .pop(pickedColor.toARGB32().toRadixString(16));
              },
            ),
          ],
        );
      },
    );

    return pickedColor.toARGB32().toRadixString(16);
  }
}
