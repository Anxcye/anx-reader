import 'package:anx_reader/widgets/common/reader_dropdown.dart';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/theme.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book_style.dart';
import 'package:anx_reader/models/font_model.dart';
import 'package:anx_reader/models/read_theme.dart';
import 'package:anx_reader/page/book_player/epub_player.dart';
import 'package:anx_reader/page/settings_page/subpage/fonts.dart';
import 'package:anx_reader/service/book_player/book_player_server.dart';
import 'package:anx_reader/service/font.dart';
import 'package:anx_reader/utils/font_parser.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/widgets/common/reader_slider.dart';
import 'package:anx_reader/widgets/icon_and_text.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/more_settings.dart';
import 'package:anx_reader/widgets/reading_page/widget_title.dart';
import 'package:anx_reader/widgets/reading_page/widgets/bgimg_selector.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';

enum PageTurn {
  noAnimation,
  slide,
  scroll,
  curl,
  cover;

  String getLabel(BuildContext context) {
    switch (this) {
      case PageTurn.noAnimation:
        return L10n.of(context).noAnimation;
      case PageTurn.slide:
        return L10n.of(context).slide;
      case PageTurn.scroll:
        return L10n.of(context).scroll;
      case PageTurn.curl:
        return L10n.of(context).pageCurl;
      case PageTurn.cover:
        return L10n.of(context).pageCover;
    }
  }
}

class PageTurnStyleMenu extends StatelessWidget {
  const PageTurnStyleMenu({
    super.key,
    required this.onSelected,
    this.singleLineAnchor = false,
  });

  final ValueChanged<PageTurn> onSelected;
  final bool singleLineAnchor;

