import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/current_reading_state.dart';
import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/providers/chapter_content_bridge.dart';
import 'package:anx_reader/providers/current_reading.dart';
import 'package:anx_reader/service/ai/tools/repository/chapter_content_repository.dart';
import 'package:anx_reader/service/book_content/book_content.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../book_test_fixtures.dart';

class _FakeCurrentReading extends CurrentReading {
  _FakeCurrentReading(this._initialState);

  final CurrentReadingState _initialState;

  @override
  CurrentReadingState build() => _initialState;
}

class _ThrowingEngine implements BookContentEngine {
  int readCurrentCalls = 0;
  int readByHrefCalls = 0;

  @override
  Future<String> readChapterPlainText(
    BookRef book,
    int spineIndex, {
    int? maxChars,
  }) async {
    readCurrentCalls++;
    throw const BookContentException('readChapterPlainText boom');
  }

  @override
  Future<String> readChapterByHref(
    BookRef book,
    String href, {
    int? maxChars,
  }) async {
    readByHrefCalls++;
    throw const BookContentException('readChapterByHref boom');
  }

  @override
  void clearCache() {}

  @override
  void evictBook(BookRef book) {}

  @override
  Future<int> getSpineCount(BookRef book) => throw UnimplementedError();

  @override
  Future<List<bool>> getSpineLinearity(BookRef book) =>
      throw UnimplementedError();

  @override
  Future<ChapterContent> readChapter(BookRef book, int spineIndex) =>
      throw UnimplementedError();

  @override
  Future<List<TtsSentenceUnit>> readChapterSentences(
    BookRef book,
    int spineIndex, {
    int maxSegmentLength = 400,
    bool skipLocalLinks = true,
  }) =>
      throw UnimplementedError();

  @override
  Future<ParsedBookMetadata> readMetadata(BookRef book) =>
      throw UnimplementedError();

  @override
  Future<List<TocItem>> readToc(BookRef book) => throw UnimplementedError();

  @override
  Stream<BookSearchProgress> search(
    BookRef book,
    String keyword, {
    SearchOptions options = const SearchOptions(),
  }) =>
      throw UnimplementedError();
}

Book _makeBook(int id, String relativePath) {
  final now = DateTime.utc(2026, 1, 1);
  return Book(
    id: id,
    title: 'Sample',
    coverPath: '',
    filePath: relativePath,
    lastReadPosition: '',
    readingPercentage: 0,
    author: 'Author',
    isDeleted: false,
    rating: 0,
    createTime: now,
    updateTime: now,
  );
}

