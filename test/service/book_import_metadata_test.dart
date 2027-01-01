import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/service/book.dart';
import 'package:anx_reader/service/book_content/book_content.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'book_test_fixtures.dart';

class _SavedBookCall {
  _SavedBookCall({
    required this.filePath,
    required this.title,
    required this.author,
    required this.description,
    required this.md5,
    required this.cover,
    this.provideBook,
  });

  final String filePath;
  final String title;
  final String author;
  final String description;
  final String? md5;
  final String cover;
  final Book? provideBook;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('book_import_metadata_test_');
    SharedPreferences.setMockInitialValues({'useNativeBookEngine': true});
    await Prefs().initPrefs();
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('detectSupportedNativeBookFormat excludes PDF even with ZIP magic', () {
    final epub = createTestEpub(tempDir, fileName: 'a.epub');
    final disguisedPdf = createTestEpub(tempDir, fileName: 'fake.pdf');
    final realPdf = createTestPdf(tempDir, fileName: 'real.PDF');
    final fb2 = createTestFb2(tempDir, fileName: 'b.fb2');
    final mobi = createTestMobi(tempDir, fileName: 'c.mobi');

    expect(detectSupportedNativeBookFormat(epub.path), BookFormat.epub);
    expect(detectSupportedNativeBookFormat(fb2.path), BookFormat.fb2);
    expect(detectSupportedNativeBookFormat(mobi.path), BookFormat.mobi);
    expect(detectSupportedNativeBookFormat(disguisedPdf.path), isNull);
    expect(detectSupportedNativeBookFormat(realPdf.path), isNull);
    expect(isPdfFilePath(realPdf.path), isTrue);
  });

  test('extracts EPUB metadata and cover via pure-Dart engine without WebView',
      () async {
    final epub = createTestEpub(
      tempDir,
      title: 'Analytical Notes',
      author: 'Ada Lovelace',
      description: 'First algorithm notes.',
      coverBytes: kTestPngBytes,
    );
    var webViewCalls = 0;
    _SavedBookCall? saved;

    await getBookMetadata(
      epub,
      md5: 'epub-md5',
      contentEngine: DefaultBookContentEngine(useIsolate: false),
      webViewExtractor: (file) async {
        webViewCalls++;
        throw StateError('WebView should not be called for EPUB');
      },
      bookSaver: (
        file,
        title,
        author,
        description,
        md5,
        cover, {
        provideBook,
      }) async {
        saved = _SavedBookCall(
          filePath: file.path,
          title: title,
          author: author,
          description: description,
          md5: md5,
          cover: cover,
          provideBook: provideBook,
        );
      },
    );

    expect(webViewCalls, 0);
    expect(saved, isNotNull);
    expect(saved!.title, 'Analytical Notes');
    expect(saved!.author, 'Ada Lovelace');
    expect(saved!.description, 'First algorithm notes.');
    expect(saved!.md5, 'epub-md5');
    expect(saved!.cover, 'data:image/png;base64,${base64Encode(kTestPngBytes)}');
  });

  test('extracts FB2 metadata and cover via pure-Dart engine without WebView',
      () async {
    final fb2 = createTestFb2(
      tempDir,
      title: 'Star Journey',
      firstName: 'Ivan',
      lastName: 'Petrov',
      description: 'Orbit chronicles.',
      coverBytes: kTestPngBytes,
    );
    var webViewCalls = 0;
    _SavedBookCall? saved;

    await getBookMetadata(
      fb2,
      contentEngine: DefaultBookContentEngine(useIsolate: false),
      webViewExtractor: (_) async {
        webViewCalls++;
        throw StateError('WebView should not be called for FB2');
      },
      bookSaver: (
        file,
        title,
        author,
        description,
        md5,
        cover, {
        provideBook,
      }) async {
        saved = _SavedBookCall(
          filePath: file.path,
          title: title,
          author: author,
          description: description,
          md5: md5,
          cover: cover,
        );
      },
    );

    expect(webViewCalls, 0);
    expect(saved, isNotNull);
    expect(saved!.title, 'Star Journey');
    expect(saved!.author, 'Ivan Petrov');
    expect(saved!.description, contains('Orbit chronicles.'));
    expect(saved!.cover, 'data:image/png;base64,${base64Encode(kTestPngBytes)}');
  });

