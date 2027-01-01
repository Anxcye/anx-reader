import 'dart:async';

import 'package:anx_reader/service/book_content/book_content.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/service/tts/dart_tts_text_source.dart';
import 'package:anx_reader/service/tts/tts_text_source.dart';
import 'package:anx_reader/service/tts/webview_tts_text_source.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:flutter/foundation.dart';

/// Single control plane coordinating TTS text cursors, chapter-boundary
/// persistence, `audio_service` MediaItem updates, silent fallback to WebView,
/// and best-effort foreground highlight sync.
class TtsPlaybackCoordinator {
  TtsPlaybackCoordinator({
    TtsProgressPersister? onPersistProgress,
    TtsMediaItemUpdater? onMediaItemUpdate,
  })  : _onPersistProgress = onPersistProgress,
        _onMediaItemUpdate = onMediaItemUpdate;

  static final TtsPlaybackCoordinator instance = TtsPlaybackCoordinator();

  TtsProgressPersister? _onPersistProgress;
  TtsMediaItemUpdater? _onMediaItemUpdate;

  TtsBookContext? _bookContext;
  TtsTextSource? _activeSource;
  TtsTextSource? _fallbackSource;
  bool _usingFallback = false;

  TtsHighlightSink? _highlightSink;
  Object? _highlightSinkOwner;
  int? _highlightSinkBookId;

  TtsCursor? _playbackCursor;
  TtsSentenceUnit? _currentUnit;
  int? _lastObservedSpineIndex;
  String? _lastMediaChapterTitle;
  String? _lastPersistedCfi;

  int _bookGeneration = 0;
  int _sessionGeneration = 0;
  int _sourceGeneration = 0;
  int _autoNavigatingDepth = 0;
  DateTime? _lastAutoNavigateEnd;
  static const Duration _autoNavigateGraceWindow = Duration(milliseconds: 600);

  /// Notifies UI widgets (e.g. "Locate reading position") when the active TTS
  /// sentence changes.
  final ValueNotifier<TtsSentenceUnit?> currentUnitNotifier =
      ValueNotifier<TtsSentenceUnit?>(null);

  /// Whether the foreground reader viewport automatically follows the active
  /// TTS sentence. Defaults to `true`; paused automatically when the user
  /// manually turns pages, and resumed when the user taps Locate.
  final ValueNotifier<bool> isFollowingNotifier = ValueNotifier<bool>(true);

  TtsBookContext? get currentBook => _bookContext;
  TtsCursor? get playbackCursor => _playbackCursor;
  TtsSentenceUnit? get currentUnit => _currentUnit;
  bool get isUsingFallback => _usingFallback;
  bool get hasConfiguredBook => _bookContext != null && _activeSource != null;
  int get bookGeneration => _bookGeneration;
  int get sessionGeneration => _sessionGeneration;
  int get sourceGeneration => _sourceGeneration;
  bool get isFollowing => isFollowingNotifier.value;

  /// True while an auto-follow / locate navigation is in flight or within the
  /// short post-navigation settle window so `onRelocated` does not treat our
  /// own viewport jump as manual user scrolling.
  bool get isAutoNavigating {
    if (_autoNavigatingDepth > 0) return true;
    final ended = _lastAutoNavigateEnd;
    if (ended == null) return false;
    return DateTime.now().difference(ended) < _autoNavigateGraceWindow;
  }

  void pauseFollowing() {
    if (isFollowingNotifier.value) {
      isFollowingNotifier.value = false;
    }
  }

  void resumeFollowing() {
    if (!isFollowingNotifier.value) {
      isFollowingNotifier.value = true;
    }
  }

  String get currentChapterTitle {
    final unitTitle = _currentUnit?.chapterTitle;
    if (unitTitle != null && unitTitle.isNotEmpty) return unitTitle;
    final initial = _bookContext?.initialChapterTitle;
    if (initial != null && initial.isNotEmpty) return initial;
    return _bookContext?.title ?? '';
  }

  /// Registers persistence and notification callbacks (typically wired once by
  /// `TtsHandler`).
  void configureCallbacks({
    TtsProgressPersister? onPersistProgress,
    TtsMediaItemUpdater? onMediaItemUpdate,
  }) {
    _onPersistProgress = onPersistProgress;
    _onMediaItemUpdate = onMediaItemUpdate;
  }

