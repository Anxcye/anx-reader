import 'package:anx_reader/service/book_content/epub_cfi_builder.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/reader_bridge/typed_reader_bridge.dart';
import 'package:anx_reader/service/tts/models/tts_sentence.dart';
import 'package:anx_reader/service/tts/tts_text_source.dart';

/// Legacy [TtsTextSource] adapter over [TypedReaderBridge].
///
/// Used for PDF books, when explicitly selected, or when the pure-Dart content
/// engine encounters an unrecoverable parse error and falls back automatically.
class WebViewTtsTextSource implements TtsTextSource {
  WebViewTtsTextSource({
    required TypedReaderBridge? Function() bridgeProvider,
    String Function()? chapterTitleProvider,
  })  : _bridgeProvider = bridgeProvider,
        _chapterTitleProvider = chapterTitleProvider;

  final TypedReaderBridge? Function() _bridgeProvider;
  final String Function()? _chapterTitleProvider;

  /// Tracks the playback cursor's sentence index relative to the JS iterator so
  /// repeated [peekNext] calls can translate a cloned prefetch cursor into an
  /// accurate `offset` for `ttsCollectDetails`.
  int _baseSentenceIndex = 0;

  @override
  bool get isBackgroundSafe => false;

  TypedReaderBridge _requireBridge() {
    final bridge = _bridgeProvider();
    if (bridge == null || bridge.isDisposed) {
      throw const ReaderBridgeDisposedException('WebViewTtsTextSource');
    }
    return bridge;
  }

  int? _extractSpineIndex(String? cfi) {
    if (cfi == null || cfi.isEmpty) return null;
    try {
      return EpubCfiBuilder.toSpineIndex(EpubCfiBuilder.parse(cfi));
    } catch (_) {
      return null;
    }
  }

  TtsSentenceUnit _toUnit(
    TtsSentence sentence, {
    required int fallbackSpineIndex,
    required int sentenceIndex,
    required String fallbackChapterTitle,
  }) {
    final spineIndex =
        _extractSpineIndex(sentence.cfi) ?? fallbackSpineIndex;
    final chapterTitle = _chapterTitleProvider?.call() ?? fallbackChapterTitle;
    return TtsSentenceUnit(
      spineIndex: spineIndex,
      chapterTitle: chapterTitle,
      sentenceIndex: sentenceIndex,
      text: sentence.text,
      charOffset: 0,
      cfi: sentence.cfi,
      contextHash: TtsSentenceUnit.computeContextHash(sentence.text),
    );
  }

  @override
  Future<TtsCursor> seekToCfi(String? cfi) async {
    final bridge = _requireBridge();
    await bridge.initTts(fromCfi: cfi);
    TtsSentence? detail;
    try {
      detail = await bridge.ttsCurrentDetail();
    } catch (_) {
      detail = null;
    }
    final resolvedCfi = detail?.cfi ?? cfi;
    final spineIndex = _extractSpineIndex(resolvedCfi) ?? 0;
    _baseSentenceIndex = 0;
    return TtsCursor(
      spineIndex: spineIndex,
      sentenceIndex: 0,
      cfi: resolvedCfi,
      chapterTitle: _chapterTitleProvider?.call() ?? '',
    );
  }

  @override
  Future<TtsSentenceUnit?> current(TtsCursor cursor) async {
    final bridge = _requireBridge();
    final detail = await bridge.ttsCurrentDetail();
    if (detail == null || detail.text.isEmpty) return null;
    return _toUnit(
      detail,
      fallbackSpineIndex: cursor.spineIndex,
      sentenceIndex: cursor.sentenceIndex,
      fallbackChapterTitle: cursor.chapterTitle,
    );
  }

  @override
  Future<List<TtsSentenceUnit>> peekNext(
    TtsCursor cursor,
    int count, {
    bool includeCurrent = false,
  }) async {
    if (count <= 0) return const [];
    final bridge = _requireBridge();
    final relativeOffset = (cursor.sentenceIndex - _baseSentenceIndex) + 1;
    final offset = relativeOffset < 1 ? 1 : relativeOffset;
    final details = await bridge.ttsCollectDetails(
      count: count,
      includeCurrent: includeCurrent,
      offset: offset,
    );
    if (details.isEmpty) {
      if (includeCurrent) {
        final cur = await current(cursor);
        return cur == null ? const [] : [cur];
      }
      return const [];
    }

    final startIndex =
        includeCurrent ? cursor.sentenceIndex : cursor.sentenceIndex + 1;
    final units = <TtsSentenceUnit>[];
    for (var i = 0; i < details.length; i++) {
      units.add(
        _toUnit(
          details[i],
          fallbackSpineIndex: cursor.spineIndex,
          sentenceIndex: startIndex + i,
          fallbackChapterTitle: cursor.chapterTitle,
        ),
      );
    }
    return units;
  }

