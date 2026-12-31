import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/service/book_content/book_content.dart';
import 'package:anx_reader/service/tts/dart_tts_text_source.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

void _createTestEpub(File file, List<(String title, String htmlBody)> chapters) {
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
    '<dc:title>TTS Source Book</dc:title>'
    '<dc:creator>Author</dc:creator>'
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
      '<body>${chapters[i].$2}</body></html>',
    );
  }
  file.writeAsBytesSync(ZipEncoder().encode(archive)!);
}

void main() {
  late Directory tempDir;
  late File epubFile;
  late DefaultBookContentEngine engine;
  late DartTtsTextSource source;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('dart_tts_source_test_');
    epubFile = File('${tempDir.path}/sample.epub');
    _createTestEpub(epubFile, [
      (
        'Chapter One',
        '<p>Alpha one. Beta two.</p>',
      ),
      (
        'Empty Chapter',
        '<div>   </div>',
      ),
      (
        'Chapter Three',
        '<p>Gamma three. Delta four.</p>',
      ),
    ]);
    engine = DefaultBookContentEngine(useIsolate: false);
    source = DartTtsTextSource(
      bookRef: BookRef(path: epubFile.path, format: BookFormat.epub),
      engine: engine,
      maxCachedChapters: 2,
    );
  });

  tearDown(() async {
    await source.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('is background-safe and seeks to first non-empty sentence', () async {
    expect(source.isBackgroundSafe, isTrue);

    final cursor = await source.seekToCfi(null);
    final unit = await source.current(cursor);
    expect(unit, isNotNull);
    expect(unit!.spineIndex, 0);
    expect(unit.chapterTitle, 'Chapter One');
    expect(unit.text, 'Alpha one.');
    expect(unit.cfi, isNotNull);
    expect(unit.contextHash, isNotNull);
  });

  test('peekNext crosses chapters without mutating caller cursor', () async {
    final cursor = await source.seekToCfi(null);
    final originalSpine = cursor.spineIndex;
    final originalSentence = cursor.sentenceIndex;
    final originalCfi = cursor.cfi;

    final peeked = await source.peekNext(cursor, 10, includeCurrent: true);
    expect(peeked.map((u) => u.text).toList(), [
      'Alpha one.',
      'Beta two.',
      'Gamma three.',
      'Delta four.',
    ]);
    expect(peeked.map((u) => u.spineIndex).toList(), [0, 0, 2, 2]);
    // Cursor MUST stay untouched.
    expect(cursor.spineIndex, originalSpine);
    expect(cursor.sentenceIndex, originalSentence);
    expect(cursor.cfi, originalCfi);

    // Excluding current starts at sentence 1 and still skips empty chapter 1.
    final peekAfter = await source.peekNext(cursor, 2, includeCurrent: false);
    expect(peekAfter.map((u) => u.text).toList(), [
      'Beta two.',
      'Gamma three.',
    ]);
  });

  test('advance, retreat, and jumpToSection cross chapters cleanly', () async {
    final cursor = await source.seekToCfi(null);

    final s1 = await source.advance(cursor);
    expect(s1?.text, 'Beta two.');
    expect(cursor.spineIndex, 0);

    final s2 = await source.advance(cursor);
    expect(s2?.text, 'Gamma three.');
    expect(cursor.spineIndex, 2);
    expect(cursor.chapterTitle, 'Chapter Three');

    final s3 = await source.advance(cursor);
    expect(s3?.text, 'Delta four.');

    final end = await source.advance(cursor);
    expect(end, isNull);
    // Cursor stays at final valid sentence.
    expect(cursor.spineIndex, 2);
    expect(cursor.sentenceIndex, 1);

    final back1 = await source.retreat(cursor);
    expect(back1?.text, 'Gamma three.');

    final backChapter = await source.retreat(cursor);
    expect(backChapter?.text, 'Beta two.');
    expect(cursor.spineIndex, 0);

    final jumpedNext = await source.jumpToSection(cursor, 1);
    expect(jumpedNext?.text, 'Gamma three.');
    expect(cursor.spineIndex, 2);

    final jumpedPrev = await source.jumpToSection(cursor, -1);
    expect(jumpedPrev?.text, 'Alpha one.');
    expect(cursor.spineIndex, 0);

    expect(await source.jumpToSection(cursor, -1), isNull);
    expect(await source.retreat(cursor), isNull);
  });

  test('seekToCfi resolves exact mid-chapter sentence and malformed fallback',
      () async {
    final ch3Sentences = await engine.readChapterSentences(
      BookRef(path: epubFile.path, format: BookFormat.epub),
      2,
    );
    final deltaCfi = ch3Sentences.last.cfi!;

    final cursor = await source.seekToCfi(deltaCfi);
    final unit = await source.current(cursor);
    expect(unit?.spineIndex, 2);
    expect(unit?.text, 'Delta four.');

    // Spine-only CFI targeting empty chapter 1 lands on chapter 3 start.
    final emptyCursor = await source.seekToCfi(EpubCfiBuilder.fromSpineIndex(1));
    final emptyUnit = await source.current(emptyCursor);
    expect(emptyUnit?.spineIndex, 2);
    expect(emptyUnit?.text, 'Gamma three.');

    // Malformed CFI falls back cleanly to start of book.
    final badCursor = await source.seekToCfi('not-a-valid-cfi');
    final badUnit = await source.current(badCursor);
    expect(badUnit?.spineIndex, 0);
    expect(badUnit?.text, 'Alpha one.');
  });
}