  /// Attaches a foreground [TtsHighlightSink]. Returns an ownership token that
  /// should be passed to [detachHighlightSink] on widget disposal.
  Object attachHighlightSink(
    TtsHighlightSink sink, {
    int? bookId,
  }) {
    final token = Object();
    _highlightSink = sink;
    _highlightSinkOwner = token;
    _highlightSinkBookId = bookId;
    return token;
  }

  void detachHighlightSink(Object token) {
    if (identical(_highlightSinkOwner, token)) {
      _highlightSink = null;
      _highlightSinkOwner = null;
      _highlightSinkBookId = null;
    }
  }

  TtsHighlightSink? get _activeHighlightSink {
    final sink = _highlightSink;
    if (sink == null) return null;
    final bookId = _bookContext?.bookId;
    if (_highlightSinkBookId != null &&
        bookId != null &&
        _highlightSinkBookId != bookId) {
      return null;
    }
    return sink;
  }

  /// Builds the primary + optional fallback text source using the pure-Dart
  /// engine for supported formats (EPUB/FB2/MOBI/AZW3) with automatic WebView
  /// fallback, while keeping PDF on WebView.
  static ({TtsTextSource primary, TtsTextSource? fallback}) createTextSources({
    required TtsBookContext book,
    required TypedReaderBridge? Function() bridgeProvider,
    String Function()? chapterTitleProvider,
    BookContentEngine? engine,
    bool? useNativeEngine,
  }) {
    final webViewSource = WebViewTtsTextSource(
      bridgeProvider: bridgeProvider,
      chapterTitleProvider: chapterTitleProvider,
    );
    final enableNative = useNativeEngine ?? true;
    if (!enableNative) {
      AnxLog.info(
        'TTS: native book engine disabled by preference; using WebViewTtsTextSource',
      );
      return (primary: webViewSource, fallback: null);
    }

    final format = detectBookFormat(book.filePath);
    if (format == BookFormat.unknown) {
      AnxLog.info(
        'TTS: unsupported format for native engine (${book.filePath}); falling back to WebViewTtsTextSource',
      );
      return (primary: webViewSource, fallback: null);
    }

    final dartSource = DartTtsTextSource(
      bookRef: BookRef(
        path: book.filePath,
        format: format,
        cacheKey: '${book.bookId}:${book.filePath}',
      ),
      engine: engine,
    );
    return (primary: dartSource, fallback: webViewSource);
  }

  /// Configures the coordinator for a book session with explicit sources.
  ///
  /// Transitions generations and active book state synchronously BEFORE
  /// awaiting disposal of previous sources so any in-flight async operations
  /// belonging to the previous book are immediately invalidated and discarded.
  Future<void> configureSession({
    required TtsBookContext book,
    required TtsTextSource primarySource,
    TtsTextSource? fallbackSource,
    TtsHighlightSink? highlightSink,
  }) async {
    final previousPrimary = _activeSource;
    final previousFallback = _fallbackSource;

    _bookGeneration++;
    _sessionGeneration++;
    _sourceGeneration++;
    _bookContext = book;
    _activeSource = primarySource;
    _fallbackSource = fallbackSource;
    _usingFallback = false;
    _playbackCursor = null;
    _setCurrentUnit(null);
    _lastObservedSpineIndex = null;
    _lastMediaChapterTitle = null;
    _lastPersistedCfi = null;
    isFollowingNotifier.value = true;
    if (highlightSink != null) {
      attachHighlightSink(highlightSink, bookId: book.bookId);
    }

    await _disposeSpecificSources(previousPrimary, previousFallback);
  }

  Future<void> _disposeSpecificSources(
    TtsTextSource? primary,
    TtsTextSource? fallback,
  ) async {
    try {
      await primary?.dispose();
    } catch (_) {}
    if (fallback != null && !identical(fallback, primary)) {
      try {
        await fallback.dispose();
      } catch (_) {}
    }
  }

  bool _isCurrentGeneration({
    int? bookGeneration,
    int? sessionGeneration,
  }) {
    if (bookGeneration != null && bookGeneration != _bookGeneration) {
      return false;
    }
    if (sessionGeneration != null && sessionGeneration != _sessionGeneration) {
      return false;
    }
    return true;
  }

