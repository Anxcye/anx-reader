import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anx_reader/service/book_content/epub_document_parser.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/book_content/sentence_segmenter.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

final Uint8List _samplePng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
]);

void _writeZip(File file, Map<String, List<int>> entries) {
  final archive = Archive();
  entries.forEach((name, data) {
    archive.addFile(ArchiveFile(name, data.length, data));
  });
  file.writeAsBytesSync(ZipEncoder().encode(archive)!);
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('epub_parser_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('parses EPUB2 with NCX nested TOC, cover meta, and non-ASCII href',
      () async {
    final epubFile = File('${tempDir.path}/sample_v2.epub');
    _writeZip(epubFile, {
      'mimetype': utf8.encode('application/epub+zip'),
      'META-INF/container.xml': utf8.encode('''<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>'''),
      'OEBPS/content.opf': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="uid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf">
    <dc:title>EPUB2 Sample</dc:title>
    <dc:creator opf:role="aut">Alice Writer</dc:creator>
    <dc:creator opf:role="trl">Bob Translator</dc:creator>
    <dc:language>en</dc:language>
    <dc:identifier id="uid">urn:uuid:12345678</dc:identifier>
    <dc:publisher>Test Press</dc:publisher>
    <dc:description>A classic test book.</dc:description>
    <dc:subject>Fiction</dc:subject>
    <meta name="cover" content="cover-img"/>
  </metadata>
  <manifest>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
    <item id="cover-img" href="images/cover.png" media-type="image/png"/>
    <item id="ch1" href="text/%E7%AC%AC%E4%B8%80%E7%AB%A0.xhtml" media-type="application/xhtml+xml"/>
    <item id="ch2" href="text/ch2.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine toc="ncx">
    <itemref idref="ch1"/>
    <itemref idref="ch2" linear="no"/>
  </spine>
</package>'''),
      'OEBPS/toc.ncx': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <navMap>
    <navPoint id="np1">
      <navLabel><text>第一章</text></navLabel>
      <content src="text/%E7%AC%AC%E4%B8%80%E7%AB%A0.xhtml"/>
      <navPoint id="np1-1">
        <navLabel><text>第一节</text></navLabel>
        <content src="text/%E7%AC%AC%E4%B8%80%E7%AB%A0.xhtml#sec1"/>
      </navPoint>
    </navPoint>
    <navPoint id="np2">
      <navLabel><text>Appendix</text></navLabel>
      <content src="text/ch2.xhtml"/>
    </navPoint>
  </navMap>
</ncx>'''),
      'OEBPS/images/cover.png': _samplePng,
      'OEBPS/text/第一章.xhtml': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
  <head><title>第一章</title></head>
  <body><h1>第一章</h1><p id="sec1">你好世界。</p></body>
</html>'''),
      'OEBPS/text/ch2.xhtml': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
  <head><title>Appendix</title></head>
  <body><p>Extra notes here.</p></body>
</html>'''),
    });

    final doc = await EpubDocumentParser.open(epubFile.path);
    addTearDown(doc.close);

    expect(doc.format, BookFormat.epub);
    expect(doc.metadata.title, 'EPUB2 Sample');
    expect(doc.metadata.authors, ['Alice Writer']);
    expect(doc.metadata.translators, ['Bob Translator']);
    expect(doc.metadata.language, 'en');
    expect(doc.metadata.identifier, 'urn:uuid:12345678');
    expect(doc.metadata.publisher, 'Test Press');
    expect(doc.metadata.description, 'A classic test book.');
    expect(doc.metadata.subjects, ['Fiction']);
    expect(doc.metadata.coverMediaType, 'image/png');
    expect(doc.metadata.coverBytes, _samplePng);

    expect(doc.toc.length, 2);
    expect(doc.toc[0].label, '第一章');
    expect(doc.toc[0].href, 'OEBPS/text/第一章.xhtml');
    expect(doc.toc[0].subitems.single.label, '第一节');
    expect(doc.toc[0].subitems.single.href, 'OEBPS/text/第一章.xhtml#sec1');

    expect(doc.spine.length, 2);
    expect(doc.spine[0].linear, isTrue);
    expect(doc.spine[1].linear, isFalse);
    expect(doc.resolveHref('OEBPS/text/第一章.xhtml#sec1'), 0);
    expect(doc.resolveHref('OEBPS/text/ch2.xhtml'), 1);

    final sec0 = await doc.readSection(0);
    expect(SentenceSegmenter.extractPlainTextFromMarkup(sec0.markup), '第一章\n你好世界。');
  });

  test('parses EPUB3 with nav TOC, refines metadata, and itemref ID CFIs',
      () async {
    final epubFile = File('${tempDir.path}/sample_v3.epub');
    _writeZip(epubFile, {
      'META-INF/container.xml': utf8.encode('''<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="EPUB/package.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>'''),
      'EPUB/package.opf': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="bookid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="bookid">isbn:9780000000001</dc:identifier>
    <dc:title id="t1">Modern EPUB</dc:title>
    <meta refines="#t1" property="file-as">EPUB, Modern</meta>
    <dc:title id="t2">A Subtitle</dc:title>
    <meta refines="#t2" property="title-type">subtitle</meta>
    <dc:creator id="c1">Jane Doe</dc:creator>
    <meta refines="#c1" property="role">aut</meta>
    <meta property="dcterms:modified">2026-01-01T00:00:00Z</meta>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    <item id="coverpage" href="cover.xhtml" media-type="application/xhtml+xml"/>
    <item id="coverimg" href="img/cover.png" media-type="image/png" properties="cover-image"/>
    <item id="c1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref id="sp1" idref="c1"/>
  </spine>
  <guide>
    <reference type="cover" href="cover.xhtml"/>
  </guide>
</package>'''),
      'EPUB/nav.xhtml': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
  <body>
    <nav epub:type="toc">
      <ol>
        <li><a href="ch1.xhtml">Chapter One</a></li>
      </ol>
    </nav>
  </body>
</html>'''),
      'EPUB/img/cover.png': _samplePng,
      'EPUB/cover.xhtml': utf8.encode(
        '<html xmlns="http://www.w3.org/1999/xhtml"><body><img src="img/cover.png"/></body></html>',
      ),
      'EPUB/ch1.xhtml': utf8.encode(
        '<?xml version="1.0" encoding="utf-8"?>'
        '<html xmlns="http://www.w3.org/1999/xhtml"><head/><body><p>Hello EPUB3.</p></body></html>',
      ),
    });

    final doc = await EpubDocumentParser.open(epubFile.path);
    addTearDown(doc.close);

    expect(doc.metadata.title, 'Modern EPUB');
    expect(doc.metadata.subtitle, 'A Subtitle');
    expect(doc.metadata.sortAs, 'EPUB, Modern');
    expect(doc.metadata.modified, '2026-01-01T00:00:00Z');
    expect(doc.metadata.authors, ['Jane Doe']);
    expect(doc.metadata.coverBytes, _samplePng);
    expect(doc.toc.single.label, 'Chapter One');
    expect(doc.spine.single.cfi, 'epubcfi(/6/2[sp1])');
  });

  test('parses TXT-converted EPUB layout including Windows backslash entries',
      () async {
    final epubFile = File('${tempDir.path}/converted_txt.epub');
    _writeZip(epubFile, {
      'mimetype': utf8.encode('application/epub+zip'),
      r'META-INF\container.xml': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>'''),
      r'OEBPS\content.opf': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="pub-id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>Converted Novel</dc:title>
    <dc:creator>TXT Author</dc:creator>
    <dc:identifier id="pub-id">urn:uuid:abc</dc:identifier>
  </metadata>
  <manifest>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
    <item id="item0" href="xhtml/0.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine toc="ncx">
    <itemref idref="item0"/>
  </spine>
</package>'''),
      r'OEBPS\toc.ncx': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <navMap>
    <navPoint id="navPoint-0" playOrder="1">
      <navLabel><text>序章</text></navLabel>
      <content src="xhtml/0.xhtml"/>
    </navPoint>
  </navMap>
</ncx>'''),
      r'OEBPS\xhtml\0.xhtml': utf8.encode('''<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
  <head><title>序章</title></head>
  <body>
    <h1>序章</h1>
    <p>这是从 TXT 转换而来的章节。</p>
  </body>
</html>'''),
    });

    final doc = await EpubDocumentParser.open(epubFile.path);
    addTearDown(doc.close);

    expect(doc.metadata.title, 'Converted Novel');
    expect(doc.metadata.authors, ['TXT Author']);
    expect(doc.toc.single.label, '序章');
    expect(doc.spine.single.cfi, 'epubcfi(/6/2)');
    final sec = await doc.readSection(0);
    expect(sec.markup, contains('这是从 TXT 转换而来的章节。'));
  });

  test('rejects non-font encrypted chapter while allowing obfuscated fonts',
      () async {
    final epubFile = File('${tempDir.path}/encrypted.epub');
    _writeZip(epubFile, {
      'META-INF/container.xml': utf8.encode('''<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>'''),
      'META-INF/encryption.xml': utf8.encode('''<?xml version="1.0"?>
<encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container"
            xmlns:enc="http://www.w3.org/2001/04/xmlenc#">
  <enc:EncryptedData>
    <enc:EncryptionMethod Algorithm="http://www.idpf.org/2008/embedding"/>
    <enc:CipherData><enc:CipherReference URI="font.otf"/></enc:CipherData>
  </enc:EncryptedData>
  <enc:EncryptedData>
    <enc:EncryptionMethod Algorithm="http://example.com/drm-aes"/>
    <enc:CipherData><enc:CipherReference URI="ch1.xhtml"/></enc:CipherData>
  </enc:EncryptedData>
</encryption>'''),
      'content.opf': utf8.encode('''<?xml version="1.0"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>Locked</dc:title>
  </metadata>
  <manifest>
    <item id="c1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine><itemref idref="c1"/></spine>
</package>'''),
      'ch1.xhtml': utf8.encode('<html xmlns="http://www.w3.org/1999/xhtml"><body/></html>'),
    });

    final doc = await EpubDocumentParser.open(epubFile.path);
    addTearDown(doc.close);
    await expectLater(doc.readSection(0), throwsA(isA<BookContentException>()));
  });
}
