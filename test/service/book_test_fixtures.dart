import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Minimal valid 1x1 PNG bytes for embedded cover tests.
final Uint8List kTestPngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53,
  0xDE, 0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41,
  0x54, 0x08, 0xD7, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
  0x00, 0x03, 0x01, 0x01, 0x00, 0x18, 0xDD, 0x8D,
  0xB0, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E,
  0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Minimal JPEG magic bytes for MOBI cover tests.
final Uint8List kTestJpegBytes = Uint8List.fromList([
  0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46,
]);

File createTestEpub(
  Directory dir, {
  String fileName = 'test.epub',
  String title = 'Test EPUB Book',
  String author = 'Ada Lovelace',
  String description = 'An analytical engine primer.',
  Uint8List? coverBytes,
  List<(String title, String body)> chapters = const [
    ('Chapter 1', 'First chapter mentions quantum computing.'),
    ('Chapter 2', 'Second chapter talks about classical music.'),
    ('Chapter 3', 'Third chapter revisits quantum entanglement.'),
  ],
}) {
  final archive = Archive();
  void addText(String name, String text) {
    final bytes = utf8.encode(text);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  addText('mimetype', 'application/epub+zip');
  addText(
    'META-INF/container.xml',
    '<?xml version="1.0"?>'
    '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
    '<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>'
    '</container>',
  );

  final coverManifest = coverBytes != null
      ? '<item id="cover-img" href="cover.png" media-type="image/png" properties="cover-image"/>'
      : '';
  final coverMeta =
      coverBytes != null ? '<meta name="cover" content="cover-img"/>' : '';
  if (coverBytes != null) {
    archive.addFile(ArchiveFile('OEBPS/cover.png', coverBytes.length, coverBytes));
  }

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

  addText(
    'OEBPS/content.opf',
    '<?xml version="1.0"?>'
    '<package xmlns="http://www.idpf.org/opf" version="3.0">'
    '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
    '<dc:title>$title</dc:title>'
    '<dc:creator>$author</dc:creator>'
    '<dc:description>$description</dc:description>'
    '$coverMeta'
    '</metadata>'
    '<manifest>'
    '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>'
    '$coverManifest$manifest'
    '</manifest>'
    '<spine>$spine</spine>'
    '</package>',
  );
  addText(
    'OEBPS/nav.xhtml',
    '<?xml version="1.0"?>'
    '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">'
    '<body><nav epub:type="toc"><ol>$navLi</ol></nav></body></html>',
  );
  for (var i = 0; i < chapters.length; i++) {
    addText(
      'OEBPS/ch$i.xhtml',
      '<?xml version="1.0" encoding="utf-8"?>'
      '<html xmlns="http://www.w3.org/1999/xhtml">'
      '<head><title>${chapters[i].$1}</title></head>'
      '<body><h1>${chapters[i].$1}</h1><p>${chapters[i].$2}</p></body></html>',
    );
  }

  final file = File('${dir.path}/$fileName');
  file.writeAsBytesSync(ZipEncoder().encode(archive)!);
  return file;
}

File createTestFb2(
  Directory dir, {
  String fileName = 'test.fb2',
  String title = 'Star Journey',
  String firstName = 'Ivan',
  String lastName = 'Petrov',
  String description = 'An interstellar tale.',
  Uint8List? coverBytes,
  List<(String title, String body)> sections = const [
    ('Section One', 'Opening line with quantum starlight.'),
    ('Section Two', 'Second section follows the quantum trail.'),
  ],
}) {
  final coverB64 = coverBytes != null ? base64Encode(coverBytes) : null;
  final coverPage = coverB64 != null
      ? '<coverpage><image l:href="#cover.png"/></coverpage>'
      : '';
  final binary = coverB64 != null
      ? '<binary id="cover.png" content-type="image/png">$coverB64</binary>'
      : '';
  final sectionXml = sections
      .map(
        (s) =>
            '<section><title><p>${s.$1}</p></title><p>${s.$2}</p></section>',
      )
      .join();

  final xml = '''<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"
             xmlns:l="http://www.w3.org/1999/xlink">
  <description>
    <title-info>
      <author>
        <first-name>$firstName</first-name>
        <last-name>$lastName</last-name>
      </author>
      <book-title>$title</book-title>
      <annotation><p>$description</p></annotation>
      $coverPage
    </title-info>
  </description>
  <body>$sectionXml</body>
  $binary
</FictionBook>''';

  final file = File('${dir.path}/$fileName');
  file.writeAsBytesSync(utf8.encode(xml));
  return file;
}

Uint8List _u16(int v) => (ByteData(2)..setUint16(0, v)).buffer.asUint8List();
Uint8List _u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();

Uint8List _fixedAscii(String s, int len) {
  final out = Uint8List(len);
  final bytes = ascii.encode(s);
  for (var i = 0; i < bytes.length && i < len; i++) {
    out[i] = bytes[i];
  }
  return out;
}

File createTestMobi(
  Directory dir, {
  String fileName = 'test.mobi',
  String title = 'MOBI6 Guide',
  String author = 'Arthur Dent',
  String description = 'Mostly harmless.',
  Uint8List? coverBytes,
  String chapterBody =
      '<html><body><h1>Chapter One</h1><p>Quantum hitchhiker travels across the galaxy.</p></body></html>',
}) {
  final textBytes = Uint8List.fromList(utf8.encode(chapterBody));
  final hasCover = coverBytes != null && coverBytes.isNotEmpty;

  final exthItems = <(int, Uint8List)>[
    (503, utf8.encode(title)),
    (100, utf8.encode(author)),
    (103, utf8.encode(description)),
    if (hasCover) (201, _u32(0)),
  ];

  final exthBody = BytesBuilder();
  for (final (type, data) in exthItems) {
    exthBody
      ..add(_u32(type))
      ..add(_u32(8 + data.length))
      ..add(data);
  }
  final exthBodyBytes = exthBody.takeBytes();
  final exthBytes = (BytesBuilder()
        ..add(_fixedAscii('EXTH', 4))
        ..add(_u32(12 + exthBodyBytes.length))
        ..add(_u32(exthItems.length))
        ..add(exthBodyBytes))
      .takeBytes();

  const mobiLen = 248;
  final buf = Uint8List(16 + mobiLen);
  final bd = ByteData.sublistView(buf);
  bd.setUint16(0, 1); // no compression
  bd.setUint16(8, 1); // 1 text record
  bd.setUint16(10, 4096);
  bd.setUint16(12, 0);
  buf.setRange(16, 20, ascii.encode('MOBI'));
  bd.setUint32(20, mobiLen);
  bd.setUint32(24, 2);
  bd.setUint32(28, 65001); // utf-8
  bd.setUint32(32, 42);
  bd.setUint32(36, 6);
  bd.setUint32(108, hasCover ? 2 : 0xFFFFFFFF);
  bd.setUint32(128, 0x40); // EXTH present
  bd.setUint32(244, 0xFFFFFFFF);
  bd.setUint32(248, 0xFFFFFFFF);
  bd.setUint32(252, 0xFFFFFFFF);
  bd.setUint32(260, 0xFFFFFFFF);

  final titleBytes = utf8.encode(title);
  bd.setUint32(84, buf.length + exthBytes.length);
  bd.setUint32(88, titleBytes.length);

  final header0 = (BytesBuilder()
        ..add(buf)
        ..add(exthBytes)
        ..add(titleBytes))
      .takeBytes();

  final records = <Uint8List>[
    header0,
    textBytes,
    if (hasCover) coverBytes,
  ];

  final pdb = BytesBuilder()
    ..add(_fixedAscii('TestMobi', 32))
    ..add(Uint8List(28))
    ..add(_fixedAscii('BOOK', 4))
    ..add(_fixedAscii('MOBI', 4))
    ..add(Uint8List(8))
    ..add(_u16(records.length));
  var offset = 78 + records.length * 8;
  for (final rec in records) {
    pdb
      ..add(_u32(offset))
      ..add(Uint8List(4));
    offset += rec.length;
  }
  for (final rec in records) {
    pdb.add(rec);
  }

  final file = File('${dir.path}/$fileName');
  file.writeAsBytesSync(pdb.takeBytes());
  return file;
}

File createTestPdf(Directory dir, {String fileName = 'sample.pdf'}) {
  final file = File('${dir.path}/$fileName');
  file.writeAsBytesSync(utf8.encode('%PDF-1.4\n% minimal fake pdf\n%%EOF\n'));
  return file;
}
