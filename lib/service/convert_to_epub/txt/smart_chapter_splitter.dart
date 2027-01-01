import 'package:anx_reader/service/convert_to_epub/section.dart';

/// Detected primary script/language of a plain-text book for choosing
/// chapter heading heuristics.
enum DetectedTxtLanguage {
  zh,
  ja,
  ko,
  other,
}

class _SmartChapter {
  _SmartChapter({
    required this.title,
    required this.content,
    required this.isVolume,
    required this.detected,
  });

  final String title;
  String content;
  final bool isVolume;
  final bool detected;
}

class _HeadingCandidate {
  const _HeadingCandidate({
    required this.lineIndex,
    required this.title,
    required this.isVolume,
  });

  final int lineIndex;
  final String title;
  final bool isVolume;
}

class _HeadingSeries {
  const _HeadingSeries({
    required this.key,
    required this.number,
  });

  final String key;
  final int number;
}

/// Multi-language, multi-tier chapter splitter for TXT-to-EPUB conversion.
///
/// Key properties:
/// - Automatically detects script (`zh`, `ja`, `ko`, `other`) to apply
///   language-appropriate heading rules.
/// - Splits Chinese chapter units into strong units (`章/节/回/讲/篇/话`) and
///   weak measure-word units (`卷/本/册/部/集/封`) that require a separator or
///   end-of-line so prose like "第一封信" or "第四本书记载着..." is not split.
/// - Applies sequence continuity filtering to suppress stray numbered prose
///   lines when surrounding chapters form a numbered sequence.
/// - Merges heading-less scene-break segments (e.g. after `--------`) back into
///   the preceding detected chapter instead of creating bogus TOC entries.
/// - Sub-splits individually oversized chapters rather than discarding the
///   entire book's table of contents.
/// - Emits 2-level [Section] hierarchy (`level = 1` for volumes, `level = 2`
///   for chapters) when volume headings are present.
class SmartChapterSplitter {
  const SmartChapterSplitter({
    this.maxSingleChapterChars = 100000,
    this.fallbackParagraphsPerChapter = 100,
    this.maxFallbackChunkChars = 25000,
  });

  final int maxSingleChapterChars;
  final int fallbackParagraphsPerChapter;
  final int maxFallbackChunkChars;

  // Full CJK numeral set: simplified, traditional, colloquial 两/兩, and
  // formal uppercase financial numerals 壹贰叁...
  static const String _cjkDigits =
      '零〇一二两兩三四五六七八九十壹贰貳叁叄參肆伍陆陸柒捌玖拾0-9０-９';
  static const String _cjkUnits = '百千万萬佰仟';
  static const String _cjkNumberChars = '$_cjkDigits$_cjkUnits';

  static const String _zhStrongUnits = '章节節回讲講篇话話';
  static const String _zhWeakVolumeUnits = '卷本册冊部集封';
  static const String _zhSeparators = r'：:、，, 　\(\)（）【】\[\]\-—–·\.．';
  static const String _zhDecorPrefix = r'(?:[☆★◆◇●○◎※✿❀■□▪▫•·]+[ \t　、.:：]*)?';

  static const String _enPrefaceKeywords =
      'Prologue|Epilogue|Introduction|Foreword|Preface|Afterword';
  static const String _zhPrefaceKeywords =
      '楔子|前言|简介|引言|序言|序章|序幕|终章|終章|尾声|尾聲|总论|總論|概论|概論|后记|後記|番外篇?|外传|外傳|附录|附錄';
  static const String _jaPrefaceKeywords =
      'プロローグ|エピローグ|序章|終章|幕間|間章|断章|閑話|番外編?|外伝|まえがき|はしがき|あとがき';
  static const String _koPrefaceKeywords =
      r'프롤로그|에필로그|(?:외전|번외)편?|작가[ \t　]*후기';

  // Valid Roman numerals (I..MMMCMXCIX, plus clock-style IIII). The positive
  // lookahead ensures at least one numeral letter is matched while rejecting
  // ordinary words made of Roman letters such as "did", "ill", or "mild".
  static const String _romanNumeral =
      r'(?=[IVXLCDM])M{0,3}(?:CM|CD|D?C{0,3})(?:XC|XL|L?X{0,3})(?:IX|IV|V?I{0,4})';

  static const String _enWordNumeral =
      r'(?:One|Two|Three|Four|Five|Six|Seven|Eight|Nine|Ten|'
      r'Eleven|Twelve|Thirteen|Fourteen|Fifteen|Sixteen|Seventeen|Eighteen|Nineteen|'
      r'(?:Twenty|Thirty|Forty|Fifty|Sixty|Seventy|Eighty|Ninety)'
      r'(?:[\- ](?:One|Two|Three|Four|Five|Six|Seven|Eight|Nine))?)';

  // Volume detection patterns for 2-level TOC hierarchy.
  static final RegExp _zhVolumeRegex = RegExp(
    '^第[ 　]*[$_cjkNumberChars]+[ 　$_cjkNumberChars]*(?:卷|本|册|冊|部|集)'
    '(?:[$_zhSeparators].*)?\$'
    '|^卷[ 　]*[$_cjkNumberChars]+(?:[$_zhSeparators].*)?\$',
  );
  static final RegExp _enVolumeRegex = RegExp(
    r'^(?:(?:Part|Volume|Book|Vol)[ \t　]+|Vol\.[ \t　]*)'
    '(?:\\d+|$_romanNumeral)'
    r'(?:$|[:.\-–— \t　])',
    caseSensitive: false,
  );
  static final RegExp _jaVolumeRegex = RegExp(
    '^第[ 　]*[$_cjkNumberChars]+[ 　]*(?:部|巻|編)',
  );
  static final RegExp _koVolumeRegex = RegExp(
    r'^(?:제[ \t　]*)?\d{1,4}[ \t　]*(?:권|부)(?:[ \t　.:：\-–—].*)?$',
  );

  // ---- Chinese heading tiers ----
  static final RegExp _zhTier1 = RegExp(
    '^$_zhDecorPrefix('
    // 第N + strong unit (title may attach directly, e.g. 第一章天地初开)
    '第[ 　$_cjkDigits][ 　$_cjkNumberChars]*[$_zhStrongUnits](?:[$_zhSeparators 0-9]*[^\\n]{0,60})?'
    '|'
    // 第N + weak/measure-word unit (must be followed by separator or EOL)
    '第[ 　$_cjkDigits][ 　$_cjkNumberChars]*[$_zhWeakVolumeUnits](?:[$_zhSeparators][^\\n]{0,50})?'
    '|'
    // 卷N + separator/EOL
    '卷[ 　]*[$_cjkDigits][$_cjkNumberChars]*(?:[$_zhSeparators][^\\n]{0,50})?'
    '|'
    // Preface / epilogue / extra keywords
    '(?:$_zhPrefaceKeywords)(?:[$_zhSeparators][^\\n]{0,50})?'
    '|'
    // English chapter/volume headings embedded in Chinese texts
    '(?:(?:chapter|chap|vol)\\.[ \\t　]*|(?:chapter|chap|part|volume|vol|book)[ \\t　]+)'
    '(?:\\d{1,5}(?:\\.\\d{1,4})?|$_romanNumeral)'
    r'(?:[:：.\-–—][ \t　]*[^\n]{0,50}|[ \t　]+[^\n]{0,50})?'
    r')$',
    caseSensitive: false,
  );

