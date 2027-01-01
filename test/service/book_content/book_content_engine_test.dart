import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/service/book_content/book_content.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

void _createTestEpub(File file, List<(String title, String body)> chapters) {
  final archive = Archive();
  void add(String name, String text) {
    final bytes = utf8.encode(text);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('mimetype', 'application/epub+zip');
  add(
    'META-INF/container.xml',
    '<?xml version="1.0"?>'
    '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
    '<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>'
    '</container>',
  );
  final manifest = List.generate(
    chapters.length,
    (i) =>
        '<item id="c$i" href="ch$i.xhtml" media-type="application/xhtml+xml"/>',
  ).join();
  final spine = List.generate(
    chapters.length,
    (i) => '<itemref idref="c$i"/>',
  ).join();
  final navLi = List.generate(
    chapters.length,
    (i) => '<li><a href="ch$i.xhtml">${chapters[i].$1}</a></li>',
  ).join();

  add(
    'OEBPS/content.opf',
    '<?xml version="1.0"?>'
    '<package xmlns="http://www.idpf.org/2007/opf" version="3.0">'
    '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
    '<dc:title>Engine Test Book</dc:title>'
    '<dc:creator>Engine Author</dc:creator>'
    '</metadata>'
    '<manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>$manifest</manifest>'
    '<spine>$spine</spine>'
    '</package>',
  );
  add(
    'OEBPS/nav.xhtml',
    '<?xml version="1.0"?>'
    '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">'
    '<body><nav epub:type="toc"><ol>$navLi</ol></nav></body></html>',
  );
  for (var i = 0; i < chapters.length; i++) {
    add(
      'OEBPS/ch$i.xhtml',
      '<?xml version="1.0" encoding="utf-8"?>'
      '<html xmlns="http://www.w3.org/1999/xhtml"><head><title>${chapters[i].$1}</title></head>'
      '<body><h1>${chapters[i].$1}</h1><p>${chapters[i].$2}</p></body></html>',
    );
  }
  file.writeAsBytesSync(ZipEncoder().encode(archive)!);
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('book_content_engine_test_');
  });

  tearDown(() async {
    if (!tempDir.existsSync()) return;
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        tempDir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        if (attempt == 4) return;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  group('LruCache', () {
    test('evicts least recently used entry and honors weight budget', () {
      final evicted = <String>[];
      final cache = LruCache<String, String>(
        maxEntries: 2,
        onEvict: (k, _) => evicted.add(k),
      );
      cache.put('a', '1');
      cache.put('b', '2');
      expect(cache.get('a'), '1'); // refreshes 'a'; 'b' is now oldest
      expect(cache.hits, 1);
      expect(cache.get('missing'), isNull);
      expect(cache.misses, 1);

      cache.put('c', '3');
      expect(evicted, ['b']);
      expect(cache.evictions, 1);
      expect(cache.containsKey('a'), isTrue);
      expect(cache.containsKey('c'), isTrue);

      final weighted = LruCache<String, int>(
        maxEntries: 10,
        maxWeight: 10,
        weightOf: (v) => v,
      );
      weighted.put('x', 6);
      weighted.put('y', 6);
      expect(weighted.containsKey('x'), isFalse);
      expect(weighted.containsKey('y'), isTrue);
      expect(weighted.currentWeight, 6);

      // Oversized entry is not cached.
      weighted.put('huge', 20);
      expect(weighted.containsKey('huge'), isFalse);
    });
  });

  group('DefaultBookContentEngine', () {
    test('caches chapters with LRU eviction and invalidates cleanly', () async {
      final epub = File('${tempDir.path}/book.epub');
      _createTestEpub(epub, [
        ('Chapter 1', 'First chapter mentions quantum computing.'),
        ('Chapter 2', 'Second chapter talks about classical music.'),
        ('Chapter 3', 'Third chapter revisits Quantum entanglement.'),
      ]);
      final ref = BookRef(path: epub.path);
      final engine = DefaultBookContentEngine(
        maxCachedChapters: 2,
        useIsolate: false,
      );

      final meta = await engine.readMetadata(ref);
      expect(meta.title, 'Engine Test Book');
      expect(await engine.getSpineCount(ref), 3);
      expect((await engine.readToc(ref)).length, 3);

      // Miss -> hit -> fill -> evict
      await engine.readChapter(ref, 0);
      await engine.readChapter(ref, 0);
      expect(engine.cacheStats.chapterMisses, 1);
      expect(engine.cacheStats.chapterHits, 1);

      await engine.readChapter(ref, 1);
      expect(engine.cacheStats.cachedChapters, 2);
      await engine.readChapter(ref, 2); // evicts chapter 0
      expect(engine.cacheStats.cachedChapters, 2);
      expect(engine.cacheStats.chapterEvictions, 1);

      final plain = await engine.readChapterByHref(
        ref,
        'OEBPS/ch1.xhtml',
        maxChars: 20,
      );
      expect(plain.length, 20);

      final sentences = await engine.readChapterSentences(ref, 0);
      expect(sentences.length, 2);
      expect(sentences[0].text, 'Chapter 1');
      expect(sentences[1].text, 'First chapter mentions quantum computing.');

      engine.evictBook(ref);
      expect(engine.cacheStats.cachedChapters, 0);
      expect(engine.cacheStats.cachedBooks, 0);
    });

    test('runs metadata, sentences, and streaming search in background Isolate',
        () async {
      final epub = File('${tempDir.path}/isolate_book.epub');
      final longFiller = List.filled(20, 'padding').join(' ');
      _createTestEpub(epub, [
        ('Intro', '$longFiller Start of the dragon tale. Dragon appears twice!'),
        ('Middle', 'Nothing matches in this chapter.'),
        ('Finale', 'The final dragon bowed and departed peacefully.'),
      ]);
      final ref = BookRef(path: epub.path);
      final engine = DefaultBookContentEngine(useIsolate: true);

      final meta = await engine.readMetadata(ref);
      expect(meta.title, 'Engine Test Book');
      expect(await engine.getSpineCount(ref), 3);

      final sentences = await engine.readChapterSentences(ref, 0);
      expect(sentences.last.text, 'Dragon appears twice!');
      expect(sentences.last.cfi, isNotNull);

      final events = await engine
          .search(
            ref,
            'dragon',
            options: const SearchOptions(
              matchCase: false,
              maxResults: 5,
              maxSnippetsPerChapter: 2,
              contextLength: 15,
            ),
          )
          .toList();

      expect(events.isNotEmpty, isTrue);
      expect(events.last.completed, isTrue);
      expect(events.last.progress, 1.0);
      expect(events.last.totalMatches, 3);

      final hits = events
          .where((e) => e.chapterResult != null)
          .map((e) => e.chapterResult!)
          .toList();
      expect(hits.length, 2);
      expect(hits[0].spineIndex, 0);
      expect(hits[0].matches.length, 2);
      expect(hits[0].matches.first.match.toLowerCase(), 'dragon');
      expect(hits[0].matches.first.pre, startsWith('…'));
      expect(EpubCfiBuilder.isCfi(hits[0].matches.first.cfi), isTrue);
      expect(hits[1].spineIndex, 2);

      // Case-sensitive search matches only lowercase "dragon".
      final sensitiveEvents = await engine
          .search(
            ref,
            'dragon',
            options: const SearchOptions(matchCase: true),
          )
          .toList();
      expect(sensitiveEvents.last.totalMatches, 2);

      // Empty keyword fails cleanly.
      await expectLater(
        engine.search(ref, '   ').toList(),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('supports FB2 through DefaultBookContentEngine and handles bad files',
        () async {
      final fb2 = File('${tempDir.path}/sample.fb2');
      fb2.writeAsStringSync('''<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0">
  <description><title-info><book-title>FB2 Engine</book-title><lang>en</lang></title-info></description>
  <body><section><title><p>One</p></title><p>Search needle here.</p></section></body>
</FictionBook>''');
      final engine = DefaultBookContentEngine(useIsolate: true);
      final meta = await engine.readMetadata(BookRef(path: fb2.path));
      expect(meta.format, BookFormat.fb2);
      expect(meta.title, 'FB2 Engine');

      final events =
          await engine.search(BookRef(path: fb2.path), 'needle').toList();
      expect(events.last.totalMatches, 1);

      final missing = BookRef(path: '${tempDir.path}/nope.epub');
      await expectLater(
        engine.readMetadata(missing),
        throwsA(isA<BookContentException>()),
      );

      final unknown = File('${tempDir.path}/notes.bin')..writeAsStringSync('hi');
      await expectLater(
        engine.readMetadata(BookRef(path: unknown.path)),
        throwsA(isA<BookContentException>()),
      );
    });

    test('invalidates cache when file changes and supports search cancellation',
        () async {
      final epub = File('${tempDir.path}/mutable.epub');
      _createTestEpub(epub, [
        ('One', 'Initial unique word alpha.'),
        ('Two', 'Second chapter alpha.'),
        ('Three', 'Third chapter alpha.'),
      ]);
      final ref = BookRef(path: epub.path);
      final engine = DefaultBookContentEngine(useIsolate: false);

      expect((await engine.readChapter(ref, 0)).plainText, contains('alpha'));
      expect(engine.cacheStats.chapterMisses, 1);

      // Rewrite file with different content (ensure size changes so cache key updates).
      _createTestEpub(epub, [
        ('One', 'Updated completely different chapter content beta.'),
      ]);
      expect((await engine.readChapter(ref, 0)).plainText, contains('beta'));
      expect(engine.cacheStats.chapterMisses, 2);

      // Cancelling an isolate search stream completes cleanly without errors.
      final isolateEngine = DefaultBookContentEngine(useIsolate: true);
      final sub = isolateEngine.search(ref, 'beta').listen((_) {});
      await sub.cancel();
    });

    test('produces consistent sentence and search CFIs for CRLF EPUB XHTML in Isolate',
        () async {
      final crlfEpub = File('${tempDir.path}/crlf_sample.epub');
      final lfBody = 'One.\nTwo.\nThree.';
      final crlfBody = 'One.\r\nTwo.\r\nThree.';
      _createTestEpub(crlfEpub, [('CRLF Chapter', crlfBody)]);

      final lfEpub = File('${tempDir.path}/lf_sample.epub');
      _createTestEpub(lfEpub, [('CRLF Chapter', lfBody)]);

      final engine = DefaultBookContentEngine(useIsolate: true);
      final crlfRef = BookRef(path: crlfEpub.path, format: BookFormat.epub);
      final lfRef = BookRef(path: lfEpub.path, format: BookFormat.epub);

      final crlfSentences = await engine.readChapterSentences(crlfRef, 0);
      final lfSentences = await engine.readChapterSentences(lfRef, 0);
      expect(crlfSentences, lfSentences);
      expect(
        crlfSentences.map((s) => s.text).toList(),
        ['CRLF Chapter', 'One.', 'Two.', 'Three.'],
      );

      final crlfSearch = await engine.search(crlfRef, 'Two.').toList();
      final lfSearch = await engine.search(lfRef, 'Two.').toList();
      final crlfMatch = crlfSearch
          .where((e) => e.chapterResult != null)
          .single
          .chapterResult!
          .matches
          .single;
      final lfMatch = lfSearch
          .where((e) => e.chapterResult != null)
          .single
          .chapterResult!
          .matches
          .single;
      expect(crlfMatch.cfi, lfMatch.cfi);
      expect(crlfMatch.charOffset, lfMatch.charOffset);
      expect(await engine.getSpineLinearity(crlfRef), [true]);
    });
  });
}
