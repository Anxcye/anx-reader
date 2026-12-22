import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_notes_state.dart';
import 'package:anx_reader/models/font_model.dart';
import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/page/book_player/epub_player.dart';
import 'package:anx_reader/page/book_player/image_viewer.dart';
import 'package:anx_reader/providers/book_notes.dart';
import 'package:anx_reader/providers/book_toc.dart';
import 'package:anx_reader/providers/font_list.dart';
import 'package:anx_reader/utils/color_scheme.dart';
import 'package:anx_reader/widgets/book_share/excerpt_share_bottom_sheet.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:anx_reader/widgets/reading_page/progress_widget.dart';
import 'package:anx_reader/widgets/reading_page/reading_catalog_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_view/photo_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _onePxPngDataUri =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=';

Book _sampleBook() => Book(
      id: 77,
      title: '系统之美',
      coverPath: '',
      filePath: 'systems.epub',
      lastReadPosition: '',
      readingPercentage: 0.42,
      author: '德内拉·梅多斯',
      isDeleted: false,
      rating: 5,
      createTime: DateTime(2026),
      updateTime: DateTime(2026),
    );

class _FakeBookToc extends BookToc {
  @override
  List<TocItem> build() => [
        TocItem(
          id: '1',
          href: 'ch1.xhtml',
          label: '第一章 系统基础',
          level: 0,
          startPage: 1,
          startPercentage: 0.1,
          subitems: const [],
        ),
      ];
}

class _FakeBookNotesController extends BookNotesController {
  @override
  Future<BookNotesState> build(Book book) async => BookNotesState(
        book: book,
        allNotes: const [],
        visibleNotes: const [],
        selectedNoteIds: const {},
        showBookmarks: true,
        enabledTypeColors: const {},
        viewSortMode: const NotesSortMode(
          field: NotesSortField.createdTime,
          direction: SortDirection.desc,
        ),
        exportSortMode: const NotesSortMode(
          field: NotesSortField.createdTime,
          direction: SortDirection.desc,
        ),
      );
}

class _FakeFontList extends FontList {
  @override
  Future<List<FontModel>> build() async => [
        FontModel(label: 'System', name: 'system', path: ''),
      ];
}