  Future<TtsSentenceUnit?> _applyStepResult(
    TtsCursor cursor,
    String text, {
    required int sentenceDelta,
    bool resetSentenceOnChapterChange = true,
  }) async {
    if (text.isEmpty) return null;
    final bridge = _requireBridge();
    TtsSentence? detail;
    try {
      detail = await bridge.ttsCurrentDetail();
    } catch (_) {
      detail = null;
    }

    final resolvedCfi = detail?.cfi;
    final resolvedSpine = _extractSpineIndex(resolvedCfi) ?? cursor.spineIndex;
    final chapterChanged = resolvedSpine != cursor.spineIndex;
    final nextSentenceIndex = (chapterChanged && resetSentenceOnChapterChange)
        ? 0
        : (cursor.sentenceIndex + sentenceDelta).clamp(0, 1 << 30);

    final unit = TtsSentenceUnit(
      spineIndex: resolvedSpine,
      chapterTitle: _chapterTitleProvider?.call() ?? cursor.chapterTitle,
      sentenceIndex: nextSentenceIndex,
      text: (detail != null && detail.text.isNotEmpty) ? detail.text : text,
      charOffset: 0,
      cfi: resolvedCfi,
      contextHash: TtsSentenceUnit.computeContextHash(
        (detail != null && detail.text.isNotEmpty) ? detail.text : text,
      ),
    );
    cursor
      ..spineIndex = unit.spineIndex
      ..sentenceIndex = unit.sentenceIndex
      ..cfi = unit.cfi
      ..chapterTitle = unit.chapterTitle;
    _baseSentenceIndex = unit.sentenceIndex;
    return unit;
  }

  @override
  Future<TtsSentenceUnit?> advance(TtsCursor cursor) async {
    final bridge = _requireBridge();
    final text = await bridge.ttsNext();
    return _applyStepResult(cursor, text, sentenceDelta: 1);
  }

  @override
  Future<TtsSentenceUnit?> retreat(TtsCursor cursor) async {
    final bridge = _requireBridge();
    final text = await bridge.ttsPrev();
    return _applyStepResult(cursor, text, sentenceDelta: -1);
  }

  @override
  Future<TtsSentenceUnit?> jumpToSection(TtsCursor cursor, int delta) async {
    if (delta == 0) return current(cursor);
    final bridge = _requireBridge();
    final steps = delta.abs();
    var text = '';
    for (var i = 0; i < steps; i++) {
      text = delta > 0
          ? await bridge.ttsNextSection()
          : await bridge.ttsPrevSection();
      if (text.isEmpty) return null;
    }
    return _applyStepResult(
      cursor,
      text,
      sentenceDelta: 0,
      resetSentenceOnChapterChange: true,
    );
  }

  @override
  Future<void> dispose() async {}
}

/// Foreground [TtsHighlightSink] backed by [TypedReaderBridge].
class BridgeTtsHighlightSink implements TtsHighlightSink {
  BridgeTtsHighlightSink(this._bridgeProvider);

  final TypedReaderBridge? Function() _bridgeProvider;

  @override
  Future<void> highlightBestEffort(
    TtsSentenceUnit unit, {
    bool scrollIntoView = false,
    bool pushHistory = false,
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final bridge = _bridgeProvider();
    if (bridge == null || bridge.isDisposed) return;
    await bridge.ttsHighlightUnitBestEffort(
      cfi: unit.cfi,
      text: unit.text,
      contextHash: unit.contextHash,
      spineIndex: unit.spineIndex,
      scrollIntoView: scrollIntoView,
      pushHistory: pushHistory,
      timeout: timeout,
    );
  }

  @override
  Future<void> locateAndHighlight(
    TtsSentenceUnit unit, {
    bool pushHistory = true,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final bridge = _bridgeProvider();
    if (bridge == null || bridge.isDisposed) return;
    await bridge.ttsHighlightUnit(
      cfi: unit.cfi,
      text: unit.text,
      contextHash: unit.contextHash,
      spineIndex: unit.spineIndex,
      scrollIntoView: true,
      pushHistory: pushHistory,
      timeout: timeout,
    );
  }

  @override
  Future<void> clearHighlight() async {
    final bridge = _bridgeProvider();
    if (bridge == null || bridge.isDisposed) return;
    try {
      await bridge.ttsStop();
    } catch (_) {
      // Best-effort cleanup only.
    }
  }
}
