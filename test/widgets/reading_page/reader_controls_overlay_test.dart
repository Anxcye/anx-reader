import 'dart:io';
import 'dart:ui' as dart_ui;

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_notes_state.dart';
import 'package:anx_reader/models/book_style.dart';
import 'package:anx_reader/models/font_model.dart';
import 'package:anx_reader/models/read_theme.dart';
import 'package:anx_reader/page/book_player/epub_player.dart';
import 'package:anx_reader/page/settings_page/subpage/fonts.dart';
import 'package:anx_reader/providers/book_notes.dart';
import 'package:anx_reader/providers/fonts.dart';
import 'package:anx_reader/service/book_player/book_player_server.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/tts_handler.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_dropdown.dart';
import 'package:anx_reader/widgets/reading_page/notes_widget.dart';
import 'package:anx_reader/widgets/reading_page/progress_widget.dart';
import 'package:anx_reader/widgets/reading_page/reader_controls_overlay.dart';
import 'package:anx_reader/widgets/reading_page/style_widget.dart';
import 'package:anx_reader/widgets/reading_page/tts_widget.dart';
import 'package:anx_reader/widgets/reading_page/widgets/bgimg_selector.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _longFontName = '霞鹜文楷屏幕阅读专用字体';
const _captureDirectory =
    String.fromEnvironment('ANX_READER_CONTROLS_CAPTURE_DIR');
bool _fontsLoaded = false;
final _toolbar = find.byKey(const ValueKey('reader-chrome-toolbar'));
final _panel = find.byKey(const ValueKey('reader-chrome-panel'));

/// Only the name table is required by the real imported-font name parser.
void _makeSyntheticFont(File file) {
  final bytes = ByteData(46 + _longFontName.length * 2);
  bytes.setUint16(4, 1);
  for (final (i, c) in 'name'.codeUnits.indexed) {
    bytes.setUint8(12 + i, c);
  }
  bytes.setUint32(20, 28);
  bytes.setUint16(30, 1);
  bytes.setUint16(32, 18);
  bytes.setUint16(34, 3);
  bytes.setUint16(36, 1);
  bytes.setUint16(38, 2052);
  bytes.setUint16(40, 1);
  bytes.setUint16(42, _longFontName.length * 2);
  for (final (i, c) in _longFontName.codeUnits.indexed) {
    bytes.setUint16(46 + 2 * i, c);
  }
  file.writeAsBytesSync(bytes.buffer.asUint8List());
}

List<ReadTheme> get _themes => [
      ReadTheme(
          id: 1,
          backgroundColor: 'fffdf9ef',
          textColor: 'ff333333',
          backgroundImagePath: ''),
      ReadTheme(
          id: 2,
          backgroundColor: 'ffe3d6b9',
          textColor: 'ff333333',
          backgroundImagePath: ''),
      ReadTheme(
          id: 3,
          backgroundColor: 'ffcae7d5',
          textColor: 'ff333333',
          backgroundImagePath: ''),
      ReadTheme(
          id: 4,
          backgroundColor: 'ff313131',
          textColor: 'fffafafa',
          backgroundImagePath: ''),
    ];

class _FakeReader extends EpubPlayer {
  _FakeReader({required super.key})
      : super(
          book: Book.mock(),
          initialThemes: _themes,
          showOrHideAppBarAndBottomBar: (_) {},
          onLoadEnd: () {},
          updateParent: () {},
        );

  @override
  ConsumerState<EpubPlayer> createState() => _FakeReaderState();
}

class _FakeReaderState extends EpubPlayerState {
  int themeChanges = 0;

  // Use the real panel widgets and preference updates, but no actual book,
  // native WebView, database or audio playback in this geometry test.
  @override
  void initState() {
    super.initState();
    chapterTitle = '第一章：测试用长章节名称';
    chapterCurrentPage = 3;
    chapterTotalPages = 14;
    percentage = .35;
  }