  static final RegExp _zhTier2 = RegExp(
    '^$_zhDecorPrefix('
    // Bare CJK numeral (including multi-char numbers like 二十一 / 一百零八) with separator
    '[一二三四五六七八九十两兩][零〇一二两兩三四五六七八九十百千万萬]{0,6}'
    r'[：:、 　]+[^\n]{1,50}'
    '|'
    // Numeric heading, e.g. 001 初遇 / 17. 长标题 (rejects dates like 2024.3.1)
    r'\d{1,4}(?:[ \t　.、，,:：\-–—]+(?![\d])[^\n]{1,55})?'
    '|'
    // Two-part dotted episode numbering, e.g. 3.1 / 3.2 (rejects 4-digit years)
    r'\d{1,3}\.\d{1,3}(?:[ \t　:：\-–—]+[^\n]{1,45})?'
    r')$',
  );

  // ---- Japanese heading tiers ----
  static const String _jaNumeral = '0-9０-９〇零一二三四五六七八九十百千';
  static const String _jaTitleSep = r'[ \t　.．:：・、,，「『（(【\-－―—~〜]';

  static final RegExp _jaTier1 = RegExp(
    '^('
    '(?:第[ \\t　]*[$_jaNumeral]{1,6}|[0-9０-９]{1,4})[ \\t　]*(?:章|話|回|節|部|巻|幕|編|篇|夜)(?:$_jaTitleSep[^\\n]{0,48})?'
    '|'
    '第[$_jaNumeral]{1,6}の[^\\n]{1,4}'
    '|'
    '(?:$_jaPrefaceKeywords)(?:[$_jaNumeral]{1,6})?(?:$_jaTitleSep[^\\n]{0,48})?'
    '|'
    '(?:(?:chapter|chap|vol)\\.[ \\t　]*|(?:chapter|chap|part|volume|vol|book|episode)[ \\t　]+)'
    '(?:\\d{1,5}(?:\\.\\d{1,4})?|$_romanNumeral)'
    r'(?:[:：.\-–—][ \t　]*[^\n]{0,50}|[ \t　]+[^\n]{0,50})?'
    '|'
    '(?:$_enPrefaceKeywords)(?:[:.\\-–— \\t　]+[^\\n]{0,50})?'
    r')$',
    caseSensitive: false,
  );

  static final RegExp _jaTier2 = RegExp(
    '^('
    '[$_jaNumeral]{1,6}(?:[ \\t　.．:：、,，)）]+(?![ \\t　.．:：、,，)）$_jaNumeral])[^\\n]{0,40})?'
    '|'
    '[（(【［][$_jaNumeral]{1,6}[）)】］](?:$_jaTitleSep[^\\n]{0,40})?'
    '|'
    '(?:$_jaPrefaceKeywords|$_enPrefaceKeywords)(?:$_jaTitleSep[^\\n]{0,48})?'
    r')$',
    caseSensitive: false,
  );

  // ---- Korean heading tiers ----
  static const String _koTitleSuffix = r'(?:[ \t　.:\-–—)\]][^\n]{0,48})?';
  static const String _koPrefixChar = r'''[^\n"'“”‘’「」『』:：\[\]【】]''';

  static final RegExp _koTier1 = RegExp(
    '^('
    '(?:$_koPrefixChar{1,30}?[ \\t　]+|$_koPrefixChar{0,30}?\\d{1,4}[ \\t　]*(?:권|부)[ \\t　]*[:：][ \\t　]*)?'
    r'#?(?:제[ \t　]*)?\d{1,4}[ \t　]*(?:회차|화|장|회|편)'
    '$_koTitleSuffix'
    '|'
    '(?:(?:chapter|chap|vol)\\.[ \\t　]*|(?:episode|chapter|chap|part|volume|vol|book)[ \\t　]+)'
    '(?:\\d{1,5}(?:\\.\\d{1,4})?|$_romanNumeral)'
    '$_koTitleSuffix'
    '|'
    '(?:$_koPrefaceKeywords|$_enPrefaceKeywords)$_koTitleSuffix'
    r')$',
    caseSensitive: false,
  );

  static final RegExp _koTier2 = RegExp(
    '^('
    r'#?\d{1,4}(?:[ \t　.:)\]]+(?![ \t　.:)\]\d])[^\n]{0,40})?'
    '|'
    r'-[ \t　]*\d{1,4}[ \t　]*-'
    '$_koTitleSuffix'
    '|'
    '(?:$_koPrefaceKeywords|$_enPrefaceKeywords)$_koTitleSuffix'
    r')$',
    caseSensitive: false,
  );

  // ---- English / other heading tiers ----
  static final RegExp _enTier1 = RegExp(
    '^('
    r'(?:(?:Chapter|Chap|Vol)\.[ \t　]*|(?:Chapter|Chap|Part|Section|Book|Volume|Vol|Act)[ \t　]+)'
    '(?:\\d{1,5}(?:\\.\\d{1,4})?|$_romanNumeral|\\.[0-9]{1,4})'
    r'(?:[:.\-–—][ \t　]*[^\n]{0,60}|[ \t　]+[^\n]{0,60})?'
    '|'
    '(?:Chapter|Part|Book|Volume)[ \\t　]+$_enWordNumeral(?:[:.\\-–—][ \\t　]*[^\\n]{0,60})?'
    '|'
    '(?:$_enPrefaceKeywords)(?:[:.\\-–—]?[ \\t　]+[^\\n]{0,60})?'
    '|'
    '第[ 　$_cjkDigits][ 　$_cjkNumberChars]*[$_zhStrongUnits](?:[$_zhSeparators 0-9]*[^\\n]{0,40})?'
    r')$',
    caseSensitive: false,
  );

  static final RegExp _enTier2 = RegExp(
    r'^(\d+\.\d+(?:\.\d+)*[ \t]+[A-Za-z][^\n]{0,70})$',
  );

  static final RegExp _zhSentenceEnding = RegExp(r'。[ \t　]*$');
  static final RegExp _zhTrailingColonQuote = RegExp(r'[:：][ \t　]*$');
  static final RegExp _zhExplicitChapterStart = RegExp(
    '^$_zhDecorPrefix'
    '第[ 　$_cjkDigits][ 　$_cjkNumberChars]*[章回](?:[ \\t　:：、\\-—]|\$)',
  );
  static final RegExp _zhClassPeriodFalsePositive = RegExp(
    '^第[ 　$_cjkDigits][ 　$_cjkNumberChars]*[节節](?:课|課|下课|下課|体育|数学|语文|英语|物理|化学|自习)',
  );

