import 'package:anx_reader/service/book_content/book_content.dart';
import 'package:anx_reader/service/tts/tts_text_source.dart';

/// Pure-Dart [TtsTextSource] backed by [BookContentEngine].
///
/// Reads and segments chapters lazily on demand, caches a small LRU window of
/// segmented chapters, and advances/peeks seamlessly across chapter boundaries
/// without any WebView dependency.
class DartTtsTextSource implements TtsTextSource {
  DartTtsTextSource({
    required this.bookRef,
    BookContentEngine? engine,
    int maxCachedChapters = 4,
    this.maxSegmentLength = 400,
    this.skipLocalLinks = true,
  })  : _ownsEngine = false,
        _engine = engine ?? sharedBookContentEngine,
        _sentenceCache = LruCache<int, List<TtsSentenceUnit>>(
          maxEntries: maxCachedChapters,
        );

  final BookRef bookRef;
  final BookContentEngine _engine;
  final bool _ownsEngine;
  final int maxSegmentLength;
  final bool skipLocalLinks;
  final LruCache<int, List<TtsSentenceUnit>> _sentenceCache;

  int? _spineCount;
  List<bool>? _spineLinear;
  bool _hasAnyLinearSection = false;

  @override
  bool get isBackgroundSafe => true;

  Future<({int spineCount, List<bool> linearity})> _ensureSpineMeta() async {
    final cachedCount = _spineCount;
    final cachedLinear = _spineLinear;
    if (cachedCount != null && cachedLinear != null) {
      return (spineCount: cachedCount, linearity: cachedLinear);
    }

    final linearity = await _engine.getSpineLinearity(bookRef);
    final spineCount = linearity.length;
    _spineCount = spineCount;
    _spineLinear = linearity;
    _hasAnyLinearSection = linearity.any((isLinear) => isLinear);
    return (spineCount: spineCount, linearity: linearity);
  }

  bool _isLinearSection(int spineIndex, List<bool> linearity) {
    if (spineIndex < 0 || spineIndex >= linearity.length) return false;
    // If every spine item in a malformed book is marked non-linear, treat all
    // items as readable instead of rendering the entire book empty.
    if (!_hasAnyLinearSection) return true;
    return linearity[spineIndex];
  }

  Future<List<TtsSentenceUnit>> _loadSentences(int spineIndex) async {
    final cached = _sentenceCache.get(spineIndex);
    if (cached != null) return cached;

    final sentences = await _engine.readChapterSentences(
      bookRef,
      spineIndex,
      maxSegmentLength: maxSegmentLength,
      skipLocalLinks: skipLocalLinks,
    );
    _sentenceCache.put(spineIndex, sentences);
    return sentences;
  }

  Future<int?> _findLinearNonEmptySection(
    int startIndex, {
    required int direction,
    required List<bool> linearity,
  }) async {
    var idx = startIndex;
    while (idx >= 0 && idx < linearity.length) {
      if (_isLinearSection(idx, linearity)) {
        final sentences = await _loadSentences(idx);
        if (sentences.isNotEmpty) return idx;
      }
      idx += direction;
    }
    return null;
  }

  int _resolveSentenceIndex(
    List<TtsSentenceUnit> sentences,
    String rawCfi,
    ParsedCfi parsed,
  ) {
    if (sentences.isEmpty) return 0;

    final hasLocalPath =
        parsed.isRange || (parsed.segments != null && parsed.segments!.length > 1);
    if (!hasLocalPath) return 0;

    late final String targetStart;
    try {
      targetStart = EpubCfiBuilder.collapse(rawCfi);
    } catch (_) {
      return 0;
    }

    var comparedAny = false;
    for (var i = 0; i < sentences.length; i++) {
      final sentenceCfi = sentences[i].cfi;
      if (sentenceCfi == null || sentenceCfi.isEmpty) continue;
      try {
        final sentenceEnd = EpubCfiBuilder.collapse(sentenceCfi, toEnd: true);
        comparedAny = true;
        if (EpubCfiBuilder.compare(sentenceEnd, targetStart) > 0) {
          return i;
        }
      } catch (_) {
        // Ignore a single malformed sentence CFI and keep scanning.
      }
    }
    return comparedAny ? sentences.length - 1 : 0;
  }