Future<WidgetRef> _pumpWithState(
  WidgetTester tester, {
  required CurrentReadingState readingState,
  ChapterContentHandlers? bridgeHandlers,
}) async {
  late WidgetRef captured;
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        currentReadingProvider.overrideWith(
          () => _FakeCurrentReading(readingState),
        ),
        chapterContentBridgeProvider.overrideWith((ref) => bridgeHandlers),
      ],
      child: Consumer(
        builder: (context, ref, _) {
          captured = ref;
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return captured;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String previousDocumentPath;

  setUp(() async {
    previousDocumentPath = documentPath;
    tempDir = Directory.systemTemp.createTempSync('chapter_content_repo_test_');
    documentPath = tempDir.path;
    SharedPreferences.setMockInitialValues({'useNativeBookEngine': true});
    await Prefs().initPrefs();
  });

  tearDown(() {
    documentPath = previousDocumentPath;
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets('throws StateError when no active reading session exists',
      (tester) async {
    final ref = await _pumpWithState(
      tester,
      readingState: const CurrentReadingState(isReading: false),
    );
    const repo = ChapterContentRepository();

    await expectLater(repo.fetchCurrent(ref), throwsA(isA<StateError>()));
    await expectLater(
      repo.fetchByHref(ref, href: 'OEBPS/ch0.xhtml'),
      throwsA(isA<StateError>()),
    );
  });

  testWidgets('fetchCurrent uses pure-Dart readChapterPlainText via CFI',
      (tester) async {
    final longBody = List.filled(120, 'quantum physics').join(' ');
    createTestEpub(
      tempDir,
      fileName: 'current.epub',
      chapters: [
        ('Chapter 1', 'Intro text.'),
        ('Chapter 2', longBody),
      ],
    );
    final ref = await _pumpWithState(
      tester,
      readingState: CurrentReadingState(
        isReading: true,
        book: _makeBook(1, 'current.epub'),
        cfi: 'epubcfi(/6/4!/4/2/1:0)',
      ),
      bridgeHandlers: null,
    );

    final repo = ChapterContentRepository(
      bookContentEngine: DefaultBookContentEngine(useIsolate: false),
    );

    final full = await tester.runAsync(() => repo.fetchCurrent(ref));
    expect(full, contains('Chapter 2'));
    expect(full, contains('quantum physics'));

    // Values below _minLimit (500) clamp to 500.
    final clamped = await tester.runAsync(
      () => repo.fetchCurrent(ref, maxCharacters: 100),
    );
    expect(clamped!.length, 500);
  });

  testWidgets('fetchCurrent falls back to chapterHref when CFI is absent',
      (tester) async {
    createTestEpub(
      tempDir,
      fileName: 'href.epub',
      chapters: [
        ('Alpha', 'Alpha content body.'),
        ('Beta', 'Beta content body.'),
      ],
    );
    final ref = await _pumpWithState(
      tester,
      readingState: CurrentReadingState(
        isReading: true,
        book: _makeBook(2, 'href.epub'),
        chapterHref: 'OEBPS/ch1.xhtml',
      ),
    );

    final repo = ChapterContentRepository(
      bookContentEngine: DefaultBookContentEngine(useIsolate: false),
    );

    final content = await tester.runAsync(() => repo.fetchCurrent(ref));
    expect(content, contains('Beta content body.'));
  });

  testWidgets('fetchByHref works for EPUB, FB2, and MOBI without WebView bridge',
      (tester) async {
    createTestEpub(
      tempDir,
      fileName: 'b.epub',
      chapters: [('Ch 0', 'EPUB chapter zero text.')],
    );
    createTestFb2(
      tempDir,
      fileName: 'b.fb2',
      sections: [('Sec 0', 'FB2 section zero text.')],
    );
    createTestMobi(
      tempDir,
      fileName: 'b.mobi',
      chapterBody:
          '<html><body><h1>M0</h1><p>MOBI chapter zero text.</p></body></html>',
    );
    final engine = DefaultBookContentEngine(useIsolate: false);
    final repo = ChapterContentRepository(bookContentEngine: engine);

    final epubRef = await _pumpWithState(
      tester,
      readingState: CurrentReadingState(
        isReading: true,
        book: _makeBook(10, 'b.epub'),
      ),
    );
    expect(
      await tester.runAsync(
        () => repo.fetchByHref(epubRef, href: 'OEBPS/ch0.xhtml'),
      ),
      contains('EPUB chapter zero text.'),
    );

    final fb2Ref = await _pumpWithState(
      tester,
      readingState: CurrentReadingState(
        isReading: true,
        book: _makeBook(11, 'b.fb2'),
      ),
    );
    expect(
      await tester.runAsync(() => repo.fetchByHref(fb2Ref, href: '0')),
      contains('FB2 section zero text.'),
    );

    final mobiRef = await _pumpWithState(
      tester,
      readingState: CurrentReadingState(
        isReading: true,
        book: _makeBook(12, 'b.mobi'),
      ),
    );
    expect(
      await tester.runAsync(() => repo.fetchByHref(mobiRef, href: 'section:0')),
      contains('MOBI chapter zero text.'),
    );
  });

  testWidgets('fetchByHref falls back to bridge when native returns empty',
      (tester) async {
    createTestEpub(tempDir, fileName: 'empty_href.epub');
    var bridgeCalls = 0;
    final ref = await _pumpWithState(
      tester,
      readingState: CurrentReadingState(
        isReading: true,
        book: _makeBook(3, 'empty_href.epub'),
      ),
      bridgeHandlers: ChapterContentHandlers(
        fetchCurrentChapter: ({maxCharacters}) async => 'bridge-current',
        fetchChapterByHref: (href, {maxCharacters}) async {
          bridgeCalls++;
          return 'bridge-by-href:$href';
        },
      ),
    );

    final repo = ChapterContentRepository(
      bookContentEngine: DefaultBookContentEngine(useIsolate: false),
    );
    final content = await tester.runAsync(
      () => repo.fetchByHref(ref, href: 'missing.xhtml'),
    );
    expect(bridgeCalls, 1);
    expect(content, 'bridge-by-href:missing.xhtml');
  });

  testWidgets('falls back to legacy bridge for PDF, disabled flag, or errors',
      (tester) async {
    createTestPdf(tempDir, fileName: 'manual.pdf');
    createTestEpub(tempDir, fileName: 'error.epub');

    var bridgeCurrent = 0;
    var bridgeByHref = 0;
    final handlers = ChapterContentHandlers(
      fetchCurrentChapter: ({maxCharacters}) async {
        bridgeCurrent++;
        return 'legacy-current';
      },
      fetchChapterByHref: (href, {maxCharacters}) async {
        bridgeByHref++;
        return 'legacy-href:$href';
      },
    );

    // 1. PDF skips pure-Dart engine.
    final pdfEngine = _ThrowingEngine();
    final pdfRef = await _pumpWithState(
      tester,
      readingState: CurrentReadingState(
        isReading: true,
        book: _makeBook(20, 'manual.pdf'),
        cfi: 'epubcfi(/6/2!)',
      ),
      bridgeHandlers: handlers,
    );
    final pdfRepo = ChapterContentRepository(bookContentEngine: pdfEngine);
    expect(await pdfRepo.fetchCurrent(pdfRef), 'legacy-current');
    expect(await pdfRepo.fetchByHref(pdfRef, href: 'p1'), 'legacy-href:p1');
    expect(pdfEngine.readCurrentCalls, 0);
    expect(pdfEngine.readByHrefCalls, 0);

    // 2. Native engine throws -> falls back silently.
    final throwingEngine = _ThrowingEngine();
    final epubRef = await _pumpWithState(
      tester,
      readingState: CurrentReadingState(
        isReading: true,
        book: _makeBook(21, 'error.epub'),
        cfi: 'epubcfi(/6/2!)',
      ),
      bridgeHandlers: handlers,
    );
    final errRepo = ChapterContentRepository(bookContentEngine: throwingEngine);
    expect(await errRepo.fetchCurrent(epubRef), 'legacy-current');
    expect(
      await errRepo.fetchByHref(epubRef, href: 'OEBPS/ch0.xhtml'),
      'legacy-href:OEBPS/ch0.xhtml',
    );
    expect(throwingEngine.readCurrentCalls, 1);
    expect(throwingEngine.readByHrefCalls, 1);

    // 3. Explicit override off -> skips pure-Dart engine.
    final disabledEngine = _ThrowingEngine();
    final disabledRepo = ChapterContentRepository(
      bookContentEngine: disabledEngine,
      useNativeEngine: false,
    );
    expect(await disabledRepo.fetchCurrent(epubRef), 'legacy-current');
    expect(
      await disabledRepo.fetchByHref(epubRef, href: 'OEBPS/ch0.xhtml'),
      'legacy-href:OEBPS/ch0.xhtml',
    );
    expect(disabledEngine.readCurrentCalls, 0);
    expect(disabledEngine.readByHrefCalls, 0);

    expect(bridgeCurrent, 3);
    expect(bridgeByHref, 3);
  });

  testWidgets('fetchByHref rejects blank href with ArgumentError',
      (tester) async {
    final ref = await _pumpWithState(
      tester,
      readingState: const CurrentReadingState(isReading: true),
    );
    const repo = ChapterContentRepository();
    await expectLater(
      repo.fetchByHref(ref, href: '   '),
      throwsA(isA<ArgumentError>()),
    );
  });
}