  static bool _isZhProseFalsePositive(String trimmed) {
    if (_zhClassPeriodFalsePositive.hasMatch(trimmed)) {
      return true;
    }
    // Reject prose sentences ending with "。" unless the line starts with an
    // explicit "第N章 " / "第N回 " chapter heading (common when a chapter title
    // carries a one-sentence summary).
    if (_zhSentenceEnding.hasMatch(trimmed) &&
        !_zhExplicitChapterStart.hasMatch(trimmed)) {
      return true;
    }
    // Reject prose lead-in lines ending with a colon (e.g.
    // "第一回有这样的几句《后记》："), while still allowing short bare headings
    // like "第一章：" or "简介：".
    if (_zhTrailingColonQuote.hasMatch(trimmed) &&
        (trimmed.length > 10 ||
            trimmed.contains('，') ||
            trimmed.contains('《') ||
            trimmed.contains('“'))) {
      return true;
    }
    return false;
  }
  static final RegExp _sentenceEndingLine = RegExp(r'(?:[^.\n]\.|。)[ \t　]*$');
  static final RegExp _horizontalDivider = RegExp(r'^[ \t　]*(?:-{8,}|={8,}|\*{8,}|_{8,})[ \t　]*$');
  static final RegExp _explicitTocHeader = RegExp(
    r'^(?:目录|目錄|目次|contents|table of contents)$',
    caseSensitive: false,
  );
  static final RegExp _trailingFootnoteMarker = RegExp(
    r'(?:[①-⑳⑴-⒇*]|\s*[\[〔(（]\s*[0-9０-９一二三四五六七八九十]+\s*[\]〕)）])+$',
  );
  static final RegExp _metadataLine = RegExp(
    r'^(?:书名|書名|作者|简介|簡介|标签|標籤|状态|狀態|网址|網址|来源|來源|http|www\.)',
    caseSensitive: false,
  );
  static final RegExp _tocVolumeForbiddenEnding =
      RegExp(r'(?:[^.\n]\.|[。！？!?，,；;])[ \t　]*$');
  static final RegExp _tocVolumeForbiddenStart = RegExp(r'^[-–—•·]');
  static final RegExp _tocLeaderPageNumber = RegExp(
    r'(?:(?:\.[ \t　]*){2,}|…+|·{2,}|-{2,}|—{2,}|–{2,}|_{2,})[ \t　]*(?:(?:p|pp)\.?\s*|第\s*)?(?:\d+|[ivxlcdm]+)\s*(?:页|頁)?$',
    caseSensitive: false,
  );
  static final RegExp _tocSpacedPageNumber = RegExp(
    r'(?:\t|[ 　]{2,})(?:(?:p|pp)\.?\s*|第\s*)?(?:\d+|[ivxlcdm]+)\s*(?:页|頁)?$',
    caseSensitive: false,
  );
  static final RegExp _tocBracketedPageNumber = RegExp(
    r'[ \t　]*[\(（\[【][ \t　]*(?:(?:p|pp)\.?\s*|第\s*)?\d+[ \t　]*(?:页|頁)?[\)）\]】]$',
    caseSensitive: false,
  );
  static final RegExp _tocExplicitPageSuffix = RegExp(
    r'[ \t　]+(?:(?:p|pp)\.[ \t　]*\d+|第[ \t　]*\d+[ \t　]*[页頁]|\d+[ \t　]*[页頁])$',
    caseSensitive: false,
  );
  static final RegExp _tocDashPageNumber = RegExp(
    r'[ \t　]+[-–—][ \t　]*(?:(?:p|pp)\.?\s*)?\d+$',
    caseSensitive: false,
  );
  static final RegExp _tocSingleSpaceTrailingDigits = RegExp(r'[ \t　]+\d+$');
  static final RegExp _tocHeadingNumberPrefix = RegExp(
    r'(?:^|[ \t　])(?:chapter\.?|chap\.?|part|volume|vol\.?|book|section|act|episode|no\.?|第|卷)$',
    caseSensitive: false,
  );
  static final RegExp _tocProseSentenceLine =
      RegExp(r'。[ \t　]*$|。.+|[，,；;][ \t　]*$');
  static final RegExp _tocLongEnglishSentence =
      RegExp(r'[^.\s]\.[ \t　]*$');

  /// Detects the primary script of [text] using a bounded leading sample.
  static DetectedTxtLanguage detectLanguage(String text) {
    var hangul = 0;
    var kana = 0;
    var cjk = 0;
    var sampled = 0;

    for (final rune in text.runes) {
      if (rune <= 0x20 || rune == 0x3000) continue;
      sampled++;
      if ((rune >= 0xAC00 && rune <= 0xD7AF) ||
          (rune >= 0x1100 && rune <= 0x11FF) ||
          (rune >= 0x3130 && rune <= 0x318F)) {
        hangul++;
      } else if ((rune >= 0x3040 && rune <= 0x30FF) ||
          (rune >= 0x31F0 && rune <= 0x31FF)) {
        kana++;
      } else if ((rune >= 0x4E00 && rune <= 0x9FFF) ||
          (rune >= 0x3400 && rune <= 0x4DBF)) {
        cjk++;
      }
      if (sampled >= 8000) break;
    }

    if (sampled == 0) return DetectedTxtLanguage.other;
    if (hangul >= 10 ||
        (sampled <= 20 && hangul >= 1) ||
        (hangul >= 2 && hangul / sampled >= 0.05)) {
      return DetectedTxtLanguage.ko;
    }
    if (kana >= 10 ||
        (sampled <= 20 && kana >= 1) ||
        (kana >= 2 && kana / sampled >= 0.03)) {
      return DetectedTxtLanguage.ja;
    }
    if (cjk >= 10 ||
        (sampled <= 20 && cjk >= 1) ||
        (cjk >= 2 && cjk / sampled >= 0.1)) {
      return DetectedTxtLanguage.zh;
    }
    return DetectedTxtLanguage.other;
  }