  @override
  Widget build(BuildContext context) {
    return ReaderDropdown<PageTurn>(
      label: L10n.of(context).readingPagePageTurningMethod,
      singleLineAnchor: singleLineAnchor,
      value: Prefs().pageTurnStyle,
      options: {
        for (final value in PageTurn.values) value: value.getLabel(context),
      },
      onChanged: (value) {
        Prefs().pageTurnStyle = value;
        onSelected(value);
      },
    );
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        children: [
          widgetTitle(L10n.of(context).readingPageStyle, ReadingSettings.theme),
          sliders(),
          const SizedBox(height: 10),
          fontAndPageTurn(),
          const Divider(),
          LayoutBuilder(builder: (context, constraints) {
            final backgroundButton = OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: () {
                widget.setCurrentPage(const BgimgSelector());
              },
              icon: const ui.AnxLineIcon(ui.AnxGlyph.forward),
              iconAlignment: IconAlignment.end,
              label: Text(L10n.of(context).readingPageStyleBackground),
            );
            if (_stackControls(constraints, 300)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  themeSelector(),
                  const SizedBox(height: 6),
                  backgroundButton,
                ],
              );
            }
            return Row(children: [
              Expanded(child: themeSelector()),
              const SizedBox(width: 8),
              backgroundButton,
            ]);
          }),
          const SizedBox(height: 8),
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
    // fontDir.listSync().forEach((element) {
    //   if (element is File) {
    //     fontList.add(FontModel(
    //       label: getFontNameFromFile(element),
    //       name: 'customFont' + ,
    //       path:
    //           'http://127.0.0.1:${Server().port}/fonts/${element.path.split('/').last}',
    //     ));
    //   }
    // });
    // name = 'customFont' + index
    for (int i = 0; i < fontDir.listSync().length; i++) {
      File element = fontDir.listSync()[i] as File;
      fontList.add(FontModel(
        label: getFontNameFromFile(element),
        name: 'customFont$i',
        path:
            'http://127.0.0.1:${Server().port}/fonts/${element.path.split(Platform.pathSeparator).last}',
      ));
    }

    return fontList;
  }

  Widget fontAndPageTurn() {
    // Keep a single model list per build; paths are stable selection IDs.
    final availableFonts = fonts();
    final selected = availableFonts.firstWhere(
      (font) => font.path == Prefs().font.path,
      orElse: () => availableFonts.firstWhere((font) => font.name == 'book'),
    );

    return _responsivePair(
      (stacked) => PageTurnStyleMenu(
        singleLineAnchor: !stacked,
        onSelected: (value) {
          widget.epubPlayerKey.currentState!.changePageTurnStyle(value);
          setState(() {});
        },
      ),
      (stacked) => ReaderDropdown<String>(
        singleLineAnchor: !stacked,
        label: L10n.of(context).font,
        value: selected.path,
        options: {
          for (final font in availableFonts) font.path: font.label,
        },
        actionOptions: {
          for (final font in availableFonts)
            if (font.name == 'download' || font.name == 'newFont') font.path,
        },
        optionGlyphs: {
          for (final font in availableFonts)
            if (font.name == 'download')
              font.path: ui.AnxGlyph.download
            else if (font.name == 'newFont')
              font.path: ui.AnxGlyph.add,
        },
        onChanged: (path) async {
          final font = availableFonts.firstWhere((font) => font.path == path);
          if (font.name == 'newFont') {
            widget.hideAppBarAndBottomBar(false);
            await importFont();
            if (mounted) setState(() {});
            return;
          } else if (font.name == 'download') {
            widget.hideAppBarAndBottomBar(false);
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const FontsSettingPage()),
            );
            if (mounted) setState(() {});
            return;
          }
          widget.epubPlayerKey.currentState!.changeFont(font);
          Prefs().font = font;
          setState(() {});
        },
      ),
      minWidth: 290,
      gap: 10,
    );
  }

  // Stack paired controls instead of squeezing their labels and touch targets
  // when large accessibility text or narrow windows reduce usable width.
  bool _stackControls(BoxConstraints constraints, double minWidth) =>
      constraints.maxWidth <
      minWidth * MediaQuery.textScalerOf(context).scale(1);

  Widget _responsivePair(
      Widget Function(bool stacked) first, Widget Function(bool stacked) second,
      {required double minWidth, double gap = 0}) {
    return LayoutBuilder(builder: (context, constraints) {
      if (_stackControls(constraints, minWidth)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first(true), SizedBox(height: gap), second(true)],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first(false)),
          SizedBox(width: gap),
          Expanded(child: second(false)),
        ],
      );
    });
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

  Widget lineHeightAndParagraphSpacingSlider() {
    final enabled = !Prefs().useBookStyles;
    return _responsivePair(
      (_) => Row(children: [
        IconAndText(
          icon: const Icon(Icons.line_weight),
          text: L10n.of(context).readingPageLineSpacing,
        ),
        Expanded(
          child: ReaderSlider(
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
              label: L10n.of(context).readingPageLineSpacing,
              format: (v) => (v / 3 * 10).round().toString()),
        ),
      ]),
      (_) => Row(children: [
        IconAndText(
          icon: const Icon(Icons.height),
          text: L10n.of(context).readingPageParagraphSpacing,
        ),
        Expanded(
          child: ReaderSlider(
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
            label: L10n.of(context).readingPageParagraphSpacing,
            format: (v) => (v / 5 * 10).round().toString(),
          ),
        ),
      ]),
      minWidth: 300,
    );
  }

  Row fontSizeSlider() {
    bool enabled = !Prefs().useBookStyles;
    return Row(
      children: [
        IconAndText(
          icon: const Icon(Icons.format_size),
          text: L10n.of(context).readingPageFontSize,
        ),
        Expanded(
          child: ReaderSlider(
            value: bookStyle.fontSize,
            onChanged: enabled
                ? (double value) {
                    setState(() {
                      bookStyle.fontSize = value;
                      widget.epubPlayerKey.currentState!.changeStyle(bookStyle);
                      Prefs().saveBookStyleToPrefs(bookStyle);
                    });
                  }
                : null,
            min: 0.5,
            max: 3.0,
            divisions: 25,
            label: L10n.of(context).readingPageFontSize,
            format: (v) => v.toStringAsFixed(2),
          ),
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

    await showReaderDialog<void>(
      context: navigatorKey.currentState!.overlay!.context,
      builder: (BuildContext context) {
        return ReaderDialog(
          content: SingleChildScrollView(
            child: ColorPicker(
              portraitOnly: true,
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
                Navigator.of(context).pop(pickedColor.value.toRadixString(16));
              },
            ),
          ],
        );
      },
    );

    return pickedColor.value.toRadixString(16);
  }
}