  @override
  void changeTheme(ReadTheme readTheme) => themeChanges++;
  @override
  void changeStyle(BookStyle? style) {}
  @override
  void changeBgimgEffect() {}
  @override
  void changeFont(FontModel font) {}
  @override
  void changePageTurnStyle(PageTurn pageTurnStyle) {}

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xffe4d6bc),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 112, 18, 30),
          child: Text(
            List.filled(25, '清晨的风吹过山间，薄雾缓缓散去。远处的树木在阳光下渐渐清晰。').join(),
            style: const TextStyle(
                fontSize: 22,
                height: 1.6,
                color: Colors.black,
                fontFamily: 'SourceHanSerif'),
            overflow: TextOverflow.clip,
          ),
        ),
      );
}

class _SyntheticNotes extends BookNotesController {
  @override
  Future<BookNotesState> build(Book book) async => BookNotesState(
        book: book,
        allNotes: const [],
        visibleNotes: const [],
        viewSortMode: const NotesSortMode(
            field: NotesSortField.createdTime, direction: SortDirection.asc),
        exportSortMode: const NotesSortMode(
            field: NotesSortField.createdTime, direction: SortDirection.asc),
        showBookmarks: true,
        enabledTypeColors: const {},
        selectedNoteIds: const {},
      );
}

class _SyntheticFontCatalog extends Fonts {
  @override
  Future<List<RemoteFontModel>> build() async => const [
        RemoteFontModel(
          id: 'synthetic-font',
          name: 'Synthetic Font Catalog Entry',
          files: [],
          size: 0,
          preview: '',
          desc: 'Synthetic preview',
          official: 'https://example.invalid',
          license: LicenseModel(name: 'Test', url: 'https://example.invalid'),
        ),
      ];
}

class _CancelFontPicker extends FilePicker {
  int calls = 0;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    calls++;
    expect(type, FileType.custom);
    expect(allowedExtensions, ['ttf', 'otf']);
    expect(allowMultiple, isTrue);
    return null;
  }
}

class _Harness extends StatefulWidget {
  const _Harness({required this.reader, required this.book});
  final GlobalKey<EpubPlayerState> reader;
  final Book book;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  Widget? current;
  bool closed = false;
  void open(Widget? panel) => setState(() => current = panel);
  void close() => setState(() {
        closed = true;
        current = null;
      });
  void style() => open(StyleWidget(
        themes: _themes,
        epubPlayerKey: widget.reader,
        setCurrentPage: (Widget value) => open(value),
        hideAppBarAndBottomBar: (_) => close(),
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          Positioned.fill(child: _FakeReader(key: widget.reader)),
          if (!closed)
            ReaderControlsOverlay(
              appBar: AppBar(title: const Text('阅读排版测试')),
              panel: current,
              panelOwnsScroll:
                  current is ReadingNotes || current is BgimgSelector,
              onDismiss: close,
              onContents: close,
              onNotes: () => open(ReadingNotes(book: widget.book)),
              onProgress: () => open(ProgressWidget(
                  epubPlayerKey: widget.reader,
                  showOrHideAppBarAndBottomBar: (_) => close())),
              onStyle: style,
              onNarrate: () => open(TtsWidget(epubPlayerKey: widget.reader)),
            ),
        ]),
      );
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  if (_captureDirectory.isEmpty) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = await image.toByteData(format: dart_ui.ImageByteFormat.png);
      Directory(_captureDirectory).createSync(recursive: true);
      File('$_captureDirectory/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Future<void> _prepare(WidgetTester tester) async {
  final temp = Directory.systemTemp.createTempSync('anx-reader-style-test');
  final originalPath = documentPath;
  documentPath = temp.path;
  getFontDir().createSync();
  _makeSyntheticFont(File('${getFontDir().path}/long-font.otf'));
  SharedPreferences.setMockInitialValues(
      {'locale': 'zh-CN', 'openBookAnimation': false});
  await Prefs().initPrefs();
  await tester.runAsync(() async {
    await Server().start();
    await L10n.delegate.load(const Locale('zh', 'CN'));
    await L10n.delegate.load(const Locale('en'));
    if (_captureDirectory.isNotEmpty && !_fontsLoaded) {
      final cjk = File('/System/Library/Fonts/Hiragino Sans GB.ttc');
      if (cjk.existsSync()) {
        final fontData = ByteData.sublistView(cjk.readAsBytesSync());
        for (final family in [
          'TestChinese',
          'AnxSans',
          'packages/anx_reader_ui/AnxSans'
        ]) {
          final loader = FontLoader(family)..addFont(Future.value(fontData));
          final arabic = File('/System/Library/Fonts/GeezaPro.ttc');
          if (arabic.existsSync()) {
            loader.addFont(
                Future.value(ByteData.sublistView(arabic.readAsBytesSync())));
          }
          await loader.load();
        }
      }
      final serif = FontLoader('SourceHanSerif')
        ..addFont(rootBundle.load('assets/fonts/SourceHanSerifSC-Regular.otf'));
      await serif.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
      _fontsLoaded = true;
    }
  });
  Prefs().font = FontModel(
      label: _longFontName, name: 'customFont0', path: 'long-font.otf');
  addTearDown(() async {
    await tester.runAsync(() => Server().stop());
    documentPath = originalPath;
    temp.deleteSync(recursive: true);
    tester.view.reset();
  });
}

