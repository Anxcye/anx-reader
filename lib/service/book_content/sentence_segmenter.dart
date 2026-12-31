import 'package:anx_reader/service/book_content/epub_cfi_builder.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/book_content/xml_dom.dart';

/// Block-level HTML/XHTML tags matching `assets/foliate-js/src/tts.js`.
const Set<String> kBlockTags = {
  'article',
  'aside',
  'audio',
  'blockquote',
  'caption',
  'details',
  'dialog',
  'div',
  'dl',
  'dt',
  'dd',
  'figure',
  'footer',
  'form',
  'figcaption',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'header',
  'hgroup',
  'hr',
  'li',
  'main',
  'math',
  'nav',
  'ol',
  'p',
  'pre',
  'section',
  'tr',
};

const Set<String> _ignoredContainerTags = {
  'head',
  'script',
  'style',
  'noscript',
  'template',
  'svg',
};

const Set<String> _closingQuoteChars = {
  '"',
  "'",
  '“',
  '”',
  '‘',
  '’',
  '」',
  '』',
  '》',
  '）',
  ')',
  ']',
  '】',
};

const Set<String> _abbreviations = {
  'mr',
  'mrs',
  'ms',
  'dr',
  'prof',
  'sr',
  'jr',
  'st',
  'vs',
  'etc',
  'e.g',
  'i.e',
  'fig',
  'figs',
  'no',
  'nos',
  'vol',
  'ch',
  'pp',
  'ed',
  'eds',
  'inc',
  'ltd',
  'co',
  'corp',
  'dept',
  'est',
  'approx',
  'jan',
  'feb',
  'mar',
  'apr',
  'jun',
  'jul',
  'aug',
  'sep',
  'sept',
  'oct',
  'nov',
  'dec',
  'a.m',
  'p.m',
  'u.s',
  'u.k',
  'ph.d',
  'm.d',
  'b.a',
  'm.a',
  'cf',
  'al',
};

const String _epubOpsNs = 'http://www.idpf.org/2007/ops';
final RegExp _urlSchemeRegex = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');
final RegExp _whitespaceRegex = RegExp(r'\s');
final RegExp _upperAsciiRegex = RegExp(r'^[A-Z]$');
final RegExp _lowerAsciiRegex = RegExp(r'^[a-z]$');
final RegExp _letterRegex = RegExp(r'[A-Za-z]');
final RegExp _footnoteMarkerRegex = RegExp(r'^[\[\(]?[\d*†‡§]+[\]\)]?$');
final RegExp _multiWsRegex = RegExp(r'\s+');

/// Pure-Dart DOM-aware sentence segmenter aligned with `foliate-js/src/tts.js`,
/// extended with abbreviation handling, CJK punctuation, closing quotes,
/// footnote skipping, and ultra-long paragraph splitting.
class SentenceSegmenter {
  const SentenceSegmenter({
    this.maxSegmentLength = 400,
    this.skipLocalLinks = true,
  });

  final int maxSegmentLength;
  final bool skipLocalLinks;

  /// Segment an already-parsed XHTML/HTML document into structured TTS units.
  List<TtsSentenceUnit> segmentDocument(
    XmlDoc doc, {
    required int spineIndex,
    required String chapterTitle,
    String? spineCfi,
  }) {
    final root = doc.documentElement;
    final body = doc.body ?? root;
    final effectiveSpineCfi =
        (spineCfi != null && spineCfi.isNotEmpty)
            ? spineCfi
            : EpubCfiBuilder.fromSpineIndex(spineIndex);

    final units = <TtsSentenceUnit>[];
    final cfiCache = CfiIndexCache();
    var sentenceIndex = 0;
    var charOffset = 0;

    final blocks = _collectBlocks(body);
    for (final block in blocks) {
      final rawSpans = _splitBlockIntoRanges(block);
      for (final range in rawSpans) {
        final subRanges = _splitLongRange(block, range);
        for (final sub in subRanges) {
          final text = _normalizeSentenceText(
            block.text.substring(sub.start, sub.end),
          );
          if (text.isEmpty) continue;

          final startPos = block.resolveStart(sub.start);
          final endPos = block.resolveEnd(sub.end);
          String? cfi;
          if (startPos != null && endPos != null) {
            cfi = EpubCfiBuilder.buildRangeFromNodes(
              CfiEndpoint(node: startPos.node, offset: startPos.offset),
              CfiEndpoint(node: endPos.node, offset: endPos.offset),
              spineCfi: effectiveSpineCfi,
              root: root,
              indexCache: cfiCache,
            );
          }

          units.add(
            TtsSentenceUnit(
              spineIndex: spineIndex,
              chapterTitle: chapterTitle,
              sentenceIndex: sentenceIndex++,
              text: text,
              charOffset: charOffset,
              cfi: cfi,
              contextHash: TtsSentenceUnit.computeContextHash(text),
            ),
          );
          charOffset += text.length + 1;
        }
      }
    }

    return units;
  }