  @override
  Future<TtsCursor> seekToCfi(String? cfi) async {
    final meta = await _ensureSpineMeta();
    final spineCount = meta.spineCount;
    final linearity = meta.linearity;
    if (spineCount <= 0) {
      return TtsCursor(spineIndex: 0, sentenceIndex: 0, cfi: cfi);
    }

    int? targetSpine;
    ParsedCfi? parsed;
    final trimmed = cfi?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      try {
        parsed = EpubCfiBuilder.parse(trimmed);
        final parsedSpine = EpubCfiBuilder.toSpineIndex(parsed);
        if (parsedSpine != null) {
          targetSpine = parsedSpine.clamp(0, spineCount - 1);
        }
      } catch (_) {
        parsed = null;
        targetSpine = null;
      }
    }

    int resolvedSpine;
    List<TtsSentenceUnit> sentences;
    if (targetSpine != null) {
      resolvedSpine = targetSpine;
      sentences = await _loadSentences(resolvedSpine);
    } else {
      final firstLinear = await _findLinearNonEmptySection(
        0,
        direction: 1,
        linearity: linearity,
      );
      if (firstLinear == null) {
        return TtsCursor(spineIndex: 0, sentenceIndex: 0, cfi: cfi);
      }
      resolvedSpine = firstLinear;
      sentences = await _loadSentences(resolvedSpine);
    }

    if (sentences.isEmpty) {
      final nextNonEmpty = await _findLinearNonEmptySection(
        resolvedSpine + 1,
        direction: 1,
        linearity: linearity,
      );
      if (nextNonEmpty != null) {
        resolvedSpine = nextNonEmpty;
        sentences = await _loadSentences(resolvedSpine);
        parsed = null; // Moved to a subsequent linear chapter; start at sentence 0.
      } else {
        final prevNonEmpty = await _findLinearNonEmptySection(
          resolvedSpine - 1,
          direction: -1,
          linearity: linearity,
        );
        if (prevNonEmpty == null) {
          return TtsCursor(spineIndex: 0, sentenceIndex: 0, cfi: cfi);
        }
        resolvedSpine = prevNonEmpty;
        sentences = await _loadSentences(resolvedSpine);
        parsed = null;
      }
    }

