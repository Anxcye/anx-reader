import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/chapter_split_presets.dart';
import 'package:anx_reader/models/chapter_split_rule.dart';
import 'package:anx_reader/service/convert_to_epub/txt/convert_from_txt.dart';
import 'package:archive/archive.dart';
import 'package:charset/charset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:html/parser.dart' as html_parser;

class _TempPaths extends PathProviderPlatform {
  _TempPaths(this.root);
  final String root;
  @override
  Future<String> getTemporaryPath() async => root;
}

// Use raw code units: the charset package's UTF-16 *encoder* replaces
// supplementary Unicode characters before writing its test fixture.
List<int> _utf16Fixture(String text,
    {required bool littleEndian, bool bom = false}) {
  final bytes = <int>[];
  if (bom) bytes.addAll(littleEndian ? [0xff, 0xfe] : [0xfe, 0xff]);
  for (final code in text.codeUnits) {
    if (littleEndian) {
      bytes.addAll([code & 0xff, code >> 8]);
    } else {
      bytes.addAll([code >> 8, code & 0xff]);
    }
  }
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('default chapter split pattern', () {
    final pattern = findBuiltinChapterSplitRuleById(kDefaultChapterSplitRuleId)!
        .buildRegExp();

    test('matches headings with trailing ASCII whitespace', () {
      expect(pattern.hasMatch('第一章 '), isTrue);
      expect(pattern.hasMatch('第二章  '), isTrue);
    });

    test('matches headings with trailing ideographic whitespace', () {
      expect(pattern.hasMatch('第三章　'), isTrue);
    });

    test('matches abbreviated chap headings', () {
      expect(pattern.hasMatch('chap 3. another life'), isTrue);
      expect(pattern.hasMatch('Chap. 4'), isTrue);
      expect(pattern.hasMatch('Chapter 12: The Journey'), isTrue);
      expect(pattern.hasMatch('　CHAP.　IV — A Storm'), isTrue);
    });

    test('keeps chap in prose and longer words out of the table of contents',
        () {
      for (final text in [
        'He was a kind chap.',
        'See chap 3 for details.',
        'chap in a blue coat',
        'Chap. 4th edition',
        'chaperone',
        'Chapel 5',
        'chapters 3–4',
      ]) {
        expect(pattern.hasMatch(text), isFalse, reason: text);
      }
    });

    test('keeps full Chinese and English heading formats', () {
      for (final text in [
        '第十二卷 风云再起',
        '卷二 起点',
        '第3章 追寻',
        'Chapter One',
        'CHAPTER. 12: Dawn',
        'Book 1 - Dawn of Era',
        'Vol. 2 A new world',
        'Volume 3',
        'bk 4 - outside sample',
      ]) {
        expect(pattern.hasMatch(text), isTrue, reason: text);
      }
    });
  });

  group('readFileWithEncoding', () {
    late Directory tempDir;

    setUp(() => tempDir = Directory.systemTemp.createTempSync('anx-txt-test-'));
    tearDown(() => tempDir.deleteSync(recursive: true));

    String read(List<int> bytes) {
      final file = File('${tempDir.path}/book.txt')..writeAsBytesSync(bytes);
      return readFileWithEncoding(file);
    }

    const accentedTexts = {
      'Vietnamese': 'Tất cả mọi người sinh ra đều được tự do và bình đẳng về '
          'nhân phẩm và quyền.',
      'Czech': 'Všichni lidé rodí se svobodní a sobě rovní co do důstojnosti '
          'a práv.',
      'Hungarian': 'Minden emberi lény szabadon születik és egyenlő méltósága '
          'és joga van.',
      'Swedish': 'Alla människor äro födda fria och lika i värde och '
          'rättigheter.',
    };

    accentedTexts.forEach((language, text) {
      test('reads $language UTF-8 text', () {
        expect(read(utf8.encode(text)), text);
      });
    });

    test('reads Chinese text in UTF-8 and GBK', () {
      const text = '第一章 人人生而自由，在尊严和权利上一律平等。';
      expect(read(utf8.encode(text)), text);
      expect(read(gbk.encode(text)), text);
    });

    const mixed = 'Chapter 1 — Áéîõü, 字詞, العربية, 😀';
    const asciiHeavy = 'Chapter 1\r\nA mixed-language book. Café!';
    test('preserves UTF-8 BOM text, CRLF and Unicode code points', () {
      expect(read([0xef, 0xbb, 0xbf, ...utf8.encode(mixed)]), mixed);
      expect(read(utf8.encode('')), '');
      expect(read(utf8.encode(asciiHeavy)), asciiHeavy);
    });

    test('honors UTF-16LE and UTF-16BE BOM with multilingual text', () {
      expect(read(_utf16Fixture(mixed, littleEndian: true, bom: true)), mixed);
      expect(read(_utf16Fixture(mixed, littleEndian: false, bom: true)), mixed);
    });

    test('detects ASCII-heavy UTF-16LE and UTF-16BE without BOM', () {
      expect(read(_utf16Fixture(asciiHeavy, littleEndian: true)), asciiHeavy);
      expect(read(_utf16Fixture(asciiHeavy, littleEndian: false)), asciiHeavy);
    });

    test('honors UTF-32 BOM and detects ASCII-heavy unmarked UTF-32', () {
      const encoder = Utf32Encoder();
      expect(read(encoder.encodeUtf32Le(mixed, true)), mixed);
      expect(read(encoder.encodeUtf32Be(mixed, true)), mixed);
      expect(read(encoder.encodeUtf32Le(asciiHeavy)), asciiHeavy);
      expect(read(encoder.encodeUtf32Be(asciiHeavy)), asciiHeavy);
    });

    test('rejects embedded NUL that is not an encoded text pattern', () {
      expect(() => read(utf8.encode('abc\u0000def')), throwsFormatException);
      expect(() => read([0xff, 0xfe, 0x41]), throwsFormatException);
      expect(() => read([0x00, 0x00, 0xfe, 0xff, 0x41]), throwsFormatException);
    });

    test('TXT to EPUB applies chap only for the default split rule', () async {
      final previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TempPaths(tempDir.path);
      addTearDown(() => PathProviderPlatform.instance = previousPaths);
      SharedPreferences.setMockInitialValues({});
      final prefs = Prefs();
      await prefs.initPrefs();
      final txt = File('${tempDir.path}/headings.txt')
        ..writeAsStringSync('第一章 引言\r\nHe was a kind chap.\r\n'
            'chap 3. another life\r\nSee chap 3 for details.\r\n'
            'Chap. 4\r\nLast line.');

      Future<List<(String, String)>> convert() async {
        final epub = await convertFromTxt(txt);
        final archive = ZipDecoder().decodeBytes(await epub.readAsBytes());
        // The converter numbers XHTML files in reading order. ZIP entry
        // order depends on the filesystem.
        final count =
            archive.files.where((f) => f.name.endsWith('.xhtml')).length;
        return List.generate(count, (index) {
          final file = archive.findFile('OEBPS/xhtml/$index.xhtml')!;
          final doc = html_parser.parse(utf8.decode(file.content));
          return (
            doc.querySelector('h1')!.text,
            doc.querySelectorAll('p').map((p) => p.text).join('\n')
          );
        });
      }

      expect(await convert(), [
        ('第一章 引言', 'He was a kind chap.'),
        ('chap 3. another life', 'See chap 3 for details.'),
        ('Chap. 4', 'Last line.'),
      ]);
      prefs.saveCustomChapterSplitRule(const ChapterSplitRule(
        id: 'fixture',
        name: 'Chinese only',
        pattern: r'^第.+章 .+$',
        samples: ['第一章 引言'],
      ));
      prefs.selectChapterSplitRule('fixture');
      expect(await convert(), [
        (
          '第一章 引言',
          'He was a kind chap.\nchap 3. another life\n'
              'See chap 3 for details.\nChap. 4\nLast line.'
        ),
      ]);
    });

    test('actual TXT-to-EPUB conversion preserves text and escapes XHTML',
        () async {
      final previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TempPaths(tempDir.path);
      addTearDown(() => PathProviderPlatform.instance = previousPaths);
      SharedPreferences.setMockInitialValues({});
      await Prefs().initPrefs();
      const body =
          'Tất cả mọi người tự do & bình đẳng. Minden lény szabad. العربية 😀';
      final txt = File('${tempDir.path}/mixed-fixture.txt');
      for (final bytes in [
        utf8.encode('Chapter 1\r\n$body'),
        _utf16Fixture('Chapter 1\r\n$body', littleEndian: true, bom: true),
      ]) {
        await txt.writeAsBytes(bytes);
        final epub = await convertFromTxt(txt);
        final archive = ZipDecoder().decodeBytes(await epub.readAsBytes());
        expect(archive.findFile('META-INF/container.xml'), isNotNull);
        final chapter = archive.findFile('OEBPS/xhtml/0.xhtml')!;
        final xhtml = utf8.decode(chapter.content);
        expect(xhtml, contains('xmlns="http://www.w3.org/1999/xhtml"'));
        expect(xhtml, isNot(contains('\u0000')));
        expect(xhtml, contains('&amp;'));
        final doc = html_parser.parse(xhtml);
        expect(doc.querySelectorAll('h1').single.text, 'Chapter 1');
        expect(doc.querySelectorAll('p').single.text, body);
      }
    });
  });
}
