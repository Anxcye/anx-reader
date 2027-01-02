import 'dart:async';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/service/ai/tools/input/book_content_search_input.dart';
import 'package:anx_reader/service/ai/tools/repository/book_content_search_repository.dart';
import 'package:anx_reader/service/ai/tools/repository/books_repository.dart';
import 'package:anx_reader/service/book_content/book_content.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../book_test_fixtures.dart';

class _FakeBooksRepository extends BooksRepository {
  const _FakeBooksRepository(this.books);

  final Map<int, Book> books;

  @override
  Future<Map<int, Book>> fetchByIds(Iterable<int> ids) async {
    return {
      for (final id in ids)
        if (books.containsKey(id)) id: books[id]!,
    };
  }
}

class _FakeSearchEngine implements BookContentEngine {
  _FakeSearchEngine(this._searchHandler);

  final Stream<BookSearchProgress> Function(
    BookRef book,
    String keyword,
    SearchOptions options,
  ) _searchHandler;

  int searchCalls = 0;

  @override
  Stream<BookSearchProgress> search(
    BookRef book,
    String keyword, {
    SearchOptions options = const SearchOptions(),
  }) {
    searchCalls++;
    return _searchHandler(book, keyword, options);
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
  Future<String> readChapterByHref(BookRef book, String href, {int? maxChars}) =>
      throw UnimplementedError();

  @override
  Future<String> readChapterPlainText(BookRef book, int spineIndex,
          {int? maxChars}) =>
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
}

Book _makeBook(int id, String title, String relativePath) {
  final now = DateTime.utc(2026, 1, 1);
  return Book(
    id: id,
    title: title,
    coverPath: '',
    filePath: relativePath,
    lastReadPosition: '',
    readingPercentage: 0,
    author: 'Tester',
    isDeleted: false,
    rating: 0,
    createTime: now,
    updateTime: now,
  );
}

Future<WidgetRef> _pumpRef(WidgetTester tester) async {
  late WidgetRef captured;
  await tester.pumpWidget(
    ProviderScope(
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
    tempDir = Directory.systemTemp.createTempSync('book_search_repo_test_');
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

  testWidgets('unlocks Windows closed-book search for EPUB, FB2, and MOBI',
      (tester) async {
    final ref = await _pumpRef(tester);
    createTestEpub(
      tempDir,
      fileName: 'book.epub',
      chapters: [
        ('Ch 1', 'Quantum mechanics starts here. Another quantum idea.'),
        ('Ch 2', 'Nothing interesting.'),
        ('Ch 3', 'Final quantum reflection.'),
      ],
    );
    createTestFb2(tempDir, fileName: 'book.fb2');
    createTestMobi(tempDir, fileName: 'book.mobi');

    final repo = BookContentSearchRepository(
      ref: ref,
      booksRepository: _FakeBooksRepository({
        1: _makeBook(1, 'EPUB Book', 'book.epub'),
        2: _makeBook(2, 'FB2 Book', 'book.fb2'),
        3: _makeBook(3, 'MOBI Book', 'book.mobi'),
      }),
      isWindows: true,
    );

    final epubResult = await tester.runAsync(
      () => repo.search(
        const BookContentSearchInput(
          bookId: 1,
          keyword: 'quantum',
          maxResults: 5,
          maxSnippets: 2,
        ),
      ),
    );
    expect(epubResult!['bookId'], 1);
    expect(epubResult['bookTitle'], 'EPUB Book');
    expect(epubResult['keyword'], 'quantum');
    expect(epubResult['completed'], isTrue);
    final epubChapters = epubResult['results'] as List<dynamic>;
    expect(epubChapters.length, 2);
    final firstChapter = epubChapters.first as Map<String, dynamic>;
    expect(firstChapter['chapterTitle'], 'Ch 1');
    expect((firstChapter['chapterCfi'] as String), startsWith('epubcfi('));
    expect((firstChapter['matches'] as List).length, 2);

    final fb2Result = await tester.runAsync(
      () => repo.search(
        const BookContentSearchInput(bookId: 2, keyword: 'quantum'),
      ),
    );
    expect(fb2Result!['completed'], isTrue);
    expect((fb2Result['results'] as List).length, 2);

    final mobiResult = await tester.runAsync(
      () => repo.search(
        const BookContentSearchInput(bookId: 3, keyword: 'quantum'),
      ),
    );
    expect(mobiResult!['completed'], isTrue);
    expect((mobiResult['results'] as List).length, 1);
  });

  testWidgets('enforces maxResults, maxSnippets, and maxCharacters limits',
      (tester) async {
    final ref = await _pumpRef(tester);
    createTestEpub(tempDir, fileName: 'limits.epub');
    var cancelled = false;

    final fakeEngine = _FakeSearchEngine((book, keyword, options) {
      expect(options.maxResults, 2);
      expect(options.maxSnippetsPerChapter, 1);
      expect(options.maxCharactersPerSnippet, 100);

      late final StreamController<BookSearchProgress> controller;
      controller = StreamController<BookSearchProgress>(
        onListen: () {
          for (var i = 0; i < 4; i++) {
            controller.add(
              BookSearchProgress(
                progress: (i + 1) / 4,
                completed: i == 3,
                totalMatches: (i + 1) * 2,
                chapterResult: BookSearchChapterResult(
                  spineIndex: i,
                  chapterTitle: 'Chapter $i',
                  chapterCfi: 'epubcfi(/6/${(i + 1) * 2}!)',
                  matches: [
                    BookSearchMatch(
                      spineIndex: i,
                      chapterTitle: 'Chapter $i',
                      cfi: 'epubcfi(/6/${(i + 1) * 2}!/4/2)',
                      pre: 'a' * 150,
                      match: 'quantum',
                      post: 'b' * 150,
                      charOffset: 0,
                    ),
                    BookSearchMatch(
                      spineIndex: i,
                      chapterTitle: 'Chapter $i',
                      cfi: 'epubcfi(/6/${(i + 1) * 2}!/4/4)',
                      pre: 'extra',
                      match: 'quantum',
                      post: 'extra',
                      charOffset: 20,
                    ),
                  ],
                ),
              ),
            );
          }
        },
        onCancel: () {
          cancelled = true;
        },
      );
      return controller.stream;
    });

    final repo = BookContentSearchRepository(
      ref: ref,
      booksRepository: _FakeBooksRepository({
        1: _makeBook(1, 'Limits Book', 'limits.epub'),
      }),
      bookContentEngine: fakeEngine,
      isWindows: true,
    );

    final result = await tester.runAsync(
      () => repo.search(
        const BookContentSearchInput(
          bookId: 1,
          keyword: 'quantum',
          maxResults: 2,
          maxSnippets: 1,
          maxCharacters: 100,
        ),
      ),
    );

    expect(cancelled, isTrue);
    expect(result!['completed'], isTrue);
    final chapters = result['results'] as List<dynamic>;
    expect(chapters.length, 2);
    final matches = (chapters.first as Map<String, dynamic>)['matches'] as List;
    expect(matches.length, 1);
    final m0 = matches.first as Map<String, dynamic>;
    expect((m0['pre'] as String).length, 100);
    expect((m0['post'] as String).length, 100);
  });

  testWidgets('returns partial results and cancels stream on search timeout',
      (tester) async {
    final ref = await _pumpRef(tester);
    createTestEpub(tempDir, fileName: 'slow.epub');
    var cancelled = false;

    final fakeEngine = _FakeSearchEngine((book, keyword, options) {
      final controller = StreamController<BookSearchProgress>(
        onCancel: () {
          cancelled = true;
        },
      );
      controller.add(
        const BookSearchProgress(
          progress: 0.25,
          completed: false,
          totalMatches: 1,
          chapterResult: BookSearchChapterResult(
            spineIndex: 0,
            chapterTitle: 'First Hit',
            chapterCfi: 'epubcfi(/6/2!)',
            matches: [
              BookSearchMatch(
                spineIndex: 0,
                chapterTitle: 'First Hit',
                cfi: 'epubcfi(/6/2!/4/2)',
                pre: 'before',
                match: 'quantum',
                post: 'after',
                charOffset: 10,
              ),
            ],
          ),
        ),
      );
      return controller.stream;
    });

    final repo = BookContentSearchRepository(
      ref: ref,
      booksRepository: _FakeBooksRepository({
        1: _makeBook(1, 'Slow Book', 'slow.epub'),
      }),
      bookContentEngine: fakeEngine,
      searchTimeout: const Duration(milliseconds: 50),
      isWindows: true,
    );

    final result = await tester.runAsync(
      () => repo.search(
        const BookContentSearchInput(bookId: 1, keyword: 'quantum'),
      ),
    );

    expect(cancelled, isTrue);
    expect(result!['completed'], isFalse);
    expect((result['results'] as List).length, 1);
  });

  testWidgets('routes PDF to legacy fallback and keeps Windows StateError',
      (tester) async {
    final ref = await _pumpRef(tester);
    createTestPdf(tempDir, fileName: 'doc.pdf');
    final fakeEngine = _FakeSearchEngine(
      (_, __, ___) => Stream.error(StateError('should not be called')),
    );

    final repoNoOverride = BookContentSearchRepository(
      ref: ref,
      booksRepository: _FakeBooksRepository({
        7: _makeBook(7, 'PDF Book', 'doc.pdf'),
      }),
      bookContentEngine: fakeEngine,
      isWindows: true,
    );
    await expectLater(
      repoNoOverride.search(
        const BookContentSearchInput(bookId: 7, keyword: 'quantum'),
      ),
      throwsA(isA<StateError>()),
    );
    expect(fakeEngine.searchCalls, 0);

    var fallbackCalls = 0;
    final repoWithFallback = BookContentSearchRepository(
      ref: ref,
      booksRepository: _FakeBooksRepository({
        7: _makeBook(7, 'PDF Book', 'doc.pdf'),
      }),
      bookContentEngine: fakeEngine,
      isWindows: false,
      legacySearchRunner: (book, input) async {
        fallbackCalls++;
        return {
          'bookId': book.id,
          'bookTitle': book.title,
          'keyword': input.keyword,
          'results': const [],
          'searchDurationMs': 1,
          'completed': true,
        };
      },
    );
    final res = await repoWithFallback.search(
      const BookContentSearchInput(bookId: 7, keyword: 'quantum'),
    );
    expect(fallbackCalls, 1);
    expect(fakeEngine.searchCalls, 0);
    expect(res['completed'], isTrue);
  });

  testWidgets('falls back to legacy path when native search fails or is off',
      (tester) async {
    final ref = await _pumpRef(tester);
    createTestEpub(tempDir, fileName: 'broken.epub');
    var fallbackCalls = 0;

    final repoThrowing = BookContentSearchRepository(
      ref: ref,
      booksRepository: _FakeBooksRepository({
        1: _makeBook(1, 'Broken EPUB', 'broken.epub'),
      }),
      bookContentEngine: _FakeSearchEngine(
        (_, __, ___) => Stream.error(
          const BookContentException('corrupt epub'),
        ),
      ),
      legacySearchRunner: (book, input) async {
        fallbackCalls++;
        return {
          'bookId': book.id,
          'bookTitle': book.title,
          'keyword': input.keyword,
          'results': const [],
          'searchDurationMs': 2,
          'completed': true,
        };
      },
    );
    final res1 = await tester.runAsync(
      () => repoThrowing.search(
        const BookContentSearchInput(bookId: 1, keyword: 'quantum'),
      ),
    );
    expect(fallbackCalls, 1);
    expect(res1!['completed'], isTrue);

    final neverUsedEngine = _FakeSearchEngine(
      (_, __, ___) => throw StateError('native engine should be disabled'),
    );
    final repoDisabled = BookContentSearchRepository(
      ref: ref,
      booksRepository: _FakeBooksRepository({
        1: _makeBook(1, 'Broken EPUB', 'broken.epub'),
      }),
      bookContentEngine: neverUsedEngine,
      useNativeEngine: false,
      legacySearchRunner: (book, input) async {
        fallbackCalls++;
        return {
          'bookId': book.id,
          'bookTitle': book.title,
          'keyword': input.keyword,
          'results': const [],
          'searchDurationMs': 3,
          'completed': true,
        };
      },
    );
    await tester.runAsync(
      () => repoDisabled.search(
        const BookContentSearchInput(bookId: 1, keyword: 'quantum'),
      ),
    );
    expect(neverUsedEngine.searchCalls, 0);
    expect(fallbackCalls, 2);
  });

  testWidgets('throws ArgumentError on empty keyword', (tester) async {
    final ref = await _pumpRef(tester);
    final repo = BookContentSearchRepository(
      ref: ref,
      booksRepository: const _FakeBooksRepository({}),
      isWindows: true,
    );
    await expectLater(
      repo.search(const BookContentSearchInput(bookId: 1, keyword: '   ')),
      throwsA(isA<ArgumentError>()),
    );
  });
}