    final resolvedSentence =
        (parsed != null && targetSpine != null && resolvedSpine == targetSpine)
            ? _resolveSentenceIndex(sentences, trimmed, parsed)
            : 0;
    final unit = sentences[resolvedSentence];
    return TtsCursor(
      spineIndex: unit.spineIndex,
      sentenceIndex: unit.sentenceIndex,
      cfi: unit.cfi,
      chapterTitle: unit.chapterTitle,
    );
  }

  @override
  Future<TtsSentenceUnit?> current(TtsCursor cursor) async {
    final meta = await _ensureSpineMeta();
    final spineCount = meta.spineCount;
    final linearity = meta.linearity;
    if (spineCount <= 0) return null;

    final startSpine = cursor.spineIndex.clamp(0, spineCount - 1);
    final startSentence = cursor.sentenceIndex < 0 ? 0 : cursor.sentenceIndex;

    final initialSentences = await _loadSentences(startSpine);
    if (startSentence < initialSentences.length) {
      return initialSentences[startSentence];
    }

    final nextLinear = await _findLinearNonEmptySection(
      startSpine + 1,
      direction: 1,
      linearity: linearity,
    );
    if (nextLinear == null) return null;
    final nextSentences = await _loadSentences(nextLinear);
    return nextSentences.isEmpty ? null : nextSentences.first;
  }

  @override
  Future<List<TtsSentenceUnit>> peekNext(
    TtsCursor cursor,
    int count, {
    bool includeCurrent = false,
  }) async {
    if (count <= 0) return const [];
    final meta = await _ensureSpineMeta();
    final spineCount = meta.spineCount;
    final linearity = meta.linearity;
    if (spineCount <= 0) return const [];

    final results = <TtsSentenceUnit>[];
    final startSpine = cursor.spineIndex < 0 ? 0 : cursor.spineIndex;
    var sIdx = startSpine;
    var sentIdx = includeCurrent ? cursor.sentenceIndex : cursor.sentenceIndex + 1;
    if (sentIdx < 0) sentIdx = 0;

    while (results.length < count && sIdx < spineCount) {
      // Allow finishing the section the cursor is already in (even if sought
      // directly to an auxiliary item), but skip all non-linear items when
      // advancing across section boundaries.
      if (sIdx != startSpine && !_isLinearSection(sIdx, linearity)) {
        sIdx++;
        sentIdx = 0;
        continue;
      }

      final sentences = await _loadSentences(sIdx);
      if (sentIdx < sentences.length) {
        final remaining = count - results.length;
        final end = (sentIdx + remaining).clamp(0, sentences.length);
        results.addAll(sentences.sublist(sentIdx, end));
        sentIdx = end;
      }
      if (sentIdx >= sentences.length) {
        sIdx++;
        sentIdx = 0;
      }
    }

    return results;
  }

  @override
  Future<TtsSentenceUnit?> advance(TtsCursor cursor) async {
    final meta = await _ensureSpineMeta();
    final spineCount = meta.spineCount;
    final linearity = meta.linearity;
    if (spineCount <= 0) return null;

    final startSpine = cursor.spineIndex < 0 ? 0 : cursor.spineIndex;
    final nextSentIdx = cursor.sentenceIndex + 1;

    if (startSpine < spineCount) {
      final currentSentences = await _loadSentences(startSpine);
      final clampedNext = nextSentIdx < 0 ? 0 : nextSentIdx;
      if (clampedNext < currentSentences.length) {
        final unit = currentSentences[clampedNext];
        cursor
          ..spineIndex = unit.spineIndex
          ..sentenceIndex = unit.sentenceIndex
          ..cfi = unit.cfi
          ..chapterTitle = unit.chapterTitle;
        return unit;
      }
    }

    final nextLinear = await _findLinearNonEmptySection(
      startSpine + 1,
      direction: 1,
      linearity: linearity,
    );
    if (nextLinear == null) return null;

    final nextSentences = await _loadSentences(nextLinear);
    if (nextSentences.isEmpty) return null;
    final unit = nextSentences.first;
    cursor
      ..spineIndex = unit.spineIndex
      ..sentenceIndex = unit.sentenceIndex
      ..cfi = unit.cfi
      ..chapterTitle = unit.chapterTitle;
    return unit;
  }

  @override
  Future<TtsSentenceUnit?> retreat(TtsCursor cursor) async {
    final meta = await _ensureSpineMeta();
    final spineCount = meta.spineCount;
    final linearity = meta.linearity;
    if (spineCount <= 0) return null;

    final startSpine = cursor.spineIndex.clamp(0, spineCount - 1);
    final prevSentIdx = cursor.sentenceIndex - 1;

    if (prevSentIdx >= 0) {
      final currentSentences = await _loadSentences(startSpine);
      if (currentSentences.isNotEmpty) {
        final resolvedIdx = prevSentIdx >= currentSentences.length
            ? currentSentences.length - 1
            : prevSentIdx;
        final unit = currentSentences[resolvedIdx];
        cursor
          ..spineIndex = unit.spineIndex
          ..sentenceIndex = unit.sentenceIndex
          ..cfi = unit.cfi
          ..chapterTitle = unit.chapterTitle;
        return unit;
      }
    }

    final prevLinear = await _findLinearNonEmptySection(
      startSpine - 1,
      direction: -1,
      linearity: linearity,
    );
    if (prevLinear == null) return null;

    final prevSentences = await _loadSentences(prevLinear);
    if (prevSentences.isEmpty) return null;
    final unit = prevSentences.last;
    cursor
      ..spineIndex = unit.spineIndex
      ..sentenceIndex = unit.sentenceIndex
      ..cfi = unit.cfi
      ..chapterTitle = unit.chapterTitle;
    return unit;
  }

  @override
  Future<TtsSentenceUnit?> jumpToSection(TtsCursor cursor, int delta) async {
    if (delta == 0) return current(cursor);
    final meta = await _ensureSpineMeta();
    final spineCount = meta.spineCount;
    final linearity = meta.linearity;
    if (spineCount <= 0) return null;

    final direction = delta > 0 ? 1 : -1;
    final steps = delta.abs();
    var currentIdx = cursor.spineIndex;
    int? found;
    for (var step = 0; step < steps; step++) {
      found = await _findLinearNonEmptySection(
        currentIdx + direction,
        direction: direction,
        linearity: linearity,
      );
      if (found == null) return null;
      currentIdx = found;
    }
    if (found == null) return null;

    final sentences = await _loadSentences(found);
    if (sentences.isEmpty) return null;

    final unit = sentences.first;
    cursor
      ..spineIndex = unit.spineIndex
      ..sentenceIndex = unit.sentenceIndex
      ..cfi = unit.cfi
      ..chapterTitle = unit.chapterTitle;
    return unit;
  }

  @override
  Future<void> dispose() async {
    _sentenceCache.clear();
    if (_ownsEngine) {
      _engine.evictBook(bookRef);
    }
  }
}