  void _setCurrentUnit(TtsSentenceUnit? unit) {
    _currentUnit = unit;
    currentUnitNotifier.value = unit;
  }

  TtsTextSource _requireSource() {
    final source = _activeSource;
    if (source == null) {
      throw StateError('TtsPlaybackCoordinator has no active TtsTextSource');
    }
    return source;
  }

  /// Returns a cloned cursor safe for producers (`OnlineTts` / Android queue)
  /// to advance independently across chapter boundaries.
  TtsCursor? createPrefetchCursor() => _playbackCursor?.copy();

  /// Seeks to [cfi] (or `book.initialCfi`), initializes the playback cursor,
  /// emits the initial `MediaItem`, and returns the starting sentence unit.
  ///
  /// Does NOT persist progress immediately — persistence happens only on
  /// chapter change and pause/stop.
  Future<TtsSentenceUnit?> start({String? cfi}) async {
    final bookGen = _bookGeneration;
    final targetCfi = cfi ?? _bookContext?.initialCfi;
    final opSessionGen = ++_sessionGeneration;

    final result = await _executeWithFallback<
        ({TtsCursor cursor, TtsSentenceUnit? unit})?>(
      'seekToCfi',
      bookGeneration: bookGen,
      sessionGeneration: opSessionGen,
      (source) async {
        final cursor = await source.seekToCfi(targetCfi);
        if (!_isCurrentGeneration(
          bookGeneration: bookGen,
          sessionGeneration: opSessionGen,
        )) {
          return null;
        }
        final unit = await source.current(cursor);
        return (cursor: cursor, unit: unit);
      },
      reseekFallback: false,
    );

    if (result == null ||
        !_isCurrentGeneration(
          bookGeneration: bookGen,
          sessionGeneration: opSessionGen,
        )) {
      return null;
    }

    _playbackCursor = result.cursor;
    _lastObservedSpineIndex = result.unit?.spineIndex ?? result.cursor.spineIndex;
    _lastMediaChapterTitle = null;
    isFollowingNotifier.value = true;
    _setCurrentUnit(result.unit);
    if (result.unit != null) {
      _notifyMediaItem(result.unit!, expectedBookGeneration: bookGen);
      _dispatchHighlightBestEffort(
        result.unit!,
        expectedBookGeneration: bookGen,
      );
    }
    return result.unit;
  }

  /// Returns the current unit at [playbackCursor], initializing if needed.
  Future<TtsSentenceUnit?> ensureCurrent() async {
    final cursor = _playbackCursor;
    if (cursor == null) {
      return start();
    }
    final bookGen = _bookGeneration;
    final sessionGen = _sessionGeneration;
    final cursorCopy = cursor.copy();
    return _executeWithFallback<TtsSentenceUnit?>(
      'current',
      bookGeneration: bookGen,
      sessionGeneration: sessionGen,
      (source) => source.current(cursorCopy),
      onFallbackCursor: cursorCopy.copyFrom,
    );
  }

  /// Peeks up to [count] upcoming units starting at [prefetchCursor] WITHOUT
  /// mutating [playbackCursor]. Advances [prefetchCursor] to the last returned
  /// unit so subsequent calls continue seamlessly across chapter boundaries.
  Future<List<TtsSentenceUnit>> peekNextFrom(
    TtsCursor prefetchCursor,
    int count, {
    bool includeCurrent = false,
    int? expectedBookGeneration,
    int? expectedSessionGeneration,
  }) async {
    if (count <= 0) return const [];
    final bookGen = expectedBookGeneration ?? _bookGeneration;
    final sessionGen = expectedSessionGeneration ?? _sessionGeneration;
    if (!_isCurrentGeneration(
      bookGeneration: bookGen,
      sessionGeneration: sessionGen,
    )) {
      return const [];
    }
    final cursorCopy = prefetchCursor.copy();
    final units = await _executeWithFallback<List<TtsSentenceUnit>>(
      'peekNext',
      bookGeneration: bookGen,
      sessionGeneration: sessionGen,
      (source) => source.peekNext(
        cursorCopy,
        count,
        includeCurrent: includeCurrent,
      ),
      onFallbackCursor: cursorCopy.copyFrom,
    );
    if (units == null ||
        !_isCurrentGeneration(
          bookGeneration: bookGen,
          sessionGeneration: sessionGen,
        )) {
      return const [];
    }
    if (units.isNotEmpty) {
      final last = units.last;
      prefetchCursor
        ..spineIndex = last.spineIndex
        ..sentenceIndex = last.sentenceIndex
        ..cfi = last.cfi
        ..chapterTitle = last.chapterTitle;
    }
    return units;
  }

