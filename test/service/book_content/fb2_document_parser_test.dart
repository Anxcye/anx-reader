import 'dart:convert';
import 'dart:typed_data';

import 'package:anx_reader/service/book_content/fb2_document_parser.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/book_content/sentence_segmenter.dart';
import 'package:charset/charset.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses FB2 metadata, cover, nested TOC, poem, footnotes, and notes body',
      () async {
    final pngBytes = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x01, 0x02, 0x03, 0x04,
    ]);
    final coverB64 = base64Encode(pngBytes);
    final xml = '''<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"
             xmlns:l="http://www.w3.org/1999/xlink">
  <description>
    <title-info>
      <genre>sf</genre>
      <author>
        <first-name>Ivan</first-name>
        <last-name>Petrov</last-name>
      </author>
      <translator>
        <nickname>TransNick</nickname>
      </translator>
      <book-title>Star Journey</book-title>
      <annotation><p>An interstellar tale.</p></annotation>
      <date value="2025-05-01">2025</date>
      <lang>en</lang>
      <coverpage><image l:href="#cover.png"/></coverpage>
    </title-info>
    <document-info>
      <id>fb2-id-001</id>
      <program-used>TestGen</program-used>
      <date value="2026-01-10"/>
    </document-info>
    <publish-info>
      <publisher>Cosmo Books</publisher>
    </publish-info>
  </description>
  <body>
    <section>
      <title><p>Chapter 1</p></title>
      <p>Opening line<a l:href="#n1" type="note">[1]</a>.</p>
      <poem>
        <stanza>
          <v>Stars shine bright</v>
          <v>In the quiet night</v>
        </stanza>
      </poem>
      <section>
        <title><p>Scene 1.1</p></title>
        <p id="target-p">Inside nested scene.</p>
      </section>
    </section>
    <section>
      <title><p>Chapter 2</p></title>
      <p>Second chapter body.</p>
    </section>
  </body>
  <body name="notes">
    <title><p>Notes</p></title>
    <section id="n1">
      <p>Footnote explanation.</p>
    </section>
  </body>
  <binary id="cover.png" content-type="image/png">$coverB64</binary>
</FictionBook>''';

    final doc = Fb2DocumentParser.parseBytes(Uint8List.fromList(utf8.encode(xml)));
    expect(doc.format, BookFormat.fb2);
    expect(doc.metadata.title, 'Star Journey');
    expect(doc.metadata.authors, ['Ivan Petrov']);
    expect(doc.metadata.translators, ['TransNick']);
    expect(doc.metadata.contributors, ['TestGen']);
    expect(doc.metadata.publisher, 'Cosmo Books');
    expect(doc.metadata.identifier, 'fb2-id-001');
    expect(doc.metadata.language, 'en');
    expect(doc.metadata.published, '2025-05-01');
    expect(doc.metadata.modified, '2026-01-10');
    expect(doc.metadata.subjects, ['sf']);
    expect(doc.metadata.description, contains('An interstellar tale.'));
    expect(doc.metadata.coverMediaType, 'image/png');
    expect(doc.metadata.coverBytes, pngBytes);

    // 2 primary sections + 1 notes body (linear=false)
    expect(doc.spine.length, 3);
    expect(doc.spine[0].linear, isTrue);
    expect(doc.spine[1].linear, isTrue);
    expect(doc.spine[2].linear, isFalse);

    expect(doc.toc[0].label, 'Chapter 1');
    expect(doc.toc[0].subitems.single.label, 'Scene 1.1');
    expect(doc.toc[0].subitems.single.href, '0#0');
    expect(doc.resolveHref('0#0'), 0);
    expect(doc.resolveHref('#target-p'), 0);
    expect(doc.resolveHref('#n1'), 2);

    final sec0 = await doc.readSection(0);
    expect(sec0.markup, contains('data-foliate-id="0"'));
    expect(sec0.markup, contains('epub:type="noteref"'));
    expect(sec0.markup, contains('Stars shine bright'));

    // Footnote anchor should be skipped by SentenceSegmenter.
    final units = const SentenceSegmenter().segmentMarkup(
      sec0.markup,
      spineIndex: 0,
      chapterTitle: sec0.title,
    );
    expect(units.first.text, 'Chapter 1');
    expect(units[1].text, 'Opening line.');
  });

  test('decodes windows-1251 encoded Cyrillic FB2 via XML declaration',
      () async {
    const xml = '''<?xml version="1.0" encoding="windows-1251"?>
<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0">
  <description>
    <title-info>
      <author><first-name>Лев</first-name><last-name>Толстой</last-name></author>
      <book-title>Война и мир</book-title>
      <lang>ru</lang>
    </title-info>
  </description>
  <body>
    <section>
      <title><p>Глава 1</p></title>
      <p>Привет, мир!</p>
    </section>
  </body>
</FictionBook>''';

    final bytes = Uint8List.fromList(windows1251.encode(xml));
    final doc = Fb2DocumentParser.parseBytes(bytes);

    expect(doc.metadata.title, 'Война и мир');
    expect(doc.metadata.authors, ['Лев Толстой']);
    expect(doc.metadata.language, 'ru');
    final sec0 = await doc.readSection(0);
    expect(
      SentenceSegmenter.extractPlainTextFromMarkup(sec0.markup),
      'Глава 1\nПривет, мир!',
    );
  });
}