Future<GlobalKey<EpubPlayerState>> _mount(
  WidgetTester tester, {
  required Size size,
  required double scale,
  required ui.Display display,
  required bool dark,
  required GlobalKey capture,
  double keyboard = 0,
  Locale locale = const Locale('zh', 'CN'),
}) async {
  await tester.runAsync(() => L10n.delegate.load(locale));
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
  tester.view.padding = FakeViewPadding(top: 44, bottom: keyboard > 0 ? 0 : 34);
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  final reader = GlobalKey<EpubPlayerState>();
  final book = Book.mock();
  await tester.pumpWidget(RepaintBoundary(
    key: capture,
    child: ProviderScope(
        overrides: [
          bookNotesControllerProvider(book).overrideWith(_SyntheticNotes.new),
          fontsProvider.overrideWith(_SyntheticFontCatalog.new),
        ],
        child: MaterialApp(
          navigatorKey: navigatorKey,
          debugShowCheckedModeBanner: false,
          locale: locale,
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: L10n.localizationsDelegates,
          theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
            fontFamily: _captureDirectory.isEmpty ? null : 'TestChinese',
            fontFamilyFallback:
                _captureDirectory.isEmpty ? null : const ['SourceHanSerif'],
            bottomSheetTheme: BottomSheetThemeData(
                backgroundColor: dark ? const Color(0xff25262c) : Colors.white,
                shape: const RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(32)))),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: ReaderComponentTheme(
                ink: display == ui.Display.ink,
                highMaterial: display == ui.Display.liquid,
                motion: false,
                child: child!),
          ),
          home: _Harness(reader: reader, book: book),
        )),
  ));
  await tester.pumpAndSettle();
  final l10n = L10n.of(tester.element(_toolbar));
  await tester.tap(find.byTooltip(l10n.readingPageStyle));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return reader;
}

void _assertToolbar(WidgetTester tester, Size size, {double keyboard = 0}) {
  final toolbar = tester.getRect(_toolbar);
  final overlay = find.byType(ReaderControlsOverlay);
  final material = find.descendant(
      of: overlay, matching: find.byType(ui.AnxMaterialBackdrop));
  expect(material, findsWidgets);
  for (final match in material.evaluate()) {
    expect(ui.AnxMaterial.of(match), ui.AnxOptics.solid,
        reason: 'Reader chrome cannot sample the native book view');
  }
  final panel = tester.getRect(_panel);
  expect(panel.bottom, lessThanOrEqualTo(toolbar.top));
  expect(toolbar.bottom,
      lessThanOrEqualTo(size.height - (keyboard > 0 ? keyboard : 34)));
  final buttons =
      find.descendant(of: _toolbar, matching: find.byType(IconButton));
  expect(buttons.hitTestable(), findsNWidgets(5));
  expect(tester.takeException(), isNull);
}