  /// Advances [playbackCursor] and emits chapter change / MediaItem /
  /// persistence / highlight side effects when [notifyUnitStarted] is `true`.
  Future<TtsSentenceUnit?> advance({
    bool notifyUnitStarted = true,
    int? expectedBookGeneration,
    int? expectedSessionGeneration,
  }) async {
    final bookGen = expectedBookGeneration ?? _bookGeneration;
    final sessionGen = expectedSessionGeneration ?? _sessionGeneration;
    if (!_isCurrentGeneration(
      bookGeneration: bookGen,
      sessionGeneration: sessionGen,
    )) {
      return null;
    }
    final cursor = _playbackCursor;
    if (cursor == null) {
      return start();
    }
    final cursorCopy = cursor.copy();
    final unit = await _executeWithFallback<TtsSentenceUnit?>(
      'advance',
      bookGeneration: bookGen,
      sessionGeneration: sessionGen,
      (source) => source.advance(cursorCopy),
      onFallbackCursor: cursorCopy.copyFrom,
    );
    if (!_isCurrentGeneration(
      bookGeneration: bookGen,
      sessionGeneration: sessionGen,
    )) {
      return null;
    }
    if (unit != null) {
      _playbackCursor = cursorCopy;
      if (notifyUnitStarted) {
        await onUnitStarted(
          unit,
          expectedBookGeneration: bookGen,
          expectedSessionGeneration: sessionGen,
        );
      }
    }
    return unit;
  }

  /// Moves [playbackCursor] backward (crossing chapters if needed).
  Future<TtsSentenceUnit?> retreat() async {
    final bookGen = _bookGeneration;
    if (_playbackCursor == null) {
      return start();
    }
    final opSessionGen = ++_sessionGeneration;
    final cursorCopy = _playbackCursor!.copy();
    final unit = await _executeWithFallback<TtsSentenceUnit?>(
      'retreat',
      bookGeneration: bookGen,
      sessionGeneration: opSessionGen,
      (source) => source.retreat(cursorCopy),
      onFallbackCursor: cursorCopy.copyFrom,
    );
    if (unit == null ||
        !_isCurrentGeneration(
          bookGeneration: bookGen,
          sessionGeneration: opSessionGen,
        )) {
      return null;
    }
    _playbackCursor = cursorCopy;
    await onUnitStarted(
      unit,
      expectedBookGeneration: bookGen,
      expectedSessionGeneration: opSessionGen,
    );
    return unit;
  }

  /// Jumps [playbackCursor] by [delta] sections (`-1` or `+1`) to the first
  /// non-empty sentence of that section.
  Future<TtsSentenceUnit?> jumpToSection(int delta) async {
    final bookGen = _bookGeneration;
    if (_playbackCursor == null) {
      await start();
      if (_bookGeneration != bookGen || _playbackCursor == null) return null;
    }
    final opSessionGen = ++_sessionGeneration;
    final cursorCopy = _playbackCursor!.copy();
    final unit = await _executeWithFallback<TtsSentenceUnit?>(
      'jumpToSection',
      bookGeneration: bookGen,
      sessionGeneration: opSessionGen,
      (source) => source.jumpToSection(cursorCopy, delta),
      onFallbackCursor: cursorCopy.copyFrom,
    );
    if (unit == null ||
        !_isCurrentGeneration(
          bookGeneration: bookGen,
          sessionGeneration: opSessionGen,
        )) {
      return null;
    }
    _playbackCursor = cursorCopy;
    await onUnitStarted(
      unit,
      expectedBookGeneration: bookGen,
      expectedSessionGeneration: opSessionGen,
    );
    return unit;
  }

