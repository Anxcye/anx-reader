import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anx_reader/service/book_content/mobi_document_parser.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/book_content/sentence_segmenter.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _u16(int v) {
  final bd = ByteData(2)..setUint16(0, v);
  return bd.buffer.asUint8List();
}

Uint8List _u32(int v) {
  final bd = ByteData(4)..setUint32(0, v);
  return bd.buffer.asUint8List();
}

Uint8List _fixedAscii(String s, int len) {
  final out = Uint8List(len);
  final bytes = ascii.encode(s);
  for (var i = 0; i < bytes.length && i < len; i++) {
    out[i] = bytes[i];
  }
  return out;
}

Uint8List _buildPdb(String name, List<Uint8List> records) {
  final header = BytesBuilder();
  header.add(_fixedAscii(name, 32));
  header.add(Uint8List(28));
  header.add(_fixedAscii('BOOK', 4));
  header.add(_fixedAscii('MOBI', 4));
  header.add(Uint8List(8));
  header.add(_u16(records.length));

  var offset = 78 + records.length * 8;
  for (final rec in records) {
    header.add(_u32(offset));
    header.add(Uint8List(4));
    offset += rec.length;
  }
  for (final rec in records) {
    header.add(rec);
  }
  return header.takeBytes();
}

Uint8List _buildExth(List<(int type, Uint8List data)> items) {
  final body = BytesBuilder();
  for (final (type, data) in items) {
    body.add(_u32(type));
    body.add(_u32(8 + data.length));
    body.add(data);
  }
  final bodyBytes = body.takeBytes();
  return (BytesBuilder()
        ..add(_fixedAscii('EXTH', 4))
        ..add(_u32(12 + bodyBytes.length))
        ..add(_u32(items.length))
        ..add(bodyBytes))
      .takeBytes();
}

Uint8List _buildMobiHeaderRecord({
  required int version,
  required int compression,
  required int numTextRecords,
  required String title,
  int encryption = 0,
  int encoding = 65001,
  int resourceStart = 0xFFFFFFFF,
  int huffcdic = 0,
  int numHuffcdic = 0,
  int trailingFlags = 0,
  int indx = 0xFFFFFFFF,
  int fdst = 0xFFFFFFFF,
  int frag = 0xFFFFFFFF,
  int skel = 0xFFFFFFFF,
  int guide = 0xFFFFFFFF,
  List<(int type, Uint8List data)> exthItems = const [],
}) {
  const mobiLen = 248;
  final buf = Uint8List(16 + mobiLen);
  final bd = ByteData.sublistView(buf);
  bd.setUint16(0, compression);
  bd.setUint16(8, numTextRecords);
  bd.setUint16(10, 4096);
  bd.setUint16(12, encryption);

  buf.setRange(16, 20, ascii.encode('MOBI'));
  bd.setUint32(20, mobiLen);
  bd.setUint32(24, 2); // book type
  bd.setUint32(28, encoding);
  bd.setUint32(32, 42); // uid
  bd.setUint32(36, version);
  bd.setUint32(92, 0x00000409); // en-US
  bd.setUint32(108, resourceStart);
  bd.setUint32(112, huffcdic);
  bd.setUint32(116, numHuffcdic);
  bd.setUint32(128, exthItems.isNotEmpty ? 0x40 : 0);
  bd.setUint32(192, fdst);
  bd.setUint32(196, fdst < 0xFFFFFFFF ? 1 : 0);
  bd.setUint32(240, trailingFlags);
  bd.setUint32(244, indx);
  bd.setUint32(248, frag);
  bd.setUint32(252, skel);
  bd.setUint32(260, guide);

  final exthBytes = exthItems.isNotEmpty ? _buildExth(exthItems) : Uint8List(0);
  final titleOffset = buf.length + exthBytes.length;
  final titleBytes = utf8.encode(title);
  bd.setUint32(84, titleOffset);
  bd.setUint32(88, titleBytes.length);

  final out = BytesBuilder()
    ..add(buf)
    ..add(exthBytes)
    ..add(titleBytes);
  return out.takeBytes();
}

Uint8List _encodeVarLen(int value) {
  final parts = <int>[];
  var v = value;
  parts.add((v & 0x7F) | 0x80);
  v >>= 7;
  while (v > 0) {
    parts.insert(0, v & 0x7F);
    v >>= 7;
  }
  return Uint8List.fromList(parts);
}

