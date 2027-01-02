import 'package:anx_reader/service/book_content/models.dart';

/// Mutable reading position cursor used by [TtsTextSource].
///
/// Keeping cursor state separate from playback lets producers (e.g.
/// `OnlineTts` prefetching) advance a cloned cursor across chapter boundaries
/// without mutating the active playback cursor.
final class TtsCursor {
  TtsCursor({
    required this.spineIndex,
    required this.sentenceIndex,
    this.cfi,
    this.chapterTitle = '',
  });

  int spineIndex;
  int sentenceIndex;
  String? cfi;
  String chapterTitle;

  TtsCursor copy() => TtsCursor(
        spineIndex: spineIndex,
        sentenceIndex: sentenceIndex,
        cfi: cfi,
        chapterTitle: chapterTitle,
      );

  void copyFrom(TtsCursor other) {
    spineIndex = other.spineIndex;
    sentenceIndex = other.sentenceIndex;
    cfi = other.cfi;
    chapterTitle = other.chapterTitle;
  }

  @override
  String toString() =>
      'TtsCursor(spine: $spineIndex, sentence: $sentenceIndex, cfi: $cfi, chapter: $chapterTitle)';
}

/// Immutable snapshot of book metadata used by TTS playback and `audio_service`
/// notifications so background playback never needs `epubPlayerKey`.
final class TtsBookContext {
  const TtsBookContext({
    required this.bookId,
    required this.title,
    required this.author,
    required this.coverFullPath,
    required this.filePath,
    this.initialCfi,
    this.initialChapterTitle = '',
    this.persistProgress = true,
  });

  final int bookId;
  final String title;
  final String author;
  final String coverFullPath;
  final String filePath;
  final String? initialCfi;
  final String initialChapterTitle;

  /// Set to `false` when previewing a temporary jump location (e.g. search
  /// result navigation with an explicit initial CFI).
  final bool persistProgress;
}

/// Abstract TTS text provider decoupling speech playback from WebView DOM.
abstract interface class TtsTextSource {
  /// Whether this source can run safely while the app/WebView is backgrounded.
  bool get isBackgroundSafe;

  /// Positions a new cursor near [cfi] (null/empty selects start or current
  /// viewport location depending on implementation).
  Future<TtsCursor> seekToCfi(String? cfi);

  /// Returns the sentence unit currently addressed by [cursor], or `null` when
  /// exhausted or empty.
  Future<TtsSentenceUnit?> current(TtsCursor cursor);

  /// Collects up to [count] upcoming units starting after [cursor] (or from
  /// [cursor] when [includeCurrent] is `true`). Implementations that support
  /// it cross chapter boundaries automatically. MUST NOT mutate [cursor].
  Future<List<TtsSentenceUnit>> peekNext(
    TtsCursor cursor,
    int count, {
    bool includeCurrent = false,
  });

  /// Advances [cursor] to the next unit (crossing chapters if needed) and
  /// returns it, or `null` at the end of the book.
  Future<TtsSentenceUnit?> advance(TtsCursor cursor);

  /// Moves [cursor] to the previous unit (crossing chapters if needed) and
  /// returns it, or `null` at the beginning of the book.
  Future<TtsSentenceUnit?> retreat(TtsCursor cursor);

  /// Jumps [cursor] by [delta] sections (typically `-1` or `+1`) to the first
  /// unit of the nearest non-empty target section, or `null` if out of bounds.
  Future<TtsSentenceUnit?> jumpToSection(TtsCursor cursor, int delta);

  /// Releases resources owned by this text source.
  Future<void> dispose();
}

/// Best-effort foreground view sink for highlighting and explicit navigation.
abstract interface class TtsHighlightSink {
  /// Best-effort highlight of [unit]. Must never throw or stall audio.
  ///
  /// When [scrollIntoView] is `false`, the view must NOT navigate or scroll
  /// the viewport. When [pushHistory] is `false` (auto-follow), cross-chapter
  /// turns avoid polluting reading navigation history.
  Future<void> highlightBestEffort(
    TtsSentenceUnit unit, {
    bool scrollIntoView = false,
    bool pushHistory = false,
    Duration timeout = const Duration(seconds: 2),
  });

  /// Explicitly navigates to [unit]'s chapter/location and highlights it.
  Future<void> locateAndHighlight(
    TtsSentenceUnit unit, {
    bool pushHistory = true,
    Duration timeout = const Duration(seconds: 5),
  });

  /// Clears any active TTS highlight overlay (best-effort).
  Future<void> clearHighlight();
}

typedef TtsProgressPersister = Future<void> Function(
  TtsBookContext book,
  TtsSentenceUnit unit,
);

typedef TtsMediaItemUpdater = void Function(
  TtsBookContext book,
  String chapterTitle,
);