  /// Synchronizes playback metadata when [unit] actually begins speaking.
  ///
  /// - Updates `MediaItem` and persists `lastReadPosition` ONLY when crossing
  ///   into a different chapter (`spineIndex` changed).
  /// - Fires best-effort non-scrolling foreground highlight without awaiting it,
  ///   so a hung/disposed/throwing WebView can never stall audio playback.
  Future<void> onUnitStarted(
    TtsSentenceUnit unit, {
    bool syncCursor = false,
    int? expectedBookGeneration,
    int? expectedSessionGeneration,
  }) async {
    if (!_isCurrentGeneration(
      bookGeneration: expectedBookGeneration,
      sessionGeneration: expectedSessionGeneration,
    )) {
      return;
    }
    final bookGen = _bookGeneration;

    if (syncCursor) {
      _playbackCursor = TtsCursor(
        spineIndex: unit.spineIndex,
        sentenceIndex: unit.sentenceIndex,
        cfi: unit.cfi,
        chapterTitle: unit.chapterTitle,
      );
    }

    final previousSpine = _lastObservedSpineIndex;
    final chapterChanged =
        previousSpine != null && unit.spineIndex != previousSpine;
    _lastObservedSpineIndex = unit.spineIndex;
    _setCurrentUnit(unit);

    if (chapterChanged || _lastMediaChapterTitle == null) {
      _notifyMediaItem(unit, expectedBookGeneration: bookGen);
    }
    if (chapterChanged) {
      await _persistPosition(unit, expectedBookGeneration: bookGen);
    }
    _dispatchHighlightBestEffort(unit, expectedBookGeneration: bookGen);
  }

  /// Called when playback pauses; persists the current `lastReadPosition`.
  Future<void> onPaused() async {
    await persistCurrentPosition();
  }

  /// Called when playback stops; persists `lastReadPosition` and clears
  /// highlight overlay best-effort.
  Future<void> onStopped() async {
    final bookGen = _bookGeneration;
    _sessionGeneration++;
    await persistCurrentPosition(expectedBookGeneration: bookGen);
    if (_bookGeneration != bookGen) return;
    final sink = _activeHighlightSink;
    if (sink != null) {
      unawaited(
        sink.clearHighlight().catchError((Object error, StackTrace _) {
          AnxLog.warning('TTS clearHighlight failed: ${error.runtimeType}');
        }),
      );
    }
  }

  /// Persists the current sentence's CFI if available and changed since the
  /// last write. Never throws into the audio loop.
  Future<void> persistCurrentPosition({int? expectedBookGeneration}) async {
    if (!_isCurrentGeneration(bookGeneration: expectedBookGeneration)) return;
    final bookGen = _bookGeneration;
    final unit = _currentUnit;
    if (unit == null) return;
    await _persistPosition(unit, expectedBookGeneration: bookGen);
  }

  /// User-initiated jump & highlight to the current TTS reading position.
  /// Also re-enables automatic viewport following.
  Future<bool> locateCurrentPosition({bool pushHistory = true}) async {
    resumeFollowing();
    final unit = _currentUnit;
    final sink = _activeHighlightSink;
    if (unit == null || sink == null) return false;
    _autoNavigatingDepth++;
    try {
      await sink.locateAndHighlight(unit, pushHistory: pushHistory);
      return true;
    } catch (error) {
      AnxLog.warning(
        'TTS locateCurrentPosition failed: ${error.runtimeType}',
      );
      return false;
    } finally {
      _autoNavigatingDepth--;
      _lastAutoNavigateEnd = DateTime.now();
    }
  }

  /// Syncs the foreground viewport immediately (e.g. on `AppLifecycleState.resumed`)
  /// when automatic following is active, without polluting reading history.
  Future<bool> syncCurrentPositionIfFollowing() async {
    if (!isFollowing || _currentUnit == null) return false;
    return locateCurrentPosition(pushHistory: false);
  }

  void _notifyMediaItem(
    TtsSentenceUnit unit, {
    int? expectedBookGeneration,
  }) {
    if (!_isCurrentGeneration(bookGeneration: expectedBookGeneration)) return;
    final book = _bookContext;
    if (book == null) return;
    final title = unit.chapterTitle.isNotEmpty
        ? unit.chapterTitle
        : (book.initialChapterTitle.isNotEmpty
            ? book.initialChapterTitle
            : book.title);
    _lastMediaChapterTitle = title;
    try {
      _onMediaItemUpdate?.call(book, title);
    } catch (error) {
      AnxLog.warning('TTS MediaItem update failed: ${error.runtimeType}');
    }
  }