/// Builds a minimal single-chunk INDX + child INDX + optional CNCX block.
List<Uint8List> _buildSimpleIndex({
  required List<(int tag, int numValues, int mask, int end)> tagTable,
  required List<(String name, int controlByte, List<int> values)> entries,
  List<String> cncxStrings = const [],
}) {
  // Header INDX (type=0)
  final tagx = BytesBuilder()
    ..add(_fixedAscii('TAGX', 4))
    ..add(_u32(12 + tagTable.length * 4))
    ..add(_u32(1)); // 1 control byte
  for (final (tag, numValues, mask, end) in tagTable) {
    tagx.add([tag, numValues, mask, end]);
  }
  final tagxBytes = tagx.takeBytes();
  final headerIndx = Uint8List(192);
  final hbd = ByteData.sublistView(headerIndx);
  headerIndx.setRange(0, 4, ascii.encode('INDX'));
  hbd.setUint32(4, 192);
  hbd.setUint32(24, 1); // 1 child INDX record
  hbd.setUint32(28, 65001); // utf-8
  hbd.setUint32(52, cncxStrings.isNotEmpty ? 1 : 0);
  final rootRec = (BytesBuilder()..add(headerIndx)..add(tagxBytes)).takeBytes();

  // Child INDX (type=2)
  final childBuf = BytesBuilder();
  final childHeader = Uint8List(192);
  childBuf.add(childHeader);
  final entryOffsets = <int>[];
  var cursor = 192;
  for (final (name, ctrlByte, values) in entries) {
    entryOffsets.add(cursor);
    final nameBytes = ascii.encode(name);
    final entryBuilder = BytesBuilder()
      ..add([nameBytes.length])
      ..add(nameBytes)
      ..add([ctrlByte]);
    for (final val in values) {
      entryBuilder.add(_encodeVarLen(val));
    }
    final entryBytes = entryBuilder.takeBytes();
    childBuf.add(entryBytes);
    cursor += entryBytes.length;
  }
  final idxtOffset = cursor;
  childBuf.add(_fixedAscii('IDXT', 4));
  for (final off in entryOffsets) {
    childBuf.add(_u16(off));
  }
  final childRec = childBuf.takeBytes();
  final cbd = ByteData.sublistView(childRec);
  childRec.setRange(0, 4, ascii.encode('INDX'));
  cbd.setUint32(4, 192);
  cbd.setUint32(20, idxtOffset);
  cbd.setUint32(24, entries.length);

  final recs = <Uint8List>[rootRec, childRec];
  if (cncxStrings.isNotEmpty) {
    final cncx = BytesBuilder();
    for (final s in cncxStrings) {
      final b = utf8.encode(s);
      cncx.add(_encodeVarLen(b.length));
      cncx.add(b);
    }
    recs.add(cncx.takeBytes());
  }
  return recs;
}