void main() {
  for (final (name, size, scale, display, dark, keyboard) in [
    (
      '02-after-portrait',
      const Size(390, 844),
      1.0,
      ui.Display.liquid,
      false,
      0.0
    ),
    (
      '03-after-large-text',
      const Size(320, 568),
      1.8,
      ui.Display.soft,
      true,
      0.0
    ),
    (
      '04-after-landscape',
      const Size(640, 350),
      1.6,
      ui.Display.ink,
      false,
      0.0
    ),
    (
      '05-after-keyboard',
      const Size(390, 650),
      1.0,
      ui.Display.liquid,
      true,
      250.0
    ),
  ]) {
    testWidgets('style content and toolbar remain disjoint: $name',
        (tester) async {
      await _prepare(tester);
      final capture = GlobalKey();
      final reader = await _mount(tester,
          size: size,
          scale: scale,
          display: display,
          dark: dark,
          capture: capture,
          keyboard: keyboard);
      final l10n = L10n.of(tester.element(_toolbar));
      final font = find.byType(ReaderDropdown<String>);
      expect(tester.widget<ReaderDropdown<String>>(font).options.values,
          contains(_longFontName));
      expect(find.text(_longFontName), findsOneWidget);
      final background =
          find.widgetWithText(OutlinedButton, l10n.readingPageStyleBackground);
      final toolbar = tester.getRect(_toolbar);
      _assertToolbar(tester, size, keyboard: keyboard);
      // Only the content scrolls; the palettes and background button can
      // always be reached without displacing or covering the toolbar.
      // Swipe inside the real controls viewport, near its right inset
      // (rather than grabbing a slider thumb or the horizontal color list).
      if (background.hitTestable().evaluate().isEmpty) {
        final viewport = tester.getRect(_panel);
        await tester.dragFrom(Offset(viewport.right - 5, viewport.center.dy),
            const Offset(0, -800));
        await tester.pumpAndSettle();
        expect(background.hitTestable(), findsOneWidget);
      }
      await tester.ensureVisible(background);
      await tester.pumpAndSettle();
      _assertToolbar(tester, size, keyboard: keyboard);
      expect(tester.getRect(_toolbar), toolbar);
      final backdrop = tester.getRect(background);
      expect(backdrop.bottom, lessThanOrEqualTo(toolbar.top));
      expect(backdrop.top, greaterThanOrEqualTo(tester.getRect(_panel).top));
      expect(background.hitTestable(), findsOneWidget);
      final themeChip = find.text('A').first;
      await tester.ensureVisible(themeChip);
      await tester.pumpAndSettle();
      expect(themeChip.hitTestable(), findsOneWidget);
      await tester.tap(themeChip);
      await tester.pumpAndSettle();
      expect((reader.currentState! as _FakeReaderState).themeChanges, 1);
      await tester.ensureVisible(background);
      await tester.pumpAndSettle();
      await _capture(tester, capture, name);
      await tester.tap(background);
      await tester.pumpAndSettle();
      expect(find.byType(BgimgSelector), findsOneWidget);
      _assertToolbar(tester, size, keyboard: keyboard);
      final list = find.descendant(
          of: find.byType(BgimgSelector), matching: find.byType(ListView));
      expect(list, findsOneWidget);
      await tester.drag(list, const Offset(0, -1000));
      await tester.pumpAndSettle();
      final lastBackground = find.byWidgetPredicate((widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName.endsWith('/bg3.jpg'));
      expect(lastBackground, findsOneWidget);
      await tester.ensureVisible(lastBackground);
      await tester.pumpAndSettle();
      final imageBounds = tester.getRect(lastBackground);
      await tester.tapAt(Offset(
          imageBounds.left + imageBounds.width * .2, imageBounds.center.dy));
      await tester.pumpAndSettle();
      expect(Prefs().bgimg.path, endsWith('/bg3.jpg'));
      _assertToolbar(tester, size, keyboard: keyboard);
      expect(tester.getRect(_toolbar), toolbar);
      await tester
          .tapAt(Offset(size.width / 2, tester.getRect(_panel).top - 8));
      await tester.pumpAndSettle();
      expect(_toolbar, findsNothing);
    });
  }

  for (final (name, locale, size, scale, compact) in [
    (
      '06-dropdown-portrait',
      const Locale('zh', 'CN'),
      const Size(390, 844),
      1.0,
      true
    ),
    ('07-dropdown-rtl', const Locale('ar'), const Size(390, 844), 1.0, true),
    (
      '08-dropdown-large-text',
      const Locale('zh', 'CN'),
      const Size(320, 640),
      1.8,
      false
    ),
  ]) {
    testWidgets('reader page-turn and font alignment: $name', (tester) async {
      await _prepare(tester);
      final capture = GlobalKey();
      await _mount(tester,
          size: size,
          scale: scale,
          display: ui.Display.liquid,
          dark: false,
          capture: capture,
          locale: locale);
      final l10n = L10n.of(tester.element(_toolbar));
      final turns = find.byType(ReaderDropdown<PageTurn>);
      final fonts = find.byType(ReaderDropdown<String>);
      expect(tester.widget<ReaderDropdown<PageTurn>>(turns).singleLineAnchor,
          compact);
      expect(tester.widget<ReaderDropdown<String>>(fonts).singleLineAnchor,
          compact);
      final turnText = find.descendant(
          of: turns,
          matching:
              find.text(Prefs().pageTurnStyle.getLabel(tester.element(turns))));
      final fontText =
          find.descendant(of: fonts, matching: find.text(_longFontName));
      final turnLabel = find.descendant(
          of: turns, matching: find.text(l10n.readingPagePageTurningMethod));
      final fontLabel =
          find.descendant(of: fonts, matching: find.text(l10n.font));
      Finder turnAnchor =
          find.descendant(of: turns, matching: find.byType(ui.AnxPress));
      Finder fontAnchor =
          find.descendant(of: fonts, matching: find.byType(ui.AnxPress));
      for (final value in [turnText, fontText]) {
        expect(tester.widget<Text>(value).maxLines, compact ? 1 : 2);
        expect(tester.widget<Text>(value).overflow, TextOverflow.ellipsis);
      }
      for (final label in [turnLabel, fontLabel]) {
        expect(tester.widget<Text>(label).maxLines, compact ? 1 : null);
      }
      final turnRect = tester.getRect(turnAnchor);
      final fontRect = tester.getRect(fontAnchor);
      expect(tester.widget<ui.AnxPress>(fontAnchor).label,
          contains(_longFontName));
      expect(turnRect.height, greaterThanOrEqualTo(48));
      expect(fontRect.height, greaterThanOrEqualTo(48));
      if (compact) {
        expect(turnRect.top, closeTo(fontRect.top, .01));
        expect(turnRect.bottom, closeTo(fontRect.bottom, .01));
        expect(tester.getSize(turns).height,
            closeTo(tester.getSize(fonts).height, .01));
        expect(find.byTooltip('${l10n.font} · $_longFontName'), findsOneWidget);
        if (locale.languageCode == 'ar') {
          expect(Directionality.of(tester.element(fonts)), TextDirection.rtl);
          expect(turnRect.left, greaterThan(fontRect.right));
        } else {
          expect(turnRect.right, lessThan(fontRect.left));
        }
      } else {
        expect(turnRect.bottom, lessThan(fontRect.top));
        expect(turnRect.width, closeTo(fontRect.width, .01));
      }
      await tester.ensureVisible(fontAnchor);
      await tester.pumpAndSettle();
      expect(fontAnchor.hitTestable(), findsOneWidget);
      _assertToolbar(tester, size);
      await _capture(tester, capture, name);

      await tester.tap(fontAnchor);
      await tester.pumpAndSettle();
      final actions = [
        (l10n.downloadFonts, ui.AnxGlyph.download),
        (l10n.addNewFont, ui.AnxGlyph.add),
      ];
      for (final (label, glyph) in actions) {
        final action = find.byWidgetPredicate(
          (w) => w is ui.AnxPress && w.label == label,
        );
        expect(action, findsOneWidget);
        expect(
            find.ancestor(of: action, matching: find.byType(ui.AnxChoiceRow)),
            findsNothing);
        final press = tester.widget<ui.AnxPress>(action);
        expect(press.selected, isNull);
        expect(press.toggled, isNull);
        final icons =
            find.descendant(of: action, matching: find.byType(ui.AnxLineIcon));
        expect(icons, findsOneWidget);
        expect(tester.widget<ui.AnxLineIcon>(icons).glyph, glyph);
        expect(tester.getRect(action).height, greaterThanOrEqualTo(44));
      }
      expect(find.byType(ui.AnxChoiceRow), findsNWidgets(3));
      final semanticsHandle = tester.ensureSemantics();
      try {
        for (final (label, _) in actions) {
          final press = find
              .byWidgetPredicate((w) => w is ui.AnxPress && w.label == label);
          await tester.ensureVisible(press);
          await tester.pumpAndSettle();
          final data = tester.getSemantics(press).getSemanticsData();
          expect(data.flagsCollection.isButton, isTrue);
          expect(data.flagsCollection.isChecked, dart_ui.CheckedState.none);
          expect(data.flagsCollection.isSelected, dart_ui.Tristate.none);
          expect(data.flagsCollection.isInMutuallyExclusiveGroup, isFalse);
        }
      } finally {
        semanticsHandle.dispose();
      }
      final selectedOption = find.descendant(
          of: find.byType(ui.AnxChoiceRow), matching: find.text(_longFontName));
      expect(selectedOption, findsOneWidget);
      expect(tester.widget<Text>(selectedOption).maxLines, isNull);
      expect(tester.widget<Text>(selectedOption).overflow,
          isNot(TextOverflow.ellipsis));
      await tester.ensureVisible(selectedOption);
      await tester.pumpAndSettle();
      await _capture(tester, capture, '$name-menu');
      final followBookOption = find.descendant(
          of: find.byType(ui.AnxChoiceRow),
          matching: find.text(l10n.followBook));
      await tester.ensureVisible(followBookOption);
      await tester.pumpAndSettle();
      await tester.tap(followBookOption);
      await tester.pumpAndSettle();
      expect(Prefs().font.litePath, 'book');
      await tester.ensureVisible(fontAnchor);
      await tester.pumpAndSettle();
      await tester.tap(fontAnchor);
      await tester.pumpAndSettle();
      await tester.ensureVisible(selectedOption);
      await tester.pumpAndSettle();
      await tester.tap(selectedOption);
      await tester.pumpAndSettle();
      expect(Prefs().font.litePath, 'long-font.otf');
      _assertToolbar(tester, size);

      await tester.ensureVisible(turnAnchor);
      await tester.pumpAndSettle();
      await tester.tap(turnAnchor);
      await tester.pumpAndSettle();
      final coverOption = find.descendant(
          of: find.byType(ui.AnxChoiceRow),
          matching: find.text(l10n.pageCover));
      await tester.ensureVisible(coverOption);
      await tester.tap(coverOption);
      await tester.pumpAndSettle();
      expect(Prefs().pageTurnStyle, PageTurn.cover);
      _assertToolbar(tester, size);
      final background =
          find.widgetWithText(OutlinedButton, l10n.readingPageStyleBackground);
      await tester.ensureVisible(background);
      await tester.pumpAndSettle();
      expect(background.hitTestable(), findsOneWidget);
      _assertToolbar(tester, size);
    });
  }

  for (final download in [true, false]) {
    testWidgets('font menu action ${download ? "downloads" : "imports"}',
        (tester) async {
      await _prepare(tester);
      final picker = _CancelFontPicker();
      FilePicker.platform = picker;
      final capture = GlobalKey();
      await _mount(tester,
          size: const Size(390, 844),
          scale: 1,
          display: ui.Display.liquid,
          dark: false,
          capture: capture);
      final l10n = L10n.of(tester.element(_toolbar));
      final fonts = find.byType(ReaderDropdown<String>);
      final fontAnchor =
          find.descendant(of: fonts, matching: find.byType(ui.AnxPress));
      await tester.ensureVisible(fontAnchor);
      await tester.tap(fontAnchor);
      await tester.pumpAndSettle();
      final label = download ? l10n.downloadFonts : l10n.addNewFont;
      final action =
          find.byWidgetPredicate((w) => w is ui.AnxPress && w.label == label);
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await _capture(tester, capture, 'font-menu-actions');
      if (download) {
        await tester.tap(action);
      } else {
        // An action worked with pointer activation above; verify the same
        // route via the focused button's keyboard activation.
        final focusable = find.descendant(
            of: action, matching: find.byType(FocusableActionDetector));
        expect(focusable, findsOneWidget);
        final focusNode = Focus.of(tester
            .element(find.descendant(of: action, matching: find.text(label))));
        focusNode.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      }
      await tester.pumpAndSettle();
      expect(find.byType(ui.AnxChoiceRow), findsNothing);
      expect(Prefs().font.litePath, 'long-font.otf');
      expect(_toolbar, findsNothing);
      expect(picker.calls, download ? 0 : 1);
      if (download) {
        expect(find.byType(FontsSettingPage), findsOneWidget);
        expect(find.text('Synthetic Font Catalog Entry'), findsOneWidget);
      } else {
        expect(find.byType(FontsSettingPage), findsNothing);
      }
      expect(getFontDir().listSync().length, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'progress, notes, theme edit and active narration use the same bounded controls',
      (tester) async {
    await _prepare(tester);
    const size = Size(320, 420);
    final channel = const MethodChannel('com.ryanheise.audio_session');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      TtsHandler().ttsStateNotifier.value = TtsStateEnum.stopped;
    });
    TtsHandler().ttsStateNotifier.value = TtsStateEnum.playing;
    await _mount(tester,
        size: size,
        scale: 1.8,
        display: ui.Display.soft,
        dark: false,
        capture: GlobalKey());
    final l10n = L10n.of(tester.element(_toolbar));
    final fixed = tester.getRect(_toolbar);
    for (final (label, type) in [
      (l10n.readingPageReadingInfoBookProgress, ProgressWidget),
      (l10n.navBarNotes, ReadingNotes),
      (l10n.ttsNarrator, TtsWidget),
      (l10n.readingPageStyle, StyleWidget),
    ]) {
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
      expect(find.byType(type), findsOneWidget);
      _assertToolbar(tester, size);
      expect(tester.getRect(_toolbar), fixed);
    }
    final theme = find.text('A').first;
    await tester.ensureVisible(theme);
    await tester.pumpAndSettle();
    await tester.longPress(theme);
    await tester.pumpAndSettle();
    expect(find.byType(ThemeChangeWidget), findsOneWidget);
    _assertToolbar(tester, size);
    expect(tester.getRect(_toolbar), fixed);
  });
}