  Future<void> _persistPosition(
    TtsSentenceUnit unit, {
    int? expectedBookGeneration,
  }) async {
    if (!_isCurrentGeneration(bookGeneration: expectedBookGeneration)) return;
    final bookGen = _bookGeneration;
    final book = _bookContext;
    final persister = _onPersistProgress;
    final cfi = unit.cfi;
    if (book == null ||
        !book.persistProgress ||
        persister == null ||
        cfi == null ||
        cfi.isEmpty ||
        cfi == _lastPersistedCfi) {
      return;
    }
    try {
      await persister(book, unit);
      if (_bookGeneration == bookGen) {
        _lastPersistedCfi = cfi;
      }
    } catch (error) {
      AnxLog.warning('TTS progress persist failed: ${error.runtimeType}');
    }
  }

  void _dispatchHighlightBestEffort(
    TtsSentenceUnit unit, {
    int? expectedBookGeneration,
  }) {
    if (!_isCurrentGeneration(bookGeneration: expectedBookGeneration)) return;
    final sink = _activeHighlightSink;
    if (sink == null) return;
    final follow = isFollowing;
    if (follow) {
      _autoNavigatingDepth++;
    }
    // Never await highlight: a hung or throwing WebView must never delay TTS.
    unawaited(
      Future<void>.sync(
        () => sink.highlightBestEffort(
          unit,
          scrollIntoView: follow,
          pushHistory: false,
        ),
      ).catchError((Object error, StackTrace _) {
        AnxLog.warning(
          'TTS best-effort highlight ignored: ${error.runtimeType}',
        );
      }).whenComplete(() {
        if (follow) {
          _autoNavigatingDepth--;
          _lastAutoNavigateEnd = DateTime.now();
        }
      }),
    );
  }

  Future<T?> _executeWithFallback<T>(
    String operation,
    Future<T> Function(TtsTextSource source) action, {
    required int bookGeneration,
    required int sessionGeneration,
    bool reseekFallback = true,
    void Function(TtsCursor cursor)? onFallbackCursor,
  }) async {
    if (!_isCurrentGeneration(
      bookGeneration: bookGeneration,
      sessionGeneration: sessionGeneration,
    )) {
      return null;
    }
    final source = _requireSource();
    try {
      final result = await action(source);
      if (!_isCurrentGeneration(
        bookGeneration: bookGeneration,
        sessionGeneration: sessionGeneration,
      )) {
        return null;
      }
      return result;
    } catch (error) {
      // Discard stale failures if the active book or session changed while the
      // async source call was pending so we never trigger fallback on a new book.
      if (!_isCurrentGeneration(
        bookGeneration: bookGeneration,
        sessionGeneration: sessionGeneration,
      )) {
        return null;
      }
      final fallback = _fallbackSource;
      if (fallback == null ||
          _usingFallback ||
          !identical(_activeSource, source)) {
        rethrow;
      }
      AnxLog.warning(
        'TTS native source failed during $operation (${error.runtimeType}); '
        'silently falling back to WebViewTtsTextSource',
      );
      _activeSource = fallback;
      _usingFallback = true;
      _sourceGeneration++;
      if (reseekFallback) {
        final fallbackCursor = await fallback.seekToCfi(
          _currentUnit?.cfi ?? _playbackCursor?.cfi ?? _bookContext?.initialCfi,
        );
        if (!_isCurrentGeneration(
          bookGeneration: bookGeneration,
          sessionGeneration: sessionGeneration,
        )) {
          return null;
        }
        _playbackCursor = fallbackCursor;
        onFallbackCursor?.call(fallbackCursor);
      }
      final fallbackResult = await action(fallback);
      if (!_isCurrentGeneration(
        bookGeneration: bookGeneration,
        sessionGeneration: sessionGeneration,
      )) {
        return null;
      }
      return fallbackResult;
    }
  }

  Future<void> dispose() async {
    final previousPrimary = _activeSource;
    final previousFallback = _fallbackSource;

    _bookGeneration++;
    _sessionGeneration++;
    _sourceGeneration++;
    _bookContext = null;
    _activeSource = null;
    _fallbackSource = null;
    _usingFallback = false;
    _playbackCursor = null;
    _setCurrentUnit(null);
    _lastObservedSpineIndex = null;
    _lastMediaChapterTitle = null;
    _lastPersistedCfi = null;

    await _disposeSpecificSources(previousPrimary, previousFallback);
  }
}