  /// Convenience wrapper that parses chapter markup first (strict XHTML with
  /// HTML5 fallback).
  List<TtsSentenceUnit> segmentMarkup(
    String markup, {
    required int spineIndex,
    required String chapterTitle,
    String? spineCfi,
    bool preferHtml = false,
  }) {
    if (markup.trim().isEmpty) return const [];
    final doc = XmlDoc.parseXhtmlOrHtml(markup, preferHtml: preferHtml);
    return segmentDocument(
      doc,
      spineIndex: spineIndex,
      chapterTitle: chapterTitle,
      spineCfi: spineCfi,
    );
  }

  /// Extract clean block-separated plain text from a parsed document.
  static String extractPlainText(
    XmlDoc doc, {
    bool skipLocalLinks = false,
  }) {
    final body = doc.body ?? doc.documentElement;
    final segmenter = SentenceSegmenter(skipLocalLinks: skipLocalLinks);
    final blocks = segmenter._collectBlocks(body);
    final buffer = StringBuffer();
    for (final block in blocks) {
      final line = block.text
          .split('\n')
          .map((s) => s.replaceAll(_multiWsRegex, ' ').trim())
          .where((s) => s.isNotEmpty)
          .join('\n');
      if (line.isEmpty) continue;
      if (buffer.isNotEmpty) buffer.write('\n');
      buffer.write(line);
    }
    return buffer.toString();
  }

  static String extractPlainTextFromMarkup(
    String markup, {
    bool preferHtml = false,
    bool skipLocalLinks = false,
  }) {
    if (markup.trim().isEmpty) return '';
    final doc = XmlDoc.parseXhtmlOrHtml(markup, preferHtml: preferHtml);
    return extractPlainText(doc, skipLocalLinks: skipLocalLinks);
  }

  /// Returns whether an anchor element looks like a footnote reference or
  /// local link matching `foliate-js/src/tts.js`.
  static bool isFootnoteAnchor(XmlEl anchor, {bool skipLocalLinks = true}) {
    final epubType = anchor.getAttributeNs(_epubOpsNs, 'type') ??
        anchor.getAttribute('epub:type') ??
        '';
    if (epubType.split(_whitespaceRegex).contains('noteref')) {
      return true;
    }

    final role = anchor.getAttribute('role') ?? '';
    if (role.split(_whitespaceRegex).contains('doc-noteref')) {
      return true;
    }

    final classAttr = (anchor.getAttribute('class') ?? '').toLowerCase();
    if (classAttr.contains('noteref') || classAttr.contains('footnote')) {
      return true;
    }

    final href = anchor.getAttribute('href')?.trim() ?? '';
    if (href.isEmpty) return false;

    final insideSup = anchor.parentNode?.localName.toLowerCase() == 'sup' ||
        anchor.childElements.any((el) => el.localName.toLowerCase() == 'sup');
    final text = anchor.textContent.trim();
    if (insideSup &&
        text.isNotEmpty &&
        _footnoteMarkerRegex.hasMatch(text)) {
      return true;
    }

    if (skipLocalLinks) {
      if (href.startsWith('#')) return true;
      if (!_urlSchemeRegex.hasMatch(href)) return true;
    }

    return false;
  }

  List<_BlockTextBuffer> _collectBlocks(XmlEl body) {
    final blocks = <_BlockTextBuffer>[];
    _BlockTextBuffer? current;
    XmlEl? currentBlockEl;

    void flush() {
      if (current != null && current!.text.trim().isNotEmpty) {
        blocks.add(current!);
      }
      current = null;
      currentBlockEl = null;
    }

    void walk(XmlNode node, {required bool insideSkippedAnchor}) {
      if (node is XmlEl) {
        final tag = node.localName.toLowerCase();
        if (_ignoredContainerTags.contains(tag)) return;
        if (tag == 'br') {
          if (current != null) {
            current!.appendVirtual('\n');
          }
          return;
        }
        final skipped = insideSkippedAnchor ||
            (tag == 'a' &&
                isFootnoteAnchor(node, skipLocalLinks: skipLocalLinks));
        if (skipped) return;

        final isBlock = kBlockTags.contains(tag);
        if (isBlock) flush();
        for (final child in node.children) {
          walk(child, insideSkippedAnchor: skipped);
        }
        if (isBlock) flush();
        return;
      }

      if (insideSkippedAnchor) return;
      if (node is XmlText || node is XmlCdata) {
        final value = node.textContent;
        if (value.isEmpty) return;
        final blockEl = _findBlockAncestor(node, fallback: body);
        if (!identical(blockEl, currentBlockEl)) {
          flush();
          currentBlockEl = blockEl;
          current = _BlockTextBuffer();
        }
        current!.appendNode(node, value);
      }
    }

    walk(body, insideSkippedAnchor: false);
    flush();
    return blocks;
  }