  /// Evaluates a single sample line for the Settings UI preview.
  static bool matchesHeadingSample(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.length > 80) return false;
    final lang = detectLanguage(trimmed);
    if (lang == DetectedTxtLanguage.zh && _isZhProseFalsePositive(trimmed)) {
      return false;
    }
    if ((lang == DetectedTxtLanguage.ja || lang == DetectedTxtLanguage.ko) &&
        (trimmed.length > 60 || _sentenceEndingLine.hasMatch(trimmed))) {
      return false;
    }
    return _tiersFor(lang).first.hasMatch(trimmed);
  }

  /// Splits normalized [content] into structured [Section]s.
  List<Section> split(String content, {required String fallbackTitle}) {
    final sanitized = content.trim();
    if (sanitized.isEmpty) {
      return [Section(fallbackTitle, '', 1)];
    }

    final language = detectLanguage(sanitized);

    // First check for explicit inline TOC blocks (common in anthologies and
    // collected works such as "坟 / 目录 / 题记 / ...").
    var chapters = _splitByExplicitTocBlocks(sanitized, language);

    // Otherwise run coarse segment splitting on long blank-line runs (8->7->6)
    // or horizontal rule dividers with multi-tier heading detection.
    chapters ??= _splitWithFallbackThresholds(sanitized, language);

    // Refine any individually oversized chapter without discarding the rest
    // of the book's detected headings.
    chapters = _refineOversizedChapters(chapters, language);

    if (chapters.isEmpty) {
      return [Section(fallbackTitle, sanitized, 1)];
    }

    final hasVolumes = chapters.any((c) => c.isVolume);
    return chapters.map((chapter) {
      final level = hasVolumes ? (chapter.isVolume ? 1 : 2) : 1;
      return Section(chapter.title, chapter.content, level);
    }).toList(growable: false);
  }

  List<_SmartChapter> _splitWithFallbackThresholds(
    String content,
    DetectedTxtLanguage language,
  ) {
    var chapters = _splitWithBlankLineThreshold(content, language, 8);
    if (chapters.length <= 1) {
      final relaxed7 = _splitWithBlankLineThreshold(content, language, 7);
      if (relaxed7.length > 1) {
        chapters = relaxed7;
      } else {
        chapters = _splitWithBlankLineThreshold(content, language, 6);
      }
    }
    return chapters;
  }

  /// Splits an auxiliary region (preface before TOC, text between TOC and the
  /// first matched heading, or a volume whose TOC heuristic is uncertain)
  /// without dropping any content.
  List<_SmartChapter> _splitRegionPreservingAll(
    String text,
    DetectedTxtLanguage language,
  ) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return const [];
    final chapters = _splitWithFallbackThresholds(trimmed, language);
    if (chapters.any((c) => c.detected)) {
      return chapters;
    }
    return [
      _SmartChapter(
        title: '',
        content: trimmed,
        isVolume: false,
        detected: false,
      ),
    ];
  }

  static String _normalizeTocBase(String line) {
    return line
        .trim()
        .replaceAll(_trailingFootnoteMarker, '')
        .replaceAll(RegExp(r'[ \t　]+'), ' ')
        .trim()
        .toLowerCase();
  }

  static String _stripTocPageNumber(String raw) {
    var s = raw.trim();
    s = s.replaceAll(_tocLeaderPageNumber, '').trim();
    s = s.replaceAll(_tocBracketedPageNumber, '').trim();
    s = s.replaceAll(_tocExplicitPageSuffix, '').trim();
    s = s.replaceAll(_tocDashPageNumber, '').trim();

    final spacedMatch = _tocSpacedPageNumber.firstMatch(s);
    if (spacedMatch != null) {
      final prefix = s.substring(0, spacedMatch.start).trim();
      if (prefix.isNotEmpty && !_tocHeadingNumberPrefix.hasMatch(prefix)) {
        s = prefix;
      }
    }

    final singleSpaceMatch = _tocSingleSpaceTrailingDigits.firstMatch(s);
    if (singleSpaceMatch != null) {
      final prefix = s.substring(0, singleSpaceMatch.start).trim();
      if (prefix.isNotEmpty && !_tocHeadingNumberPrefix.hasMatch(prefix)) {
        s = prefix;
      }
    }
    return s;
  }

  static Set<String> _normalizeTocEntryKeys(String line) {
    final keys = <String>{};
    final base = _normalizeTocBase(line);
    if (base.isNotEmpty) keys.add(base);
    final stripped = _normalizeTocBase(_stripTocPageNumber(line));
    if (stripped.isNotEmpty) keys.add(stripped);
    return keys;
  }

  static bool _looksLikeProseLine(String trimmed) {
    if (_tocProseSentenceLine.hasMatch(trimmed)) return true;
    if (trimmed.length > 35 && _tocLongEnglishSentence.hasMatch(trimmed)) {
      return true;
    }
    return false;
  }

  static String? _nextNonEmptyLine(List<String> lines, int start, int end) {
    for (var i = start; i < end; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }

  /// Detects books/anthologies that include explicit inline `目录` / `Contents`
  /// blocks listing their essay or chapter titles, then matches those titles
  /// as standalone lines in the following body.
  ///
  /// Preserves all content outside or within uncertain TOC blocks:
  /// - Any leading preface/frontmatter before the first TOC block is preserved.
  /// - Each candidate TOC block owns a contiguous slice `[startLine, endLine)`.
  /// - If a block's TOC fails to match reliably (e.g. page numbers or wording
  ///   differences), that block falls back to standard multi-tier splitting over
  ///   its entire slice rather than being dropped.
  /// - Inline TOC lines are only omitted when 100% of scanned TOC entries
  ///   matched body headings, ensuring body lines can never be discarded.
  List<_SmartChapter>? _splitByExplicitTocBlocks(
    String content,
    DetectedTxtLanguage language,
  ) {
    final lines = content.split('\n');
    final tocIndices = <int>[];
    for (var i = 0; i < lines.length; i++) {
      if (_explicitTocHeader.hasMatch(lines[i].trim())) {
        tocIndices.add(i);
      }
    }
    if (tocIndices.isEmpty) return null;

    // Step 1: Identify optional volume title lines preceding each TOC header so
    // we can partition [0, lines.length) cleanly with no gaps or overlaps.
    final rawHeaders = <({
      int tocLine,
      int? volumeLine,
      String? volumeTitle,
      int startLine,
    })>[];

    for (var b = 0; b < tocIndices.length; b++) {
      final tocLine = tocIndices[b];
      final prevMinLine = b > 0 ? tocIndices[b - 1] + 1 : 0;

      int? volumeLine;
      String? volumeTitle;
      for (var back = tocLine - 1;
          back >= prevMinLine && back >= tocLine - 6;
          back--) {
        final candidate = lines[back].trim();
        if (candidate.isEmpty) continue;

        final isStandalone =
            back == prevMinLine || lines[back - 1].trim().isEmpty;
        if (isStandalone &&
            !_metadataLine.hasMatch(candidate) &&
            !_tocVolumeForbiddenEnding.hasMatch(candidate) &&
            !_tocVolumeForbiddenStart.hasMatch(candidate) &&
            !_keywordHeadingCheck.hasMatch(candidate) &&
            !candidate.contains('http')) {
          final explicitVolume =
              candidate.length <= 50 && _isVolumeHeading(candidate, language);
          final anthologyVolume =
              tocIndices.length >= 2 && candidate.length <= 30;
          if (explicitVolume || anthologyVolume) {
            volumeLine = back;
            volumeTitle = candidate;
          }
        } else if (!isStandalone &&
            back - 1 >= prevMinLine &&
            (back - 1 == prevMinLine || lines[back - 2].trim().isEmpty)) {
          // Handle a volume heading followed directly by a short subtitle line.
          final above = lines[back - 1].trim();
          if (above.length <= 50 && _isVolumeHeading(above, language)) {
            volumeLine = back - 1;
            volumeTitle = above;
          }
        }
        break;
      }

      rawHeaders.add((
        tocLine: tocLine,
        volumeLine: volumeLine,
        volumeTitle: volumeTitle,
        startLine: volumeLine ?? tocLine,
      ));
    }

    // Step 2: Scan TOC entries and body matches for each partitioned block.
    final parsedBlocks = <({
      int tocLine,
      int? volumeLine,
      String? volumeTitle,
      int startLine,
      int endLine,
      int bodyStart,
      List<Set<String>> tocEntryKeys,
      List<({int lineIndex, String title, String key})> matchedLines,
      int matchedDistinctEntries,
      bool isValidToc,
    })>[];

    var validBlockCount = 0;

    for (var b = 0; b < rawHeaders.length; b++) {
      final header = rawHeaders[b];
      final endLine =
          b + 1 < rawHeaders.length ? rawHeaders[b + 1].startLine : lines.length;

      final tocEntryKeys = <Set<String>>[];
      final allEntryKeys = <String>{};
      var bodyStart = endLine;
      var sawBlankAfterEntries = false;
      var blankBetweenEntries = false;

      for (var i = header.tocLine + 1; i < endLine; i++) {
        final trimmed = lines[i].trim();
        if (trimmed.isEmpty) {
          if (tocEntryKeys.isNotEmpty) {
            sawBlankAfterEntries = true;
          }
          continue;
        }

        final bodyKey = _normalizeTocBase(trimmed);
        if (allEntryKeys.isNotEmpty && allEntryKeys.contains(bodyKey)) {
          bodyStart = i;
          break;
        }

        if (trimmed.length > 65 ||
            tocEntryKeys.length >= 250 ||
            _looksLikeProseLine(trimmed)) {
          bodyStart = i;
          break;
        }

        if (sawBlankAfterEntries &&
            !blankBetweenEntries &&
            tocEntryKeys.length >= 2) {
          final nextNonEmpty = _nextNonEmptyLine(lines, i + 1, endLine);
          if (nextNonEmpty != null &&
              (nextNonEmpty.length > 65 || _looksLikeProseLine(nextNonEmpty))) {
            bodyStart = i;
            break;
          }
        }

        if (sawBlankAfterEntries) {
          blankBetweenEntries = true;
          sawBlankAfterEntries = false;
        }

        final keys = _normalizeTocEntryKeys(trimmed);
        if (keys.isNotEmpty) {
          tocEntryKeys.add(keys);
          allEntryKeys.addAll(keys);
        }
      }

      final matchedLines = <({int lineIndex, String title, String key})>[];
      final matchedKeySet = <String>{};
      if (tocEntryKeys.length >= 2 && bodyStart < endLine) {
        for (var i = bodyStart; i < endLine; i++) {
          final trimmed = lines[i].trim();
          if (trimmed.isEmpty || trimmed.length > 65) continue;
          final key = _normalizeTocBase(trimmed);
          if (allEntryKeys.contains(key)) {
            matchedLines.add((lineIndex: i, title: trimmed, key: key));
            matchedKeySet.add(key);
          }
        }
      }

      var matchedDistinctEntries = 0;
      for (final entryKeys in tocEntryKeys) {
        if (entryKeys.any(matchedKeySet.contains)) {
          matchedDistinctEntries++;
        }
      }

      final isValidToc = tocEntryKeys.length >= 2 &&
          matchedLines.length >= 2 &&
          matchedDistinctEntries * 2 >= tocEntryKeys.length;
      if (isValidToc) {
        validBlockCount++;
      }

      parsedBlocks.add((
        tocLine: header.tocLine,
        volumeLine: header.volumeLine,
        volumeTitle: header.volumeTitle,
        startLine: header.startLine,
        endLine: endLine,
        bodyStart: bodyStart,
        tocEntryKeys: tocEntryKeys,
        matchedLines: matchedLines,
        matchedDistinctEntries: matchedDistinctEntries,
        isValidToc: isValidToc,
      ));
    }

    if (validBlockCount == 0) return null;

    // Step 3: Emit the entire document [0, lines.length) without dropping any
    // leading preface, pre-first-match body text, or uncertain later volume.
    final result = <_SmartChapter>[];

    if (parsedBlocks.first.startLine > 0) {
      final leadingText =
          lines.sublist(0, parsedBlocks.first.startLine).join('\n').trim();
      if (leadingText.isNotEmpty) {
        result.addAll(_splitRegionPreservingAll(leadingText, language));
      }
    }

    for (final block in parsedBlocks) {
      if (!block.isValidToc) {
        // Uncertain TOC block: fall back to normal splitting over the entire
        // slice so no volume or chapter text is ever discarded.
        if (block.volumeTitle != null && block.volumeLine != null) {
          final rest =
              lines.sublist(block.volumeLine! + 1, block.endLine).join('\n').trim();
          final subChapters = _splitRegionPreservingAll(rest, language);
          if (subChapters.any((c) => c.detected)) {
            if (subChapters.isNotEmpty && !subChapters.first.detected) {
              result.add(_SmartChapter(
                title: block.volumeTitle!,
                content: subChapters.first.content,
                isVolume: true,
                detected: true,
              ));
              result.addAll(subChapters.sublist(1));
            } else {
              result.add(_SmartChapter(
                title: block.volumeTitle!,
                content: '',
                isVolume: true,
                detected: true,
              ));
              result.addAll(subChapters);
            }
          } else {
            result.add(_SmartChapter(
              title: block.volumeTitle!,
              content: rest,
              isVolume: true,
              detected: true,
            ));
          }
        } else {
          final sliceText =
              lines.sublist(block.startLine, block.endLine).join('\n').trim();
          result.addAll(_splitRegionPreservingAll(sliceText, language));
        }
        continue;
      }

      // Only omit the inline TOC lines when every single scanned TOC entry
      // matched a heading in the body.
      final canOmitInlineToc =
          block.matchedDistinctEntries == block.tocEntryKeys.length;

      if (block.volumeTitle != null && block.volumeLine != null) {
        final introEnd = canOmitInlineToc ? block.tocLine : block.bodyStart;
        final volumeIntro = block.volumeLine! + 1 < introEnd
            ? lines.sublist(block.volumeLine! + 1, introEnd).join('\n').trim()
            : '';
        result.add(_SmartChapter(
          title: block.volumeTitle!,
          content: volumeIntro,
          isVolume: true,
          detected: true,
        ));
      } else if (!canOmitInlineToc) {
        final tocText =
            lines.sublist(block.tocLine, block.bodyStart).join('\n').trim();
        if (tocText.isNotEmpty) {
          result.add(_SmartChapter(
            title: '',
            content: tocText,
            isVolume: false,
            detected: false,
          ));
        }
      }

      // Preserve any body text between bodyStart and the first matched heading.
      final firstMatchedLine = block.matchedLines.first.lineIndex;
      if (block.bodyStart < firstMatchedLine) {
        final preFirstMatch = lines
            .sublist(block.bodyStart, firstMatchedLine)
            .join('\n')
            .trim();
        if (preFirstMatch.isNotEmpty) {
          result.addAll(_splitRegionPreservingAll(preFirstMatch, language));
        }
      }

      for (var m = 0; m < block.matchedLines.length; m++) {
        final current = block.matchedLines[m];
        final bodyStart = current.lineIndex + 1;
        final bodyEnd = m + 1 < block.matchedLines.length
            ? block.matchedLines[m + 1].lineIndex
            : block.endLine;
        final body = bodyStart < bodyEnd
            ? lines.sublist(bodyStart, bodyEnd).join('\n').trim()
            : '';
        result.add(_SmartChapter(
          title: current.title,
          content: body,
          isVolume: false,
          detected: true,
        ));
      }
    }

    return result.isEmpty ? null : result;
  }

  List<_SmartChapter> _splitWithBlankLineThreshold(
    String content,
    DetectedTxtLanguage language,
    int blankLineCount,
  ) {
    final segments = _splitIntoSegments(content, blankLineCount);
    final chapters = <_SmartChapter>[];

    for (final segment in segments) {
      final segmentChapters = _extractSegmentChapters(
        segment,
        language,
        chapterOffset: chapters.length,
      );
      _appendSegmentChapters(chapters, segmentChapters);
    }

    return chapters;
  }

  List<String> _splitIntoSegments(String content, int blankLineCount) {
    final lines = content.split('\n');
    final segments = <String>[];
    final current = <String>[];
    var consecutiveBlanks = 0;

    void flush() {
      if (current.isEmpty) return;
      final joined = current.join('\n').trim();
      if (joined.isNotEmpty) {
        segments.add(joined);
      }
      current.clear();
    }

    for (final line in lines) {
      if (_horizontalDivider.hasMatch(line)) {
        flush();
        consecutiveBlanks = 0;
        continue;
      }
      if (line.trim().isEmpty) {
        consecutiveBlanks++;
        if (consecutiveBlanks >= blankLineCount) {
          flush();
        } else {
          current.add(line);
        }
      } else {
        consecutiveBlanks = 0;
        current.add(line);
      }
    }
    flush();
    return segments;
  }

  /// Merges heading-less segments (e.g. prose after an in-chapter `--------`
  /// divider) back into the preceding detected chapter so scene breaks never
  /// become bogus TOC entries.
  void _appendSegmentChapters(
    List<_SmartChapter> chapters,
    List<_SmartChapter> segmentChapters,
  ) {
    for (final chapter in segmentChapters) {
      if (!chapter.detected &&
          chapters.isNotEmpty &&
          chapters.last.detected) {
        final merged = chapter.content.trim();
        if (merged.isNotEmpty) {
          chapters.last.content = chapters.last.content.isEmpty
              ? merged
              : '${chapters.last.content}\n\n$merged';
        }
      } else {
        chapters.add(chapter);
      }
    }
  }

  List<_SmartChapter> _extractSegmentChapters(
    String segment,
    DetectedTxtLanguage language, {
    required int chapterOffset,
  }) {
    final trimmed = segment.trim();
    if (trimmed.isEmpty) return const [];

    final lines = trimmed.split('\n');
    final candidates = _matchBestTier(lines, language);

    if (candidates.isEmpty) {
      return _fallbackParagraphChunking(
        trimmed,
        chapterOffset: chapterOffset,
      );
    }

    final result = <_SmartChapter>[];

    // Leading text before the first heading (prologue / book blurb).
    final firstIdx = candidates.first.lineIndex;
    if (firstIdx > 0) {
      final preamble = lines.sublist(0, firstIdx).join('\n').trim();
      if (preamble.isNotEmpty) {
        result.add(_SmartChapter(
          title: '',
          content: preamble,
          isVolume: false,
          detected: false,
        ));
      }
    }

    for (var i = 0; i < candidates.length; i++) {
      final current = candidates[i];
      final bodyStart = current.lineIndex + 1;
      final bodyEnd =
          i + 1 < candidates.length ? candidates[i + 1].lineIndex : lines.length;
      final body = bodyStart < bodyEnd
          ? lines.sublist(bodyStart, bodyEnd).join('\n').trim()
          : '';
      result.add(_SmartChapter(
        title: current.title,
        content: body,
        isVolume: current.isVolume,
        detected: true,
      ));
    }

    return result;
  }

  List<_HeadingCandidate> _matchBestTier(
    List<String> lines,
    DetectedTxtLanguage language,
  ) {
    final tiers = _tiersFor(language);
    final checkSequence = language == DetectedTxtLanguage.zh ||
        language == DetectedTxtLanguage.ja ||
        language == DetectedTxtLanguage.ko;

    List<_HeadingCandidate>? unsequencedFallback;

    for (final regex in tiers) {
      final raw = _scanCandidates(lines, regex, language);
      if (raw.isEmpty) continue;

      if (!checkSequence) {
        return raw;
      }

      final sequenced = _filterBySequence(raw, language);
      if (sequenced != null && sequenced.isNotEmpty) {
        return sequenced;
      }

      unsequencedFallback ??= raw;
      // If the segment starts directly with a numbered heading, treat it as a
      // standalone chapter segment so numbered lists inside the body do not
      // override it with Tier 2.
      if (raw.first.lineIndex == 0 &&
          _extractSeries(raw.first.title, language) != null) {
        break;
      }
    }

    return unsequencedFallback ?? const [];
  }

  List<_HeadingCandidate> _scanCandidates(
    List<String> lines,
    RegExp regex,
    DetectedTxtLanguage language,
  ) {
    final maxLen =
        (language == DetectedTxtLanguage.ja || language == DetectedTxtLanguage.ko)
            ? 60
            : 90;
    final candidates = <_HeadingCandidate>[];

    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty || trimmed.length > maxLen) continue;
      if (language == DetectedTxtLanguage.zh &&
          _isZhProseFalsePositive(trimmed)) {
        continue;
      }
      if ((language == DetectedTxtLanguage.ja ||
              language == DetectedTxtLanguage.ko) &&
          _sentenceEndingLine.hasMatch(trimmed)) {
        continue;
      }
      if (!regex.hasMatch(trimmed)) continue;

      candidates.add(_HeadingCandidate(
        lineIndex: i,
        title: trimmed,
        isVolume: _isVolumeHeading(trimmed, language),
      ));
    }

    return candidates;
  }

  /// Keeps numbered headings whose series forms a sequence (adjacent number
  /// within a window of 3 runs) and drops isolated prose false positives.
  /// Returns `null` when no series forms a sequence at all.
  List<_HeadingCandidate>? _filterBySequence(
    List<_HeadingCandidate> candidates,
    DetectedTxtLanguage language,
  ) {
    final seriesByCandidate = <int, _HeadingSeries>{};
    final bySeriesKey = <String, List<({int idx, int number})>>{};

    for (var i = 0; i < candidates.length; i++) {
      final series = _extractSeries(candidates[i].title, language);
      if (series == null) continue;
      seriesByCandidate[i] = series;
      bySeriesKey
          .putIfAbsent(series.key, () => [])
          .add((idx: i, number: series.number));
    }

    final kept = <int>{};

    // Multi-part chapters sharing one number with distinct subtitles
    // (e.g. "第5章 (上)" / "第5章 (下)", "5화 (1)" / "5화 (2)") stay together.
    for (var i = 0; i + 1 < candidates.length; i++) {
      final curr = seriesByCandidate[i];
      final next = seriesByCandidate[i + 1];
      if (curr != null &&
          next != null &&
          curr.key == next.key &&
          curr.number == next.number &&
          candidates[i].title != candidates[i + 1].title) {
        kept.add(i);
        kept.add(i + 1);
      }
    }

    var foundSequence = false;
    for (final list in bySeriesKey.values) {
      final runs = <({int number, List<int> indices})>[];
      for (final item in list) {
        if (runs.isNotEmpty && runs.last.number == item.number) {
          runs.last.indices.add(item.idx);
        } else {
          runs.add((number: item.number, indices: [item.idx]));
        }
      }

      for (var r = 0; r < runs.length; r++) {
        final run = runs[r];
        final prevStart = r - 3 < 0 ? 0 : r - 3;
        final nextEnd = r + 4 > runs.length ? runs.length : r + 4;
        final hasPrev = runs
            .sublist(prevStart, r)
            .any((other) => other.number == run.number - 1);
        final hasNext = runs
            .sublist(r + 1, nextEnd)
            .any((other) => other.number == run.number + 1);
        if (hasPrev || hasNext) {
          foundSequence = true;
          kept.addAll(run.indices);
        }
      }
    }

    if (!foundSequence) return null;

    final filtered = <_HeadingCandidate>[];
    for (var i = 0; i < candidates.length; i++) {
      // Keep non-numbered keyword headings (楔子, 番外, Prologue, etc.) and
      // explicit volume headings (often only one per segment) alongside
      // sequence-verified numbered headings.
      if (candidates[i].isVolume ||
          !seriesByCandidate.containsKey(i) ||
          kept.contains(i)) {
        filtered.add(candidates[i]);
      }
    }
    return filtered;
  }

  /// Sub-splits any individual chapter that exceeds [maxSingleChapterChars]
  /// using Tier 2 or paragraph chunking, preserving all other detected
  /// chapters in the book.
  List<_SmartChapter> _refineOversizedChapters(
    List<_SmartChapter> chapters,
    DetectedTxtLanguage language,
  ) {
    if (maxSingleChapterChars <= 0) return chapters;
    final tiers = _tiersFor(language);
    final refined = <_SmartChapter>[];

    for (final chapter in chapters) {
      if (chapter.content.length <= maxSingleChapterChars) {
        refined.add(chapter);
        continue;
      }

      // First try secondary heading tier inside the oversized chapter.
      if (tiers.length > 1) {
        final lines = chapter.content.split('\n');
        final subCandidates = _scanCandidates(lines, tiers[1], language);
        final filtered = _filterBySequence(subCandidates, language);
        final chosen = filtered ?? subCandidates;
        if (chosen.length >= 2) {
          final firstBody = chosen.first.lineIndex > 0
              ? lines.sublist(0, chosen.first.lineIndex).join('\n').trim()
              : '';
          if (chapter.title.isNotEmpty || firstBody.isNotEmpty) {
            refined.add(_SmartChapter(
              title: chapter.title,
              content: firstBody,
              isVolume: chapter.isVolume,
              detected: chapter.detected,
            ));
          }
          for (var i = 0; i < chosen.length; i++) {
            final start = chosen[i].lineIndex + 1;
            final end =
                i + 1 < chosen.length ? chosen[i + 1].lineIndex : lines.length;
            final body = start < end
                ? lines.sublist(start, end).join('\n').trim()
                : '';
            refined.add(_SmartChapter(
              title: chosen[i].title,
              content: body,
              isVolume: chosen[i].isVolume,
              detected: true,
            ));
          }
          continue;
        }
      }

      // Otherwise chunk only this oversized chapter into bounded parts.
      final chunks = _fallbackParagraphChunking(
        chapter.content,
        chapterOffset: refined.length,
        baseTitle: chapter.title,
        firstIsVolume: chapter.isVolume,
      );
      refined.addAll(chunks);
    }

    return refined;
  }

  List<_SmartChapter> _fallbackParagraphChunking(
    String text, {
    required int chapterOffset,
    String? baseTitle,
    bool firstIsVolume = false,
  }) {
    final rawParagraphs = text
        .split(RegExp(r'\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    // Split any single giant paragraph (e.g. zero-newline TXT) at sentence
    // boundaries so every chunk stays bounded in size.
    final paragraphs = <String>[];
    for (final para in rawParagraphs) {
      if (maxFallbackChunkChars > 0 && para.length > maxFallbackChunkChars) {
        paragraphs.addAll(_splitLongParagraph(para, maxFallbackChunkChars));
      } else {
        paragraphs.add(para);
      }
    }

    if (paragraphs.isEmpty) {
      return [
        _SmartChapter(
          title: (baseTitle != null && baseTitle.isNotEmpty)
              ? baseTitle
              : 'No.${chapterOffset + 1}',
          content: '',
          isVolume: firstIsVolume,
          detected: false,
        ),
      ];
    }

    final result = <_SmartChapter>[];
    final current = <String>[];
    var currentChars = 0;
    var part = 1;

    void flush() {
      if (current.isEmpty) return;
      final title = (baseTitle != null && baseTitle.isNotEmpty)
          ? (part == 1 ? baseTitle : '$baseTitle ($part)')
          : 'No.${chapterOffset + result.length + 1}';
      result.add(_SmartChapter(
        title: title,
        content: current.join('\n'),
        isVolume: part == 1 && firstIsVolume,
        detected: false,
      ));
      current.clear();
      currentChars = 0;
      part++;
    }

    for (final para in paragraphs) {
      final wouldExceedParas = current.length >= fallbackParagraphsPerChapter;
      final wouldExceedChars = maxFallbackChunkChars > 0 &&
          current.isNotEmpty &&
          currentChars + para.length + 1 > maxFallbackChunkChars;
      if (wouldExceedParas || wouldExceedChars) {
        flush();
      }
      current.add(para);
      currentChars += para.length + 1;
    }
    flush();

    return result;
  }

  static bool _isHighSurrogate(int codeUnit) =>
      codeUnit >= 0xD800 && codeUnit <= 0xDBFF;

  static bool _isLowSurrogate(int codeUnit) =>
      codeUnit >= 0xDC00 && codeUnit <= 0xDFFF;

  static bool _isGraphemeExtender(int rune) {
    return rune == 0x200D || // ZWJ
        rune == 0x20E3 || // Combining Enclosing Keycap
        (rune >= 0x0300 && rune <= 0x036F) || // Combining Diacritical Marks
        (rune >= 0x1AB0 && rune <= 0x1AFF) ||
        (rune >= 0x1DC0 && rune <= 0x1DFF) ||
        (rune >= 0x20D0 && rune <= 0x20FF) ||
        (rune >= 0xFE00 && rune <= 0xFE0F) || // Variation Selectors
        (rune >= 0xFE20 && rune <= 0xFE2F) ||
        (rune >= 0x1F3FB && rune <= 0x1F3FF) || // Emoji skin-tone modifiers
        (rune >= 0xE0100 && rune <= 0xE01EF); // Variation Selectors Supplement
  }

  static bool _isRegionalIndicator(int rune) =>
      rune >= 0x1F1E6 && rune <= 0x1F1FF;

  static int _runeAt(String text, int index) {
    final first = text.codeUnitAt(index);
    if (_isHighSurrogate(first) && index + 1 < text.length) {
      final second = text.codeUnitAt(index + 1);
      if (_isLowSurrogate(second)) {
        return 0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00);
      }
    }
    return first;
  }

  static int _prevCodePointIndex(String text, int index) {
    var prev = index - 1;
    if (prev > 0 &&
        _isLowSurrogate(text.codeUnitAt(prev)) &&
        _isHighSurrogate(text.codeUnitAt(prev - 1))) {
      prev--;
    }
    return prev;
  }

  static int _nextCodePointIndex(String text, int index) {
    if (index + 1 < text.length &&
        _isHighSurrogate(text.codeUnitAt(index)) &&
        _isLowSurrogate(text.codeUnitAt(index + 1))) {
      return index + 2;
    }
    return index + 1;
  }

  /// Ensures [cut] never splits a UTF-16 surrogate pair or detaches grapheme
  /// extenders (ZWJ sequences, combining marks, variation selectors, or emoji
  /// skin-tone modifiers) from their base character, while guaranteeing forward
  /// progress past [start].
  static int _adjustCutForUnicode(String text, int start, int cut) {
    if (cut <= start || cut >= text.length) return cut;

    var candidate = cut;
    if (_isHighSurrogate(text.codeUnitAt(candidate - 1)) &&
        _isLowSurrogate(text.codeUnitAt(candidate))) {
      candidate--;
    }

    while (candidate > start) {
      final nextRune = _runeAt(text, candidate);
      final prevIdx = _prevCodePointIndex(text, candidate);
      final prevRune = _runeAt(text, prevIdx);
      if (_isGraphemeExtender(nextRune) || prevRune == 0x200D) {
        candidate = prevIdx;
      } else if (_isRegionalIndicator(nextRune) &&
          _isRegionalIndicator(prevRune)) {
        // Keep Regional Indicator flag pairs (e.g. 🇨🇳) together.
        var riCount = 0;
        var scan = candidate;
        while (scan > start) {
          final p = _prevCodePointIndex(text, scan);
          if (_isRegionalIndicator(_runeAt(text, p))) {
            riCount++;
            scan = p;
          } else {
            break;
          }
        }
        if (riCount.isOdd) {
          candidate = prevIdx;
        } else {
          break;
        }
      } else {
        break;
      }
    }

    if (candidate <= start) {
      candidate = _nextCodePointIndex(text, start);
      while (candidate < text.length &&
          (_isGraphemeExtender(_runeAt(text, candidate)) ||
              _runeAt(text, _prevCodePointIndex(text, candidate)) == 0x200D)) {
        candidate = _nextCodePointIndex(text, candidate);
      }
    }
    return candidate;
  }

  static List<String> _splitLongParagraph(String paragraph, int maxChars) {
    final pieces = <String>[];
    var start = 0;
    while (start < paragraph.length) {
      if (paragraph.length - start <= maxChars) {
        final tail = paragraph.substring(start).trim();
        if (tail.isNotEmpty) pieces.add(tail);
        break;
      }
      final limit = start + maxChars;
      // Look backward for a natural sentence terminator within the last 25%.
      final searchFloor = start + (maxChars * 3 ~/ 4);
      var cut = -1;
      for (var i = limit - 1; i >= searchFloor; i--) {
        final ch = paragraph.codeUnitAt(i);
        if (ch == 0x3002 || // 。
            ch == 0xFF01 || // ！
            ch == 0xFF1F || // ？
            ch == 0x002E || // .
            ch == 0x0021 || // !
            ch == 0x003F) {
          // ?
          cut = i + 1;
          break;
        }
      }
      if (cut == -1) cut = limit;
      cut = _adjustCutForUnicode(paragraph, start, cut);
      final piece = paragraph.substring(start, cut).trim();
      if (piece.isNotEmpty) pieces.add(piece);
      start = cut;
    }
    return pieces;
  }

  static List<RegExp> _tiersFor(DetectedTxtLanguage language) {
    switch (language) {
      case DetectedTxtLanguage.zh:
        return [_zhTier1, _zhTier2];
      case DetectedTxtLanguage.ja:
        return [_jaTier1, _jaTier2];
      case DetectedTxtLanguage.ko:
        return [_koTier1, _koTier2];
      case DetectedTxtLanguage.other:
        return [_enTier1, _enTier2];
    }
  }

  static bool _isVolumeHeading(String title, DetectedTxtLanguage language) {
    switch (language) {
      case DetectedTxtLanguage.zh:
        return _zhVolumeRegex.hasMatch(title) || _enVolumeRegex.hasMatch(title);
      case DetectedTxtLanguage.ja:
        return _jaVolumeRegex.hasMatch(title) || _enVolumeRegex.hasMatch(title);
      case DetectedTxtLanguage.ko:
        return _koVolumeRegex.hasMatch(title) || _enVolumeRegex.hasMatch(title);
      case DetectedTxtLanguage.other:
        return _enVolumeRegex.hasMatch(title);
    }
  }

  static final RegExp _keywordHeadingCheck = RegExp(
    '^(?:$_zhPrefaceKeywords|$_jaPrefaceKeywords|$_koPrefaceKeywords|$_enPrefaceKeywords)',
    caseSensitive: false,
  );

  static final RegExp _numberTokenRegex = RegExp(
    '[0-9０-９]+|[$_cjkDigits$_cjkUnits]+',
  );

  static final RegExp _dottedSeriesRegex = RegExp(r'^(\d{1,3})\.(\d{1,3})(?:\b|$)');

  static _HeadingSeries? _extractSeries(
    String heading,
    DetectedTxtLanguage language,
  ) {
    if (_keywordHeadingCheck.hasMatch(heading)) return null;
    final dotted = _dottedSeriesRegex.firstMatch(heading);
    if (dotted != null) {
      final minor = int.tryParse(dotted.group(2)!);
      if (minor != null) {
        return _HeadingSeries(key: 'dot:${dotted.group(1)}', number: minor);
      }
    }
    final match = _numberTokenRegex.firstMatch(heading);
    if (match == null) return null;

    final numValue = parseFlexibleNumber(match.group(0)!);
    if (numValue == null) return null;

    final before = heading.substring(0, match.start).trimRight();
    final beforeChar =
        before.isEmpty ? '' : String.fromCharCode(before.runes.last);
    final tail = heading.substring(match.end);
    final afterMatch = RegExp(
      r'^(?:([章节節回讲講篇话話卷本册冊部集封화장회편章話回節部巻幕編篇夜])|[ \t　]+([章节節回讲講篇话話卷本册冊部集封화장회편章話回節部巻幕編篇夜]))',
    ).firstMatch(tail);
    final afterChar = afterMatch?.group(1) ?? afterMatch?.group(2) ?? '';

    return _HeadingSeries(
      key: '$beforeChar|$afterChar',
      number: numValue,
    );
  }

  static const Map<String, int> _cjkDigitMap = {
    '零': 0,
    '〇': 0,
    '一': 1,
    '壹': 1,
    '二': 2,
    '两': 2,
    '兩': 2,
    '贰': 2,
    '貳': 2,
    '三': 3,
    '叁': 3,
    '叄': 3,
    '參': 3,
    '四': 4,
    '肆': 4,
    '五': 5,
    '伍': 5,
    '六': 6,
    '陆': 6,
    '陸': 6,
    '七': 7,
    '柒': 7,
    '八': 8,
    '捌': 8,
    '九': 9,
    '玖': 9,
  };

  static const Map<String, int> _cjkUnitMap = {
    '十': 10,
    '拾': 10,
    '百': 100,
    '佰': 100,
    '千': 1000,
    '仟': 1000,
    '万': 10000,
    '萬': 10000,
  };

  /// Parses Arabic, full-width, or CJK numerals (e.g. `12`, `１２`, `两百一十八`,
  /// `一〇五`, `拾贰`) into an integer.
  static int? parseFlexibleNumber(String raw) {
    final normalized = raw.replaceAllMapped(
      RegExp('[０-９]'),
      (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0xFF10 + 0x30),
    );
    final asInt = int.tryParse(normalized);
    if (asInt != null) return asInt;

    final chars = normalized.split('');
    final hasUnits = chars.any(_cjkUnitMap.containsKey);
    if (!hasUnits) {
      final buf = StringBuffer();
      for (final ch in chars) {
        final d = _cjkDigitMap[ch];
        if (d == null) return null;
        buf.write(d);
      }
      return int.tryParse(buf.toString());
    }

    var total = 0;
    var section = 0;
    var digit = 0;
    for (final ch in chars) {
      final d = _cjkDigitMap[ch];
      if (d != null) {
        digit = d;
        continue;
      }
      final u = _cjkUnitMap[ch];
      if (u == null) return null;
      if (u == 10000) {
        section = (section + digit) * u;
        total += section;
        section = 0;
        digit = 0;
      } else {
        section += (digit == 0 ? 1 : digit) * u;
        digit = 0;
      }
    }
    return total + section + digit;
  }
}