/// Simple PalmDOC literal + space-char compressor to verify LZ77 decoding.
Uint8List _palmDocCompressWithPair(String text) {
  final raw = utf8.encode(text);
  final out = BytesBuilder();
  var i = 0;
  while (i < raw.length) {
    // Use space-char encoding (`0xC0 | char`) whenever possible.
    if (raw[i] == 0x20 &&
        i + 1 < raw.length &&
        raw[i + 1] >= 0x40 &&
        raw[i + 1] <= 0x7F) {
      out.addByte(0x80 | raw[i + 1]);
      i += 2;
      continue;
    }
    // Use a literal LZ77 back-reference for the repeated substring "hello".
    if (i >= 10 &&
        i + 5 <= raw.length &&
        String.fromCharCodes(raw.sublist(i, i + 5)) == 'hello') {
      final prev = String.fromCharCodes(raw.sublist(0, i)).indexOf('hello');
      if (prev >= 0) {
        final dist = i - prev;
        final pair = 0x8000 | (dist << 3) | (5 - 3);
        out.addByte((pair >> 8) & 0xFF);
        out.addByte(pair & 0xFF);
        i += 5;
        continue;
      }
    }
    out.addByte(raw[i]);
    i++;
  }
  return out.takeBytes();
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('mobi_parser_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('parses MOBI6 with PalmDOC compression, EXTH cover, pagebreak & TOC',
      () async {
    final coverJpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
    const ch0Body =
        '<html><head><guide><reference type="toc" filepos="0000000000"/></guide></head>'
        '<body><p><a filepos="0000000180">Chapter One</a></p>'
        '<blockquote><p><a filepos="0000000240">Sub One</a></p></blockquote>'
        '</body></html>';
    const ch1Raw = '<mbp:pagebreak/><h1>Chapter One</h1><p>hello world! And hello again.</p>';
    final fullText = ch0Body + ch1Raw;
    final actualCh1Pos = utf8.encode(ch0Body).length + '<mbp:pagebreak/>'.length;
    final adjustedFull = fullText.replaceAll(
      '0000000180',
      actualCh1Pos.toString().padLeft(10, '0'),
    );
    final compressed = _palmDocCompressWithPair(adjustedFull);

    final header0 = _buildMobiHeaderRecord(
      version: 6,
      compression: 2,
      numTextRecords: 1,
      title: 'Fallback Title',
      resourceStart: 2,
      exthItems: [
        (503, utf8.encode('MOBI6 &amp; Beyond')),
        (100, utf8.encode('Arthur Dent')),
        (101, utf8.encode('Magrathea Press')),
        (103, utf8.encode('Mostly harmless.')),
        (105, utf8.encode('Sci-Fi')),
        (201, _u32(0)), // coverOffset = 0 -> resourceStart + 0 = record 2
      ],
    );

    final mobiFile = File('${tempDir.path}/sample.mobi');
    mobiFile.writeAsBytesSync(_buildPdb('SampleMobi', [header0, compressed, coverJpeg]));

    final doc = await MobiDocumentParser.open(mobiFile.path);
    addTearDown(doc.close);

    expect(doc.format, BookFormat.mobi);
    expect(doc.metadata.title, 'MOBI6 & Beyond');
    expect(doc.metadata.authors, ['Arthur Dent']);
    expect(doc.metadata.publisher, 'Magrathea Press');
    expect(doc.metadata.description, 'Mostly harmless.');
    expect(doc.metadata.subjects, ['Sci-Fi']);
    expect(doc.metadata.coverMediaType, 'image/jpeg');
    expect(doc.metadata.coverBytes, coverJpeg);

    expect(doc.spine.length, 2);
    expect(doc.toc.single.label, 'Chapter One');
    expect(doc.toc.single.subitems.single.label, 'Sub One');
    expect(doc.resolveHref('filepos:$actualCh1Pos'), 1);

    final sec1 = await doc.readSection(1);
    final plain = SentenceSegmenter.extractPlainTextFromMarkup(
      sec1.markup,
      preferHtml: true,
    );
    expect(plain, contains('hello world! And hello again.'));
  });

  test('parses AZW3/KF8 with SKEL/FRAG/NCX and resolves kindle:pos URIs',
      () async {
    final skelHtml = utf8.encode(
      '<?xml version="1.0" encoding="utf-8"?>'
      '<html xmlns="http://www.w3.org/1999/xhtml"><body></body></html>',
    );
    const marker = '<body>';
    final insertOffset = utf8.encode(
      '<?xml version="1.0" encoding="utf-8"?>'
      '<html xmlns="http://www.w3.org/1999/xhtml"><body>',
    ).length;
    expect(ascii.decode(skelHtml).contains(marker), isTrue);
    final fragHtml = utf8.encode('<p id="p1">Hello KF8 world.</p>');
    final textRecord = (BytesBuilder()..add(skelHtml)..add(fragHtml)).takeBytes();

    // Build SKEL index at record 2 (root=2, child=3)
    final skelRecs = _buildSimpleIndex(
      tagTable: const [
        (1, 1, 0x03, 0), // numFrag
        (6, 2, 0x0C, 0), // offset, length
        (0, 0, 0, 1), // end control byte
      ],
      entries: [
        ('SKEL0000000000', 0x05, [1, 0, skelHtml.length]),
      ],
    );
    // Build FRAG index at record 4 (root=4, child=5)
    final fragRecs = _buildSimpleIndex(
      tagTable: const [
        (4, 1, 0x03, 0), // fid
        (6, 2, 0x0C, 0), // offset, length
        (0, 0, 0, 1), // end control byte
      ],
      entries: [
        (insertOffset.toString(), 0x05, [0, 0, fragHtml.length]),
      ],
    );
    // Build NCX index at record 6 (root=6, child=7, cncx=8)
    final ncxRecs = _buildSimpleIndex(
      tagTable: const [
        (3, 1, 0x03, 0), // label CNCX offset
        (4, 1, 0x0C, 0), // headingLevel
        (6, 2, 0x30, 0), // pos [fid, off]
        (0, 0, 0, 1), // end control byte
      ],
      entries: [
        ('000', 0x15, [0, 0, 0, 0]),
      ],
      cncxStrings: ['KF8 Chapter 1'],
    );

    final header0 = _buildMobiHeaderRecord(
      version: 8,
      compression: 1,
      numTextRecords: 1,
      title: 'AZW3 Sample',
      indx: 6,
      frag: 4,
      skel: 2,
      exthItems: [
        (100, utf8.encode('KF8 Author')),
      ],
    );

    final azw3File = File('${tempDir.path}/sample.azw3');
    azw3File.writeAsBytesSync(
      _buildPdb('SampleAZW3', [
        header0,
        textRecord,
        ...skelRecs,
        ...fragRecs,
        ...ncxRecs,
      ]),
    );

    final doc = await MobiDocumentParser.open(azw3File.path);
    addTearDown(doc.close);

    expect(doc.format, BookFormat.azw3);
    expect(doc.metadata.title, 'AZW3 Sample');
    expect(doc.metadata.authors, ['KF8 Author']);
    expect(doc.spine.length, 1);
    expect(doc.toc.single.label, 'KF8 Chapter 1');
    expect(doc.toc.single.href, 'kindle:pos:fid:0000:off:0000000000');
    expect(doc.resolveHref(doc.toc.single.href), 0);

    final sec0 = await doc.readSection(0);
    expect(sec0.markup, contains('Hello KF8 world.'));
  });

  test('opens combo MOBI/KF8 file via EXTH boundary as AZW3', () async {
    final mobi6Header = _buildMobiHeaderRecord(
      version: 6,
      compression: 1,
      numTextRecords: 1,
      title: 'Legacy Part',
      exthItems: [
        (121, _u32(2)), // boundary -> record 2 is KF8 header
      ],
    );
    final mobi6Text = utf8.encode('<p>Legacy MOBI6 text.</p>');

    final skelHtml = utf8.encode(
      '<?xml version="1.0" encoding="utf-8"?>'
      '<html xmlns="http://www.w3.org/1999/xhtml"><body></body></html>',
    );
    final insertOffset = utf8.encode(
      '<?xml version="1.0" encoding="utf-8"?>'
      '<html xmlns="http://www.w3.org/1999/xhtml"><body>',
    ).length;
    final fragHtml = utf8.encode('<p>Combo KF8 text.</p>');
    final kf8Text = (BytesBuilder()..add(skelHtml)..add(fragHtml)).takeBytes();
    final skelRecs = _buildSimpleIndex(
      tagTable: const [
        (1, 1, 0x03, 0),
        (6, 2, 0x0C, 0),
        (0, 0, 0, 1),
      ],
      entries: [
        ('SKEL0', 0x05, [1, 0, skelHtml.length]),
      ],
    );
    final fragRecs = _buildSimpleIndex(
      tagTable: const [
        (4, 1, 0x03, 0),
        (6, 2, 0x0C, 0),
        (0, 0, 0, 1),
      ],
      entries: [
        (insertOffset.toString(), 0x05, [0, 0, fragHtml.length]),
      ],
    );
    // Relative to boundary=2: kf8Text=1, skel=2..3, frag=4..5
    final kf8Header = _buildMobiHeaderRecord(
      version: 8,
      compression: 1,
      numTextRecords: 1,
      title: 'Combo KF8 Title',
      skel: 2,
      frag: 4,
    );

    final comboFile = File('${tempDir.path}/combo.mobi');
    comboFile.writeAsBytesSync(
      _buildPdb('Combo', [
        mobi6Header,
        mobi6Text,
        kf8Header,
        kf8Text,
        ...skelRecs,
        ...fragRecs,
      ]),
    );

    final doc = await MobiDocumentParser.open(comboFile.path);
    addTearDown(doc.close);
    expect(doc.format, BookFormat.azw3);
    expect(doc.metadata.title, 'Combo KF8 Title');
    final sec0 = await doc.readSection(0);
    expect(sec0.markup, contains('Combo KF8 text.'));
  });

  test('throws BookContentException for DRM-encrypted MOBI', () async {
    final header0 = _buildMobiHeaderRecord(
      version: 6,
      compression: 1,
      numTextRecords: 1,
      title: 'DRM Book',
      encryption: 2,
    );
    final file = File('${tempDir.path}/drm.mobi');
    file.writeAsBytesSync(_buildPdb('DRM', [header0, utf8.encode('secret')]));

    await expectLater(
      MobiDocumentParser.open(file.path),
      throwsA(isA<BookContentException>()),
    );
  });

  test('decompresses HUFF/CDIC MOBI6 and strips trailing entries', () async {
    // Minimal 1-bit Huffman code: bit 0 -> dict[0] ("Hello "), bit 1 -> dict[1] ("world!").
    // In table1 (indexed by top 8 bits):
    //   0x00..0x7F -> found=1, codeLen=1, value=0 -> code = 0 - 0 = 0
    //   0x80..0xFF -> found=1, codeLen=1, value=2 -> code = 2 - 1 = 1
    final huff = Uint8List(24 + 256 * 4 + 32 * 8);
    final hbd = ByteData.sublistView(huff);
    huff.setRange(0, 4, ascii.encode('HUFF'));
    hbd.setUint32(8, 24);
    hbd.setUint32(12, 24 + 256 * 4);
    for (var i = 0; i < 128; i++) {
      hbd.setUint32(24 + i * 4, (0 << 8) | 0x80 | 1);
    }
    for (var i = 128; i < 256; i++) {
      hbd.setUint32(24 + i * 4, (2 << 8) | 0x80 | 1);
    }

    // CDIC header length=16, numEntries=2, codeLength=1
    final entry0 = utf8.encode('<p>Hello ');
    final entry1 = utf8.encode('world!</p>');
    final cdicData = BytesBuilder()
      ..add(_u16(4)) // offset of entry 0
      ..add(_u16(4 + 2 + entry0.length)) // offset of entry 1
      ..add(_u16(0x8000 | entry0.length))
      ..add(entry0)
      ..add(_u16(0x8000 | entry1.length))
      ..add(entry1);
    final cdicHeader = Uint8List(16);
    final cbd = ByteData.sublistView(cdicHeader);
    cdicHeader.setRange(0, 4, ascii.encode('CDIC'));
    cbd.setUint32(4, 16);
    cbd.setUint32(8, 2);
    cbd.setUint32(12, 1);
    final cdic = (BytesBuilder()..add(cdicHeader)..add(cdicData.takeBytes())).takeBytes();

    // Compressed bits: 0 (dict[0]), 1 (dict[1]) => 0b01xxxxxx (1 byte = 0x40), wait:
    // bitLength is 8, so put 4 symbols: 0,1,0,1? Wait: avoid extra trailing bits
    // by encoding 8 identical 1-bit symbols? Even simpler: use 8-bit fixed code!
    // Reconfigure table1 so every byte value decodes via 8-bit code to 0 or 1.
    for (var i = 0; i < 256; i++) {
      final sym = i; // value - i == 0 or 1
      final target = sym == 0 ? 0 : 1;
      hbd.setUint32(24 + i * 4, ((i + target) << 8) | 0x80 | 8);
    }
    // Text bytes [0x00, 0x01] -> "<p>Hello world!</p>", followed by multibyte
    // overlap byte [0x00] (1 byte stripped last) and trailing entry
    // [0xDE, 0xAD, 0x83] (varlen=3 stripped first, matching mobi.js order).
    final textWithTrailing = Uint8List.fromList([0x00, 0x01, 0x00, 0xDE, 0xAD, 0x83]);

    final header0 = _buildMobiHeaderRecord(
      version: 6,
      compression: 17480,
      numTextRecords: 1,
      title: 'HuffBook',
      huffcdic: 2,
      numHuffcdic: 2,
      trailingFlags: 0x03, // multibyte (bit 0) + 1 trailing entry (bit 1)
    );

    final file = File('${tempDir.path}/huff.mobi');
    file.writeAsBytesSync(_buildPdb('HuffBook', [header0, textWithTrailing, huff, cdic]));

    final doc = await MobiDocumentParser.open(file.path);
    addTearDown(doc.close);
    final sec0 = await doc.readSection(0);
    expect(
      SentenceSegmenter.extractPlainTextFromMarkup(sec0.markup, preferHtml: true),
      'Hello world!',
    );
  });
}