  XmlEl _findBlockAncestor(XmlNode node, {required XmlEl fallback}) {
    var cursor = node.parentNode;
    while (cursor != null) {
      if (kBlockTags.contains(cursor.localName.toLowerCase())) {
        return cursor;
      }
      cursor = cursor.parentNode;
    }
    return fallback;
  }

  List<_TextRange> _splitBlockIntoRanges(_BlockTextBuffer block) {
    final text = block.text;
    final len = text.length;
    final ranges = <_TextRange>[];
    var start = 0;
    var i = 0;

    while (i < len) {
      final ch = text[i];
      if (ch == '\n') {
        _emitTrimmedRange(ranges, text, start, i);
        i++;
        start = i;
        continue;
      }

      if (_isTerminatorCandidate(text, i)) {
        var end = i + 1;
        // Consume repeated terminator marks (e.g. `...`, `?!`, `！！`).
        if (ch == '.') {
          while (end < len && text[end] == '.') {
            end++;
          }
        } else {
          while (end < len && _isStrongTerminator(text[end])) {
            end++;
          }
        }
        // Advance past closing quotes/brackets immediately following the mark.
        while (end < len && _closingQuoteChars.contains(text[end])) {
          end++;
        }
        _emitTrimmedRange(ranges, text, start, end);
        start = end;
        i = end;
        continue;
      }

      i++;
    }

    _emitTrimmedRange(ranges, text, start, len);
    return ranges;
  }

  bool _isStrongTerminator(String ch) =>
      ch == '。' || ch == '！' || ch == '？' || ch == '!' || ch == '?';

  bool _isTerminatorCandidate(String text, int index) {
    final ch = text[index];
    if (ch == '。' || ch == '！' || ch == '？') {
      return true;
    }
    if (ch == '!' || ch == '?') {
      return true;
    }
    if (ch != '.') return false;

    final nextIndex = index + 1;
    final nextChar = nextIndex < text.length ? text[nextIndex] : null;

    // Ellipsis `...`: let the last dot decide.
    if (nextChar == '.') return false;

    // For trailing dot of an ellipsis followed by lowercase text (e.g.
    // "Wait... really?"), treat it as a mid-sentence pause instead of a hard
    // break.
    if (index > 0 && text[index - 1] == '.') {
      var look = nextIndex;
      while (look < text.length && _whitespaceRegex.hasMatch(text[look])) {
        look++;
      }
      if (look < text.length && _lowerAsciiRegex.hasMatch(text[look])) {
        return false;
      }
    }

    // Decimal numbers / URLs / filenames like `3.14` or `example.com`:
    // require end-of-block, whitespace, newline, closing quote, or CJK next.
    if (nextChar != null &&
        !_whitespaceRegex.hasMatch(nextChar) &&
        !_closingQuoteChars.contains(nextChar) &&
        !_isCjk(nextChar)) {
      return false;
    }

    // Check abbreviation or single uppercase initial before `.`.
    if (_isAbbreviationAtDot(text, index)) {
      return false;
    }

    return true;
  }

  bool _isAbbreviationAtDot(String text, int dotIndex) {
    // Walk backward across ASCII letters and dots inside the same token.
    var start = dotIndex;
    while (start > 0) {
      final prev = text[start - 1];
      if (_letterRegex.hasMatch(prev) || prev == '.') {
        start--;
      } else {
        break;
      }
    }
    final token = text.substring(start, dotIndex).toLowerCase();
    if (token.isEmpty) return false;

    if (_abbreviations.contains(token)) return true;

    // Also match dotted initialisms like `u.s`, `e.g`, `ph.d`, `a.m`.
    if (token.contains('.') &&
        token.split('.').every((part) => part.length == 1)) {
      return true;
    }

    // Single capital initial followed by space + uppercase letter (e.g. `J. K. Rowling`).
    final rawToken = text.substring(start, dotIndex);
    if (rawToken.length == 1 && _upperAsciiRegex.hasMatch(rawToken)) {
      var look = dotIndex + 1;
      while (look < text.length && text[look] == ' ') {
        look++;
      }
      if (look < text.length && _upperAsciiRegex.hasMatch(text[look])) {
        return true;
      }
    }

    return false;
  }