  test('extracts MOBI metadata and cover via pure-Dart engine without WebView',
      () async {
    final mobi = createTestMobi(
      tempDir,
      title: 'MOBI6 Guide',
      author: 'Arthur Dent',
      description: 'Mostly harmless.',
      coverBytes: kTestJpegBytes,
    );
    var webViewCalls = 0;
    _SavedBookCall? saved;

    await getBookMetadata(
      mobi,
      contentEngine: DefaultBookContentEngine(useIsolate: false),
      webViewExtractor: (_) async {
        webViewCalls++;
        throw StateError('WebView should not be called for MOBI');
      },
      bookSaver: (
        file,
        title,
        author,
        description,
        md5,
        cover, {
        provideBook,
      }) async {
        saved = _SavedBookCall(
          filePath: file.path,
          title: title,
          author: author,
          description: description,
          md5: md5,
          cover: cover,
        );
      },
    );

    expect(webViewCalls, 0);
    expect(saved, isNotNull);
    expect(saved!.title, 'MOBI6 Guide');
    expect(saved!.author, 'Arthur Dent');
    expect(saved!.description, 'Mostly harmless.');
    expect(
      saved!.cover,
      'data:image/jpeg;base64,${base64Encode(kTestJpegBytes)}',
    );
  });

  test('routes PDF strictly to isolated WebView channel', () async {
    final pdf = createTestPdf(tempDir, fileName: 'report.pdf');
    var webViewCalls = 0;
    _SavedBookCall? saved;

    await getBookMetadata(
      pdf,
      contentEngine: _ThrowingBookContentEngine(),
      webViewExtractor: (file) async {
        webViewCalls++;
        expect(file.path, pdf.path);
        return const ExtractedBookMetadata(
          title: 'Annual Report',
          author: 'Finance Team',
          description: 'PDF summary',
          cover: 'data:image/png;base64,AAAA',
        );
      },
      bookSaver: (
        file,
        title,
        author,
        description,
        md5,
        cover, {
        provideBook,
      }) async {
        saved = _SavedBookCall(
          filePath: file.path,
          title: title,
          author: author,
          description: description,
          md5: md5,
          cover: cover,
        );
      },
    );

    expect(webViewCalls, 1);
    expect(saved!.title, 'Annual Report');
    expect(saved!.author, 'Finance Team');
    expect(saved!.cover, 'data:image/png;base64,AAAA');
  });

  test('uses WebView channel when useNativeEngine is explicitly false',
      () async {
    final epub = createTestEpub(tempDir, fileName: 'legacy.epub');
    var webViewCalls = 0;

    await getBookMetadata(
      epub,
      useNativeEngine: false,
      contentEngine: _ThrowingBookContentEngine(),
      webViewExtractor: (_) async {
        webViewCalls++;
        return const ExtractedBookMetadata(
          title: 'Legacy Title',
          author: 'Legacy Author',
          description: '',
          cover: '',
        );
      },
      bookSaver: (_, __, ___, ____, _____, ______, {provideBook}) async {},
    );

    expect(webViewCalls, 1);
  });

  test('silently falls back to isolated WebView when pure-Dart parsing fails',
      () async {
    final brokenEpub = File('${tempDir.path}/corrupt.epub')
      ..writeAsBytesSync([0x01, 0x02, 0x03, 0x04]);
    var webViewCalls = 0;
    _SavedBookCall? saved;

    await getBookMetadata(
      brokenEpub,
      contentEngine: DefaultBookContentEngine(useIsolate: false),
      webViewExtractor: (file) async {
        webViewCalls++;
        expect(file.path, brokenEpub.path);
        return const ExtractedBookMetadata(
          title: 'Recovered Title',
          author: 'Recovered Author',
          description: 'From fallback',
          cover: '',
        );
      },
      bookSaver: (
        file,
        title,
        author,
        description,
        md5,
        cover, {
        provideBook,
      }) async {
        saved = _SavedBookCall(
          filePath: file.path,
          title: title,
          author: author,
          description: description,
          md5: md5,
          cover: cover,
        );
      },
    );

    expect(webViewCalls, 1);
    expect(saved!.title, 'Recovered Title');
    expect(saved!.author, 'Recovered Author');
    expect(saved!.description, 'From fallback');
  });