Widget _wrapTestApp(
  Widget child, {
  List<Override> overrides = const [],
}) =>
    ProviderScope(
      overrides: overrides,
      child: Builder(
        builder: (context) => MaterialApp(
          navigatorKey: navigatorKey,
          locale: const Locale('zh', 'CN'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          theme: colorSchema(Prefs(), context, Brightness.light),
          home: child,
        ),
      ),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    await L10n.delegate.load(const Locale('zh', 'CN'));
  });

  testWidgets(
      'ProgressWidget reveals undo-jump pill after scrubbing and restores origin',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey<EpubPlayerState>();

    await tester.pumpWidget(
      _wrapTestApp(
        Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ProgressWidget(
              epubPlayerKey: key,
              showOrHideAppBarAndBottomBar: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('progress-undo-jump-btn')),
      findsNothing,
    );

    // Scrub slider toward ~70%
    await tester.drag(find.byType(Slider), const Offset(160, 0));
    await tester.pump(const Duration(milliseconds: 400));

    final undoBtn = find.byKey(const ValueKey('progress-undo-jump-btn'));
    expect(undoBtn, findsOneWidget);
    expect(find.textContaining('0.0%'), findsWidgets);

    await tester.tap(undoBtn);
    await tester.pump(const Duration(milliseconds: 400));

    expect(undoBtn, findsNothing);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 0.0);
  });

  testWidgets(
      'showReadingCatalogSheet opens via ProgressiveSheet half->full and closes cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final book = _sampleBook();
    final key = GlobalKey<EpubPlayerState>();
    late BuildContext hostContext;

    await tester.pumpWidget(
      _wrapTestApp(
        Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
        overrides: [
          bookTocProvider.overrideWith(_FakeBookToc.new),
          bookNotesControllerProvider(book).overrideWith(
            () => _FakeBookNotesController(),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    var closed = false;
    showReadingCatalogSheet(
      context: hostContext,
      book: book,
      epubPlayerKey: key,
      hideAppBarAndBottomBar: (_) {},
      initialTab: ReadingCatalogTab.search,
    ).whenComplete(() => closed = true);
    await tester.pumpAndSettle();

    expect(find.byType(ProgressiveSheetHost), findsOneWidget);
    final grabber = find.byKey(const ValueKey('progressive-sheet-grabber'));
    expect(grabber, findsOneWidget);

    final halfSheetTop =
        tester.getTopLeft(find.byType(ReadingCatalogSheet)).dy;
    expect(halfSheetTop, greaterThan(844 * 0.35));

    await tester.fling(grabber, const Offset(0, -300), 1000);
    await tester.pumpAndSettle();

    final fullSheetTop =
        tester.getTopLeft(find.byType(ReadingCatalogSheet)).dy;
    expect(fullSheetTop, lessThan(120));

    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(find.byType(ReadingCatalogSheet), findsNothing);
  });

  testWidgets(
      'showExcerptShareBottomSheet opens cleanly at Half 58% and Full 94% without overflow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BuildContext hostContext;

    await tester.pumpWidget(
      _wrapTestApp(
        Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
        overrides: [
          fontListProvider.overrideWith(_FakeFontList.new),
        ],
      ),
    );
    await tester.pumpAndSettle();

    showExcerptShareBottomSheet(
      context: hostContext,
      bookTitle: '系统之美',
      author: '德内拉·梅多斯',
      excerpt: '系统中的反馈回路决定了其长期行为模式。',
      chapter: '第一章',
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ProgressiveSheetHost), findsOneWidget);
    final halfTop =
        tester.getTopLeft(find.byType(ExcerptShareBottomSheet)).dy;
    expect(halfTop, greaterThan(844 * 0.35));

    await tester.fling(
      find.byKey(const ValueKey('progressive-sheet-grabber')),
      const Offset(0, -300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final fullTop =
        tester.getTopLeft(find.byType(ExcerptShareBottomSheet)).dy;
    expect(fullTop, lessThan(120));
  });

  testWidgets(
      'ImageViewer toggles chrome on tap in standard mode and adapts to E-INK',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapTestApp(
        const ImageViewer(
          image: _onePxPngDataUri,
          bookName: '系统之美',
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('image-viewer-chrome')), findsOneWidget);
    final darkPhotoView = tester.widget<PhotoView>(find.byType(PhotoView));
    expect(
      (darkPhotoView.backgroundDecoration as BoxDecoration).color,
      Colors.black,
    );

    await tester.tap(find.byType(PhotoView));
    await tester.pump();
    expect(find.byKey(const ValueKey('image-viewer-chrome')), findsNothing);

    // E-INK mode: white paper canvas, black icons, chrome stays visible
    Prefs().eInkMode = true;
    await tester.pumpWidget(
      _wrapTestApp(
        const ImageViewer(
          image: _onePxPngDataUri,
          bookName: '系统之美',
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }

    expect(tester.takeException(), isNull);

    final einkPhotoView = tester.widget<PhotoView>(find.byType(PhotoView));
    expect((einkPhotoView.backgroundDecoration as BoxDecoration).color, Colors.white);
    expect(find.byKey(const ValueKey('image-viewer-chrome')), findsOneWidget);
    final closeIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const ValueKey('image-viewer-close-btn')),
        matching: find.byType(Icon),
      ),
    );
    expect(closeIcon.color, Colors.black);
  });

  testWidgets(
      'showReadingCatalogSheet supports explicit Half<->Full toggle and close in E-INK without drag',
      (tester) async {
    Prefs().eInkMode = true;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final book = _sampleBook();
    final key = GlobalKey<EpubPlayerState>();
    late BuildContext hostContext;

    await tester.pumpWidget(
      _wrapTestApp(
        Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
        overrides: [
          bookTocProvider.overrideWith(_FakeBookToc.new),
          bookNotesControllerProvider(book).overrideWith(
            () => _FakeBookNotesController(),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    var closed = false;
    showReadingCatalogSheet(
      context: hostContext,
      book: book,
      epubPlayerKey: key,
      hideAppBarAndBottomBar: (_) {},
      initialTab: ReadingCatalogTab.toc,
    ).whenComplete(() => closed = true);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('progressive-sheet-grabber')), findsNothing);
    final toggleBtn = find.byKey(const ValueKey('catalog-sheet-toggle-btn'));
    expect(toggleBtn, findsOneWidget);
    expect(tester.getSize(toggleBtn).height, greaterThanOrEqualTo(56));

    final halfTop = tester.getTopLeft(find.byType(ReadingCatalogSheet)).dy;
    expect(halfTop, greaterThan(844 * 0.35));

    // Half -> Full
    await tester.tap(toggleBtn);
    await tester.pumpAndSettle();
    final fullTop = tester.getTopLeft(find.byType(ReadingCatalogSheet)).dy;
    expect(fullTop, lessThan(120));

    // Full -> Half
    await tester.tap(toggleBtn);
    await tester.pumpAndSettle();
    final backHalfTop = tester.getTopLeft(find.byType(ReadingCatalogSheet)).dy;
    expect(backHalfTop, greaterThan(844 * 0.35));

    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets(
      'showExcerptShareBottomSheet exposes built-in E-INK toggle and close controls',
      (tester) async {
    Prefs().eInkMode = true;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BuildContext hostContext;

    await tester.pumpWidget(
      _wrapTestApp(
        Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
        overrides: [
          fontListProvider.overrideWith(_FakeFontList.new),
        ],
      ),
    );
    await tester.pumpAndSettle();

    var closed = false;
    showExcerptShareBottomSheet(
      context: hostContext,
      bookTitle: '系统之美',
      author: '德内拉·梅多斯',
      excerpt: '系统中的反馈回路决定了其长期行为模式。',
      chapter: '第一章',
    ).whenComplete(() => closed = true);
    await tester.pumpAndSettle();

    final toggleBtn = find.byKey(const ValueKey('progressive-sheet-toggle-btn'));
    final closeBtn = find.byKey(const ValueKey('progressive-sheet-close-btn'));
    expect(toggleBtn, findsOneWidget);
    expect(closeBtn, findsOneWidget);
    expect(tester.getSize(toggleBtn).height, greaterThanOrEqualTo(56));
    expect(tester.getSize(closeBtn).height, greaterThanOrEqualTo(56));

    final halfTop = tester.getTopLeft(find.byType(ExcerptShareBottomSheet)).dy;
    expect(halfTop, greaterThan(844 * 0.30));

    await tester.tap(toggleBtn);
    await tester.pumpAndSettle();
    final fullTop = tester.getTopLeft(find.byType(ExcerptShareBottomSheet)).dy;
    expect(fullTop, lessThan(160));
    expect(tester.takeException(), isNull);

    await tester.tap(closeBtn);
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(find.byType(ExcerptShareBottomSheet), findsNothing);
  });

  testWidgets(
      'ImageViewer caches MemoryImage identity across taps and closes cleanly on error',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapTestApp(
        const ImageViewer(
          image: _onePxPngDataUri,
          bookName: '系统之美',
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }

    final beforeProvider =
        tester.widget<PhotoView>(find.byType(PhotoView)).imageProvider;
    await tester.tap(find.byType(PhotoView));
    await tester.pump();
    final afterProvider =
        tester.widget<PhotoView>(find.byType(PhotoView)).imageProvider;
    expect(identical(beforeProvider, afterProvider), isTrue);

    // Invalid base64 renders Error text + usable close button
    await tester.pumpWidget(
      _wrapTestApp(
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ImageViewer(
                      image: 'invalid-data-uri',
                      bookName: '系统之美',
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Error'), findsOneWidget);
    final closeBtn = find.byKey(const ValueKey('image-viewer-close-btn'));
    expect(closeBtn, findsOneWidget);

    await tester.tap(closeBtn);
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
  });
}
