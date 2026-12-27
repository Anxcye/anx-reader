import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/models/chapter_split_presets.dart';
import 'package:anx_reader/service/convert_to_epub/txt/convert_from_txt.dart';
import 'package:charset/charset.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('default chapter split pattern', () {
    final pattern = getDefaultChapterSplitRule().buildRegExp();

    test('matches headings with trailing ASCII whitespace', () {
      expect(pattern.hasMatch('第一章 '), isTrue);
      expect(pattern.hasMatch('第二章  '), isTrue);
    });

    test('matches headings with trailing ideographic whitespace', () {
      expect(pattern.hasMatch('第三章　'), isTrue);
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
  });
}
