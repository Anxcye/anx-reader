import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/chapter_split_presets.dart';
import 'package:anx_reader/service/convert_to_epub/txt/convert_from_txt.dart';
import 'package:anx_reader/service/convert_to_epub/txt/smart_chapter_splitter.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TempPaths extends PathProviderPlatform {
  _TempPaths(this.root);
  final String root;
  @override
  Future<String> getTemporaryPath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SmartChapterSplitter.detectLanguage', () {
    test('detects Chinese, Japanese, Korean, and English', () {
      expect(
        SmartChapterSplitter.detectLanguage('第一章 少年出山，踏上漫漫征途。'),
        DetectedTxtLanguage.zh,
      );
      expect(
        SmartChapterSplitter.detectLanguage('第1話 異世界へ旅立つ朝だった。'),
        DetectedTxtLanguage.ja,
      );
      expect(
        SmartChapterSplitter.detectLanguage('12화 재회\n그가 천천히 고개를 들었다.'),
        DetectedTxtLanguage.ko,
      );
      expect(
        SmartChapterSplitter.detectLanguage('Chapter 1: The Beginning\nOnce upon a time.'),
        DetectedTxtLanguage.other,
      );
    });
  });

  group('SmartChapterSplitter.parseFlexibleNumber', () {
    test('parses Arabic, full-width, colloquial 两, uppercase, and positional CJK numerals', () {
      expect(SmartChapterSplitter.parseFlexibleNumber('42'), 42);
      expect(SmartChapterSplitter.parseFlexibleNumber('１２'), 12);
      expect(SmartChapterSplitter.parseFlexibleNumber('十'), 10);
      expect(SmartChapterSplitter.parseFlexibleNumber('十二'), 12);
      expect(SmartChapterSplitter.parseFlexibleNumber('二十'), 20);
      expect(SmartChapterSplitter.parseFlexibleNumber('两百一十八'), 218);
      expect(SmartChapterSplitter.parseFlexibleNumber('一百零五'), 105);
      expect(SmartChapterSplitter.parseFlexibleNumber('一〇五'), 105);
      expect(SmartChapterSplitter.parseFlexibleNumber('拾贰'), 12);
      expect(SmartChapterSplitter.parseFlexibleNumber('一万零三'), 10003);
    });
  });

  group('SmartChapterSplitter Chinese rules', () {
    const splitter = SmartChapterSplitter();

    test('distinguishes strong chapter units from prose measure words and builds 2-level volume TOC', () {
      const text = '''
楔子 序幕
故事开始于一个冬夜。

第一卷 风起云涌
第一章 天地初开
第一封信。
第四本书记载着锤法，来自孙家，可惜用处不大。
第一节课下课，他看了眼座位，还是空的。
第二节下课，他去找班主任请了假。
第一回有这样的几句《后记》：
第二回，对于第三篇，又有这样的《后记》两段：

第二章 暗流涌动
--------
场景切换后的正文，不应成为独立目录项。

第两百一十八章 破晓
黎明将至。

第二卷 决战
第219章 终局
尘埃落定。

番外 岁末絮语
后来的故事。
''';
      final sections = splitter.split(text, fallbackTitle: 'Test');

      expect(
        sections.map((s) => (s.title, s.level)).toList(),
        [
          ('楔子 序幕', 2),
          ('第一卷 风起云涌', 1),
          ('第一章 天地初开', 2),
          ('第二章 暗流涌动', 2),
          ('第两百一十八章 破晓', 2),
          ('第二卷 决战', 1),
          ('第219章 终局', 2),
          ('番外 岁末絮语', 2),
        ],
      );

      // Measure-word prose stays in chapter 1 body.
      final ch1 = sections.firstWhere((s) => s.title == '第一章 天地初开');
      expect(ch1.content, contains('第一封信。'));
      expect(ch1.content, contains('第四本书记载着锤法'));

      // Scene break prose after -------- is merged into chapter 2 body.
      final ch2 = sections.firstWhere((s) => s.title == '第二章 暗流涌动');
      expect(ch2.content, contains('场景切换后的正文'));
    });

    test('filters isolated non-sequential false-positive numbered headings in Chinese', () {
      const text = '''
第一章 启程
正文内容一。

第二章 相遇
正文内容二。
第99章 只是人物口中提到的无关编号
继续正文内容二。

第三章 离别
正文内容三。
''';
      final sections = splitter.split(text, fallbackTitle: 'SeqTest');
      expect(
        sections.map((s) => s.title).toList(),
        ['第一章 启程', '第二章 相遇', '第三章 离别'],
      );
      expect(sections[1].content, contains('第99章'));
    });

    test('sub-splits only an oversized chapter without discarding the rest of the TOC', () {
      final smallSplitter = const SmartChapterSplitter(
        maxSingleChapterChars: 300,
        fallbackParagraphsPerChapter: 2,
      );
      final bigBody = List.generate(
        6,
        (i) => '这是超长章节中的第${i + 1}段文字，用来测试只对超长章节进行局部二次切分，而不会丢弃整本书其余正常章节的目录结构。',
      ).join('\n');

      final text = '''
第一章 正常章节一
短正文。

第二章 超长章节
$bigBody

第三章 正常章节三
短正文。
''';
      final sections = smallSplitter.split(text, fallbackTitle: 'BigTest');
      expect(sections.first.title, '第一章 正常章节一');
      expect(sections.last.title, '第三章 正常章节三');
      expect(sections.length, greaterThan(3));
      expect(sections.any((s) => s.title == '第二章 超长章节'), isTrue);
      expect(sections.any((s) => s.title == '第二章 超长章节 (2)'), isTrue);
    });

    test('extracts 2-level volume and essay TOC from explicit inline 目录 blocks', () {
      const text = '''
书名：鲁迅选集
作者：鲁迅

坟

目录
　　题记
　　科学史教篇
　　摩罗诗力说

题记①
将这些体式上截然不同的东西集合起来。

科学史教篇
盖人群进化之理。

摩罗诗力说
人有读古国文化史者。

热风

目录
　　“一是之学说”
　　随感录二十五

“一是之学说”
我从《学灯》上看见。

随感录二十五
现在的青年最要紧的是行。
''';
      final sections = splitter.split(text, fallbackTitle: '鲁迅选集');
      expect(
        sections.map((s) => (s.title, s.level)).toList(),
        [
          ('坟', 1),
          ('题记①', 2),
          ('科学史教篇', 2),
          ('摩罗诗力说', 2),
          ('热风', 1),
          ('“一是之学说”', 2),
          ('随感录二十五', 2),
        ],
      );
      expect(sections[1].content, contains('将这些体式上截然不同的东西'));
      expect(sections[5].content, contains('我从《学灯》上看见'));
    });

    test('supports decorative ☆ prefix, JJWXC sentence-summary chapters, multi-char CJK bare numerals, and dotted N.M parts', () {
      const starText = '''
☆、第一章
星标前缀第一章正文。

☆、第二章 启程
星标前缀第二章正文。
''';
      expect(
        splitter.split(starText, fallbackTitle: 'Star').map((s) => s.title).toList(),
        ['☆、第一章', '☆、第二章 启程'],
      );

      const summaryText = '''
第1章 初遇:从今天开始新的旅程。
正文一。

第2章 同行:我们终将抵达终点。
正文二。
''';
      expect(
        splitter.split(summaryText, fallbackTitle: 'Summary').map((s) => s.title).toList(),
        ['第1章 初遇:从今天开始新的旅程。', '第2章 同行:我们终将抵达终点。'],
      );

      const cjkBareText = '''
二十、风起
正文二十。

二十一、云涌
正文二十一。

二十二、落幕
正文二十二。
''';
      expect(
        splitter.split(cjkBareText, fallbackTitle: 'Bare').map((s) => s.title).toList(),
        ['二十、风起', '二十一、云涌', '二十二、落幕'],
      );

      const hundredBareText = '''
一百、颁奖典礼
正文一百。

一百零一、尾声
正文一百零一。
''';
      expect(
        splitter.split(hundredBareText, fallbackTitle: 'Hundred').map((s) => s.title).toList(),
        ['一百、颁奖典礼', '一百零一、尾声'],
      );

      const dottedText = '''
3.1
第一小节正文。

3.2
第二小节正文。

3.3
第三小节正文。
''';
      expect(
        splitter.split(dottedText, fallbackTitle: 'Dotted').map((s) => s.title).toList(),
        ['3.1', '3.2', '3.3'],
      );
    });
  });

  group('SmartChapterSplitter Japanese, Korean, and English rules', () {
    const splitter = SmartChapterSplitter();

    test('splits Japanese chapters and rejects sentence-ending lines', () {
      const text = '''
プロローグ
物語の始まり。

第1話 異世界へ
彼は静かに歩き出した。
第9話の出来事を思い出した。

第2話 最初の街
街は賑わっていた。

あとがき
お読みいただきありがとうございました。
''';
      final sections = splitter.split(text, fallbackTitle: 'JaBook');
      expect(
        sections.map((s) => s.title).toList(),
        ['プロローグ', '第1話 異世界へ', '第2話 最初の街', 'あとがき'],
      );
    });

    test('splits Korean chapters with sequence filtering and keeps prologue', () {
      const text = '''
프롤로그
이야기가 시작된다.

1화 만남
그가 문을 열었다.
남은 기회 3회
3장 남았다.

2화 재회
오랜만이었다.

3화 약속
다시 만나기로 했다.
''';
      final sections = splitter.split(text, fallbackTitle: 'KoBook');
      expect(
        sections.map((s) => s.title).toList(),
        ['프롤로그', '1화 만남', '2화 재회', '3화 약속'],
      );
      expect(sections[1].content, contains('남은 기회 3회'));
      expect(sections[1].content, contains('3장 남았다.'));
    });

    test('splits English volumes and chapters with 2-level hierarchy', () {
      const text = '''
Prologue
Before the dawn.

Book 1: The Awakening
Chapter 1: Shadows
It was a dark night.

Chapter 2: Light
Morning arrived.

Book 2: The Reckoning
Chapter 3: Finale
The end.
''';
      final sections = splitter.split(text, fallbackTitle: 'EnBook');
      expect(
        sections.map((s) => (s.title, s.level)).toList(),
        [
          ('Prologue', 2),
          ('Book 1: The Awakening', 1),
          ('Chapter 1: Shadows', 2),
          ('Chapter 2: Light', 2),
          ('Book 2: The Reckoning', 1),
          ('Chapter 3: Finale', 2),
        ],
      );
    });

    test('falls back to paragraph chunking when no headings exist', () {
      final chunkSplitter = const SmartChapterSplitter(
        fallbackParagraphsPerChapter: 3,
      );
      final text = List.generate(7, (i) => 'Plain paragraph number $i.').join('\n');
      final sections = chunkSplitter.split(text, fallbackTitle: 'NoHeadings');
      expect(sections.length, 3);
      expect(sections.map((s) => s.title).toList(), ['No.1', 'No.2', 'No.3']);
    });

    test('bounds fallback chunks by character limit even with few or single giant paragraphs', () {
      final charBounded = const SmartChapterSplitter(
        fallbackParagraphsPerChapter: 100,
        maxFallbackChunkChars: 120,
      );
      // Single giant paragraph with no newlines, containing Chinese sentences.
      final singleGiant = List.generate(
        10,
        (i) => '这是第${i + 1}句比较长的中文测试正文内容。',
      ).join();
      final sections = charBounded.split(singleGiant, fallbackTitle: 'Giant');
      expect(sections.length, greaterThan(1));
      for (final s in sections) {
        expect(s.content.length, lessThanOrEqualTo(120));
      }
      expect(sections.map((s) => s.content).join(), singleGiant);
    });
  });

  group('SmartChapterSplitter preset & convertFromTxt integration', () {
    late Directory tempDir;

    setUp(() => tempDir = Directory.systemTemp.createTempSync('anx-smart-txt-'));
    tearDown(() => tempDir.deleteSync(recursive: true));

    test('preset sample evaluation matches valid headings and rejects measure-word prose', () {
      final smartRule = findBuiltinChapterSplitRuleById(kSmartChapterSplitRuleId);
      expect(smartRule, isNotNull);
      expect(smartRule!.isSmartStrategy, isTrue);

      final eval = smartRule.evaluateSamples();
      expect(eval.isValid, isTrue);
      final bySample = {
        for (final item in eval.sampleMatches) item.sample: item.isMatch,
      };
      expect(bySample['第两百一十八章 破晓'], isTrue);
      expect(bySample['第一卷 风起云涌'], isTrue);
      expect(bySample['番外 岁末絮语'], isTrue);
      expect(bySample['Chapter 12: The Journey'], isTrue);
      expect(bySample['第1話 異世界へ'], isTrue);
      expect(bySample['12화 재회'], isTrue);
      expect(eval.sampleMatches.every((item) => item.isMatch), isTrue);

      final proseEval = smartRule.evaluateSamples(
        overrideSamples: ['第一封信。', '第四本书记载着锤法'],
      );
      expect(proseEval.isValid, isTrue);
      final proseBySample = {
        for (final item in proseEval.sampleMatches) item.sample: item.isMatch,
      };
      expect(proseBySample['第一封信。'], isFalse);
      expect(proseBySample['第四本书记载着锤法'], isFalse);
    });

    test('smart strategy is first and active by default, and convertFromTxt writes nested NCX TOC', () async {
      final previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TempPaths(tempDir.path);
      addTearDown(() => PathProviderPlatform.instance = previousPaths);
      SharedPreferences.setMockInitialValues({});
      final prefs = Prefs();
      await prefs.initPrefs();
      expect(builtinChapterSplitRules.first.id, kSmartChapterSplitRuleId);
      expect(getDefaultChapterSplitRule().id, kSmartChapterSplitRuleId);
      expect(prefs.activeChapterSplitRule.id, kSmartChapterSplitRuleId);

      final txt = File('${tempDir.path}/《测试书》作者：测试.txt')
        ..writeAsStringSync('''
第一卷 起始
第一章 初见
第一封信。

第二章 告别
正文二。
''');
      final epub = await convertFromTxt(txt);
      final archive = ZipDecoder().decodeBytes(await epub.readAsBytes());
      final ncxEntry = archive.findFile('OEBPS/toc.ncx')!;
      final ncx = utf8.decode(ncxEntry.content);

      // Volume navPoint wraps its child chapter navPoints.
      expect(ncx, contains('<text>第一卷 起始</text>'));
      expect(ncx, contains('<text>第一章 初见</text>'));
      expect(ncx, contains('<text>第二章 告别</text>'));
      expect(ncx, isNot(contains('第一封信')));
      // Verify nested indentation (level 2 chapter inside level 1 volume).
      expect(
        RegExp(r'<text>第一卷 起始</text>[\s\S]*?<navPoint[^>]*>\s*<navLabel><text>第一章 初见</text>')
            .hasMatch(ncx),
        isTrue,
      );
    });
  });
}