  bool _isCjk(String ch) {
    if (ch.isEmpty) return false;
    final code = ch.codeUnitAt(0);
    return (code >= 0x4E00 && code <= 0x9FFF) ||
        (code >= 0x3400 && code <= 0x4DBF) ||
        (code >= 0x3040 && code <= 0x30FF) ||
        (code >= 0xAC00 && code <= 0xD7AF);
  }

  List<_TextRange> _splitLongRange(_BlockTextBuffer block, _TextRange range) {
    final maxLen = maxSegmentLength;
    if (maxLen <= 0 || (range.end - range.start) <= maxLen) {
      return [range];
    }

    final text = block.text;
    final result = <_TextRange>[];
    var cursor = range.start;

    while (range.end - cursor > maxLen) {
      final windowEnd = cursor + maxLen;
      final minSplit = cursor + (maxLen ~/ 3);

      var splitAt = _findLastBreak(
        text,
        minSplit,
        windowEnd,
        const {'；', ';', '—', '–', '：', ':'},
      );
      splitAt ??= _findLastBreak(
        text,
        minSplit,
        windowEnd,
        const {'，', ',', '、'},
      );
      splitAt ??= _findLastWhitespace(text, minSplit, windowEnd);
      splitAt ??= windowEnd;

      _emitTrimmedRange(result, text, cursor, splitAt);
      cursor = splitAt;
      while (cursor < range.end && _whitespaceRegex.hasMatch(text[cursor])) {
        cursor++;
      }
    }

    _emitTrimmedRange(result, text, cursor, range.end);
    return result;
  }

  int? _findLastBreak(
    String text,
    int minIndex,
    int maxIndex,
    Set<String> chars,
  ) {
    for (var i = maxIndex - 1; i >= minIndex; i--) {
      if (chars.contains(text[i])) {
        var end = i + 1;
        while (end < maxIndex && _closingQuoteChars.contains(text[end])) {
          end++;
        }
        return end;
      }
    }
    return null;
  }

  int? _findLastWhitespace(String text, int minIndex, int maxIndex) {
    for (var i = maxIndex - 1; i >= minIndex; i--) {
      if (_whitespaceRegex.hasMatch(text[i])) {
        return i;
      }
    }
    return null;
  }

  void _emitTrimmedRange(
    List<_TextRange> ranges,
    String text,
    int rawStart,
    int rawEnd,
  ) {
    var start = rawStart;
    var end = rawEnd;
    while (start < end && _whitespaceRegex.hasMatch(text[start])) {
      start++;
    }
    while (end > start && _whitespaceRegex.hasMatch(text[end - 1])) {
      end--;
    }
    if (start < end) {
      ranges.add(_TextRange(start, end));
    }
  }

  String _normalizeSentenceText(String raw) =>
      raw.replaceAll(_multiWsRegex, ' ').trim();
}

final class _TextRange {
  const _TextRange(this.start, this.end);
  final int start;
  final int end;
}

final class _DomNodePos {
  const _DomNodePos(this.node, this.offset);
  final XmlNode node;
  final int offset;
}

final class _BlockSpan {
  const _BlockSpan({
    required this.node,
    required this.blockStart,
    required this.blockEnd,
  });

  final XmlNode node;
  final int blockStart;
  final int blockEnd;
}

final class _BlockTextBuffer {
  final StringBuffer _buffer = StringBuffer();
  final List<_BlockSpan> _spans = [];

  String get text => _buffer.toString();

  void appendNode(XmlNode node, String value) {
    final start = _buffer.length;
    _buffer.write(value);
    final end = _buffer.length;
    _spans.add(_BlockSpan(node: node, blockStart: start, blockEnd: end));
  }

  void appendVirtual(String value) {
    _buffer.write(value);
  }

  _DomNodePos? resolveStart(int offset) {
    for (final span in _spans) {
      if (span.blockEnd > offset) {
        final local = (offset - span.blockStart).clamp(0, span.blockEnd - span.blockStart);
        return _DomNodePos(span.node, local);
      }
    }
    return null;
  }

  _DomNodePos? resolveEnd(int offset) {
    for (var i = _spans.length - 1; i >= 0; i--) {
      final span = _spans[i];
      if (span.blockStart < offset) {
        final local = (offset - span.blockStart).clamp(0, span.blockEnd - span.blockStart);
        return _DomNodePos(span.node, local);
      }
    }
    return null;
  }
}