  test('serializes concurrent WebView imports without race and survives errors',
      () async {
    final pdf1 = createTestPdf(tempDir, fileName: 'one.pdf');
    final pdf2 = createTestPdf(tempDir, fileName: 'two.pdf');
    final pdf3 = createTestPdf(tempDir, fileName: 'three.pdf');

    var inFlight = 0;
    var maxInFlight = 0;
    final order = <String>[];
    final savedByPath = <String, _SavedBookCall>{};
    final gate = Completer<void>();

    final futures = <Future<void>>[
      getBookMetadata(
        pdf1,
        webViewExtractor: (file) async {
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          order.add('start:one');
          try {
            await gate.future;
            throw Exception('Simulated WebView error');
          } finally {
            order.add('end:one');
            inFlight--;
          }
        },
        bookSaver: (file, title, author, desc, md5, cover, {provideBook}) async {
          savedByPath[file.path] = _SavedBookCall(
            filePath: file.path,
            title: title,
            author: author,
            description: desc,
            md5: md5,
            cover: cover,
          );
        },
      ),
      getBookMetadata(
        pdf2,
        webViewExtractor: (file) async {
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          order.add('start:two');
          await Future<void>.delayed(const Duration(milliseconds: 20));
          order.add('end:two');
          inFlight--;
          return const ExtractedBookMetadata(
            title: 'PDF Two',
            author: 'Author Two',
            description: '',
            cover: '',
          );
        },
        bookSaver: (file, title, author, desc, md5, cover, {provideBook}) async {
          savedByPath[file.path] = _SavedBookCall(
            filePath: file.path,
            title: title,
            author: author,
            description: desc,
            md5: md5,
            cover: cover,
          );
        },
      ),
      getBookMetadata(
        pdf3,
        webViewExtractor: (file) async {
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          order.add('start:three');
          await Future<void>.delayed(const Duration(milliseconds: 10));
          order.add('end:three');
          inFlight--;
          return const ExtractedBookMetadata(
            title: 'PDF Three',
            author: 'Author Three',
            description: '',
            cover: '',
          );
        },
        bookSaver: (file, title, author, desc, md5, cover, {provideBook}) async {
          savedByPath[file.path] = _SavedBookCall(
            filePath: file.path,
            title: title,
            author: author,
            description: desc,
            md5: md5,
            cover: cover,
          );
        },
      ),
    ];

    final pdf1Expectation = expectLater(futures[0], throwsException);
    await Future<void>.delayed(const Duration(milliseconds: 15));
    // While pdf1 is still blocked, pdf2 and pdf3 must not have started.
    expect(order, ['start:one']);

    gate.complete();
    await pdf1Expectation;
    await Future.wait([futures[1], futures[2]]);

    expect(maxInFlight, 1);
    expect(order, [
      'start:one',
      'end:one',
      'start:two',
      'end:two',
      'start:three',
      'end:three',
    ]);
    expect(savedByPath.containsKey(pdf1.path), isFalse);
    expect(savedByPath[pdf2.path]!.title, 'PDF Two');
    expect(savedByPath[pdf3.path]!.title, 'PDF Three');
  });

  test('concurrent mixed pure-Dart and PDF imports preserve each book metadata',
      () async {
    final epub = createTestEpub(
      tempDir,
      fileName: 'mix.epub',
      title: 'Mix EPUB',
      author: 'EPUB Author',
    );
    final fb2 = createTestFb2(
      tempDir,
      fileName: 'mix.fb2',
      title: 'Mix FB2',
      firstName: 'FB2',
      lastName: 'Author',
    );
    final pdf = createTestPdf(tempDir, fileName: 'mix.pdf');
    final saved = <String, _SavedBookCall>{};
    final engine = DefaultBookContentEngine(useIsolate: false);

    Future<void> saver(
      File file,
      String title,
      String author,
      String description,
      String? md5,
      String cover, {
      Book? provideBook,
    }) async {
      saved[file.path] = _SavedBookCall(
        filePath: file.path,
        title: title,
        author: author,
        description: description,
        md5: md5,
        cover: cover,
      );
    }

    await Future.wait([
      getBookMetadata(
        epub,
        contentEngine: engine,
        webViewExtractor: (_) async => throw StateError('unexpected WebView'),
        bookSaver: saver,
      ),
      getBookMetadata(
        fb2,
        contentEngine: engine,
        webViewExtractor: (_) async => throw StateError('unexpected WebView'),
        bookSaver: saver,
      ),
      getBookMetadata(
        pdf,
        contentEngine: engine,
        webViewExtractor: (_) async => const ExtractedBookMetadata(
          title: 'Mix PDF',
          author: 'PDF Author',
          description: '',
          cover: '',
        ),
        bookSaver: saver,
      ),
    ]);

    expect(saved[epub.path]!.title, 'Mix EPUB');
    expect(saved[fb2.path]!.title, 'Mix FB2');
    expect(saved[pdf.path]!.title, 'Mix PDF');
  });
}

class _ThrowingBookContentEngine implements BookContentEngine {
  @override
  Future<ParsedBookMetadata> readMetadata(BookRef book) async {
    throw const BookContentException('Should not be invoked');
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
  Future<List<TocItem>> readToc(BookRef book) => throw UnimplementedError();

  @override
  Stream<BookSearchProgress> search(
    BookRef book,
    String keyword, {
    SearchOptions options = const SearchOptions(),
  }) =>
      throw UnimplementedError();
}
