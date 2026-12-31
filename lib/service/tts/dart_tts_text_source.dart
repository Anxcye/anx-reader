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

  @override
  bool get isBackgroundSafe => true;

  Future<int> _ensureSpineCount() async {
    return _spineCount ??= await _engine.getSpineCount(bookRef);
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

  Future<int?> _findNonEmptySection(
    int startIndex, {
    required int direction,
    required int spineCount,
  }) async {
    var idx = startIndex;
    while (idx >= 0 && idx < spineCount) {
      final sentences = await _loadSentences(idx);
      if (sentences.isNotEmpty) return idx;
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
    final spineCount = await _ensureSpineCount();
    if (spineCount <= 0) {
      return TtsCursor(spineIndex: 0, sentenceIndex: 0, cfi: cfi);
    }

    var targetSpine = 0;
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
        targetSpine = 0;
      }
    }

    var resolvedSpine = targetSpine;
    var sentences = await _loadSentences(resolvedSpine);
    if (sentences.isEmpty) {
      final nextNonEmpty = await _findNonEmptySection(
        resolvedSpine + 1,
        direction: 1,
        spineCount: spineCount,
      );
      if (nextNonEmpty != null) {
        resolvedSpine = nextNonEmpty;
        sentences = await _loadSentences(resolvedSpine);
        parsed = null; // Moved to a subsequent chapter; start from sentence 0.
      } else {
        final prevNonEmpty = await _findNonEmptySection(
          resolvedSpine - 1,
          direction: -1,
          spineCount: spineCount,
        );
        if (prevNonEmpty == null) {
          return TtsCursor(spineIndex: 0, sentenceIndex: 0, cfi: cfi);
        }
        resolvedSpine = prevNonEmpty;
        sentences = await _loadSentences(resolvedSpine);
        parsed = null;
      }
    }

    final resolvedSentence = (parsed != null && resolvedSpine == targetSpine)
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
    final spineCount = await _ensureSpineCount();
    if (spineCount <= 0) return null;

    var sIdx = cursor.spineIndex.clamp(0, spineCount - 1);
    var sentIdx = cursor.sentenceIndex < 0 ? 0 : cursor.sentenceIndex;

    while (sIdx < spineCount) {
      final sentences = await _loadSentences(sIdx);
      if (sentIdx < sentences.length) {
        return sentences[sentIdx];
      }
      sIdx++;
      sentIdx = 0;
    }
    return null;
  }

  @override
  Future<List<TtsSentenceUnit>> peekNext(
    TtsCursor cursor,
    int count, {
    bool includeCurrent = false,
  }) async {
    if (count <= 0) return const [];
    final spineCount = await _ensureSpineCount();
    if (spineCount <= 0) return const [];

    final results = <TtsSentenceUnit>[];
    var sIdx = cursor.spineIndex < 0 ? 0 : cursor.spineIndex;
    var sentIdx = includeCurrent ? cursor.sentenceIndex : cursor.sentenceIndex + 1;
    if (sentIdx < 0) sentIdx = 0;

    while (results.length < count && sIdx < spineCount) {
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
    final spineCount = await _ensureSpineCount();
    if (spineCount <= 0) return null;

    var sIdx = cursor.spineIndex < 0 ? 0 : cursor.spineIndex;
    var sentIdx = cursor.sentenceIndex + 1;
    if (sentIdx < 0) sentIdx = 0;

    while (sIdx < spineCount) {
      final sentences = await _loadSentences(sIdx);
      if (sentIdx < sentences.length) {
        final unit = sentences[sentIdx];
        cursor
          ..spineIndex = unit.spineIndex
          ..sentenceIndex = unit.sentenceIndex
          ..cfi = unit.cfi
          ..chapterTitle = unit.chapterTitle;
        return unit;
      }
      sIdx++;
      sentIdx = 0;
    }
    return null;
  }

  @override
  Future<TtsSentenceUnit?> retreat(TtsCursor cursor) async {
    final spineCount = await _ensureSpineCount();
    if (spineCount <= 0) return null;

    var sIdx = cursor.spineIndex.clamp(0, spineCount - 1);
    var sentIdx = cursor.sentenceIndex - 1;

    while (sIdx >= 0) {
      final sentences = await _loadSentences(sIdx);
      if (sentences.isNotEmpty) {
        if (sentIdx >= sentences.length) {
          sentIdx = sentences.length - 1;
        }
        if (sentIdx >= 0) {
          final unit = sentences[sentIdx];
          cursor
            ..spineIndex = unit.spineIndex
            ..sentenceIndex = unit.sentenceIndex
            ..cfi = unit.cfi
            ..chapterTitle = unit.chapterTitle;
          return unit;
        }
      }
      sIdx--;
      if (sIdx >= 0) {
        final prevSentences = await _loadSentences(sIdx);
        sentIdx = prevSentences.length - 1;
      }
    }
    return null;
  }

  @override
  Future<TtsSentenceUnit?> jumpToSection(TtsCursor cursor, int delta) async {
    if (delta == 0) return current(cursor);
    final spineCount = await _ensureSpineCount();
    if (spineCount <= 0) return null;

    final direction = delta > 0 ? 1 : -1;
    final found = await _findNonEmptySection(
      cursor.spineIndex + delta,
      direction: direction,
      spineCount: spineCount,
    );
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
