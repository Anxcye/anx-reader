import 'dart:async';
import 'dart:convert';

import 'package:anx_reader/service/tts/models/tts_sentence.dart';
import 'package:anx_reader/utils/webView/epub_webview_controller.dart';

class ReaderBridgeDisposedException implements Exception {
  const ReaderBridgeDisposedException([this.operation]);

  final String? operation;

  @override
  String toString() => operation == null
      ? 'ReaderBridgeDisposedException: bridge has been disposed'
      : 'ReaderBridgeDisposedException: bridge disposed during $operation';
}

class ReaderBridgeTimeoutException implements Exception {
  const ReaderBridgeTimeoutException(this.operation, this.timeout);

  final String operation;
  final Duration timeout;

  @override
  String toString() =>
      'ReaderBridgeTimeoutException: $operation timed out after ${timeout.inMilliseconds}ms';
}

/// Strongly-typed, JSON-encoded facade over [EpubWebViewController].
///
/// Eliminates raw string-interpolation JS injection risks, enforces explicit
/// timeouts and disposal checks, and isolates WebView RPC details from callers.
class TypedReaderBridge {
  TypedReaderBridge(
    this._controller, {
    this.defaultTimeout = const Duration(seconds: 15),
  });

  final EpubWebViewController _controller;
  final Duration defaultTimeout;
  bool _disposed = false;
  final _pending = <Object, void Function()>{};

  bool get isDisposed => _disposed;
  EpubWebViewController get rawController => _controller;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final cancel in _pending.values.toList()) {
      cancel();
    }
    final controller = _controller;
    if (controller is BoundedEpubAsyncController) {
      (controller as BoundedEpubAsyncController).cancelPendingReaderCalls();
    }
  }

  /// Complete immediately on disposal/timeout, ignoring stale plugin replies.
  /// A handler is attached to the native Future even after our result settles,
  /// so a delayed native exception never escapes as an unhandled Future error.
  Future<T> _bounded<T>(
    Future<T> Function() call, {
    required String operation,
    Duration? timeout,
  }) {
    if (_disposed) {
      return Future<T>.error(ReaderBridgeDisposedException(operation));
    }
    final effectiveTimeout = timeout ?? defaultTimeout;
    final token = Object();
    final result = Completer<T>();
    late final Timer timer;

    bool finish() {
      if (_pending.remove(token) == null) return false;
      timer.cancel();
      return true;
    }

    void fail(Object error, [StackTrace? stackTrace]) {
      if (finish()) result.completeError(error, stackTrace);
    }

    _pending[token] = () => fail(ReaderBridgeDisposedException(operation));
    timer = Timer(effectiveTimeout, () {
      fail(ReaderBridgeTimeoutException(operation, effectiveTimeout));
    });
    unawaited(
      Future<T>.sync(call).then<void>(
        (value) {
          if (finish()) result.complete(value);
        },
        onError: (Object error, StackTrace stackTrace) {
          fail(
            error is TimeoutException
                ? ReaderBridgeTimeoutException(operation, effectiveTimeout)
                : error,
            stackTrace,
          );
        },
      ),
    );
    return result.future;
  }

  void addJavaScriptHandler({
    required String handlerName,
    required EpubJavaScriptHandler callback,
  }) {
    if (_disposed) return;
    _controller.addJavaScriptHandler(
      handlerName: handlerName,
      callback: (args) async {
        if (_disposed) return null;
        try {
          final result = await callback(args);
          return _disposed ? null : result;
        } catch (_) {
          if (_disposed) return null;
          rethrow;
        }
      },
    );
  }

  Future<void> setBrowserFocus(bool focus) async {
    if (_disposed) return;
    await _bounded(
      () => _controller.setBrowserFocus(focus),
      operation: 'setBrowserFocus',
    );
  }

  Future<void> _executeSafe(String source, {String? operation}) async {
    if (_disposed) return;
    await _bounded(
      () => _controller.execute(source),
      operation: operation ?? 'execute',
    );
  }

  Future<dynamic> _evaluateSafe(
    String source, {
    required String operation,
    Duration? timeout,
  }) async {
    return _bounded(
      () => _controller.evaluate(source),
      operation: operation,
      timeout: timeout,
    );
  }

  Future<EpubJavaScriptResult> _callAsyncSafe(
    String functionBody, {
    required String operation,
    Duration? timeout,
  }) async {
    final effectiveTimeout = timeout ?? defaultTimeout;
    final controller = _controller;
    final result = await _bounded(
      () => controller is BoundedEpubAsyncController
          ? (controller as BoundedEpubAsyncController)
              .callAsyncJavaScriptBounded(
              functionBody: functionBody,
              timeout: effectiveTimeout,
            )
          : controller.callAsyncJavaScript(functionBody: functionBody),
      operation: operation,
      timeout: effectiveTimeout,
    );
    if (result.error != null) {
      // Keep native exception text, which may contain book contents, out of
      // logs and application-wide error reports.
      throw StateError('Reader JavaScript failed: $operation');
    }
    return result;
  }

  // ============ Navigation ============

  Future<void> prevPage() => _executeSafe(
        "try { if (typeof clearSelection === 'function') { clearSelection(); } } catch (_) {} prevPage();",
        operation: 'prevPage',
      );

  Future<void> nextPage() => _executeSafe(
        "try { if (typeof clearSelection === 'function') { clearSelection(); } } catch (_) {} nextPage();",
        operation: 'nextPage',
      );

  Future<void> prevSection() =>
      _executeSafe('prevSection()', operation: 'prevSection');

  Future<void> nextSection() =>
      _executeSafe('nextSection()', operation: 'nextSection');

  Future<void> goToHref(String href) =>
      _executeSafe('goToHref(${jsonEncode(href)})', operation: 'goToHref');

  Future<void> goToCfi(String cfi) =>
      _executeSafe('goToCfi(${jsonEncode(cfi)})', operation: 'goToCfi');

  Future<void> goToPercentage(double value) => _executeSafe(
        'goToPercent(${jsonEncode(value)})',
        operation: 'goToPercentage',
      );

  Future<void> backHistory() => _executeSafe('back()', operation: 'back');

  Future<void> forwardHistory() =>
      _executeSafe('forward()', operation: 'forward');

  Future<void> refreshToc() =>
      _executeSafe('refreshToc()', operation: 'refreshToc');

  // ============ Style & Reading Features ============

  Future<void> changeStyle(Map<String, Object?> stylePatch) => _executeSafe(
        'changeStyle(${jsonEncode(stylePatch)})',
        operation: 'changeStyle',
      );

  Future<void> changeReadingRules({
    required String convertChineseMode,
    required bool bionicReadingMode,
  }) =>
      _executeSafe(
        'readingFeatures(${jsonEncode({
              'convertChineseMode': convertChineseMode,
              'bionicReadingMode': bionicReadingMode
            })})',
        operation: 'changeReadingRules',
      );

  Future<void> setTranslationMode(String modeCode) => _executeSafe('''
        if (typeof reader !== 'undefined' && typeof reader.view !== 'undefined' && reader.view.setTranslationMode) {
          reader.view.setTranslationMode(${jsonEncode(modeCode)});
        }
        ''', operation: 'setTranslationMode');

  // ============ Annotations & Bookmarks ============

  Future<void> addAnnotation({
    required int? id,
    required String type,
    required String cfi,
    required String color,
    required String note,
  }) =>
      _executeSafe(
        'addAnnotation(${jsonEncode({
              'id': id,
              'type': type,
              'value': cfi,
              'color': color,
              'note': note.replaceAll('\n', ' ')
            })})',
        operation: 'addAnnotation',
      );

  Future<void> addBookmarkHere() =>
      _executeSafe('addBookmarkHere()', operation: 'addBookmarkHere');

  Future<void> removeAnnotation(String cfi) => _executeSafe(
        'removeAnnotation(${jsonEncode(cfi)})',
        operation: 'removeAnnotation',
      );

  Future<void> renderAnnotations(List<Map<String, dynamic>> annotations) =>
      _executeSafe(
        'renderAnnotations(${jsonEncode(annotations)})',
        operation: 'renderAnnotations',
      );

  // ============ Search ============

  Future<void> clearSearch() =>
      _executeSafe('clearSearch()', operation: 'clearSearch');

  Future<void> search(
    String query, {
    String scope = 'book',
    bool matchCase = false,
    bool matchDiacritics = false,
    bool matchWholeWords = false,
  }) =>
      _executeSafe(
        'search(${jsonEncode(query)}, ${jsonEncode({
              'scope': scope,
              'matchCase': matchCase,
              'matchDiacritics': matchDiacritics,
              'matchWholeWords': matchWholeWords
            })})',
        operation: 'search',
      );

  // ============ Focus & Input Helpers ============

  Future<void> resetClickSuppress() => _executeSafe(
        'try { window.__anxResetClickSuppress && window.__anxResetClickSuppress(); } catch (_) {}',
        operation: 'resetClickSuppress',
      );

  Future<void> blurActiveElement() => _executeSafe(
        'try { document.activeElement && document.activeElement.blur(); } catch (_) {}',
        operation: 'blurActiveElement',
      );

  // ============ TTS Bridge ============

  Future<void> initTts({String? fromCfi}) {
    if (fromCfi != null && fromCfi.isNotEmpty) {
      return _executeSafe(
        'window.ttsFromCfi(${jsonEncode(fromCfi)})',
        operation: 'ttsFromCfi',
      );
    }
    return _executeSafe('window.ttsHere()', operation: 'ttsHere');
  }

  Future<void> ttsStop() => _executeSafe('ttsStop()', operation: 'ttsStop');

  Future<String> ttsNext({Duration? timeout}) async {
    final result = await _callAsyncSafe(
      'return await ttsNext()',
      operation: 'ttsNext',
      timeout: timeout,
    );
    return result.value?.toString() ?? '';
  }

  Future<String> ttsPrev({Duration? timeout}) async {
    final result = await _callAsyncSafe(
      'return await ttsPrev()',
      operation: 'ttsPrev',
      timeout: timeout,
    );
    return result.value?.toString() ?? '';
  }

  Future<String> ttsPrevSection({Duration? timeout}) async {
    final result = await _callAsyncSafe(
      'return await ttsPrevSection()',
      operation: 'ttsPrevSection',
      timeout: timeout,
    );
    return result.value?.toString() ?? '';
  }

  Future<String> ttsNextSection({Duration? timeout}) async {
    final result = await _callAsyncSafe(
      'return await ttsNextSection()',
      operation: 'ttsNextSection',
      timeout: timeout,
    );
    return result.value?.toString() ?? '';
  }

  Future<String> ttsPrepare({Duration? timeout}) async {
    final result = await _evaluateSafe(
      'ttsPrepare()',
      operation: 'ttsPrepare',
      timeout: timeout,
    );
    return result?.toString() ?? '';
  }

  Future<TtsSentence?> ttsCurrentDetail({Duration? timeout}) async {
    final result = await _callAsyncSafe(
      'return ttsCurrentDetail()',
      operation: 'ttsCurrentDetail',
      timeout: timeout,
    );
    return _parseTtsSentence(result.value);
  }

  Future<List<TtsSentence>> ttsCollectDetails({
    required int count,
    bool includeCurrent = false,
    int offset = 1,
    Duration? timeout,
  }) async {
    final result = await _callAsyncSafe(
      'return ttsCollectDetails(${jsonEncode(count)}, ${jsonEncode(includeCurrent)}, ${jsonEncode(offset)})',
      operation: 'ttsCollectDetails',
      timeout: timeout,
    );
    return _parseTtsSentences(result.value);
  }

  Future<void> ttsHighlightByCfi(String cfi, {Duration? timeout}) async {
    await _callAsyncSafe(
      'return ttsHighlightByCfi(${jsonEncode(cfi)})',
      operation: 'ttsHighlightByCfi',
      timeout: timeout,
    );
  }

  /// Best-effort highlight that never throws and has a short bounded wait.
  Future<void> ttsHighlightBestEffort(
    String cfi, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    if (_disposed || cfi.isEmpty) return;
    try {
      await ttsHighlightByCfi(cfi, timeout: timeout);
    } catch (_) {
      // Intentionally ignored: UI highlight must never stall audio playback.
    }
  }

  // ============ Content & State Queries ============

  Future<bool> isFootNoteOpen() async {
    if (_disposed) return false;
    final value = await _evaluateSafe(
      'window.isFootNoteOpen()',
      operation: 'isFootNoteOpen',
    );
    return value == true;
  }

  Future<String> theChapterContent() async {
    final value = await _evaluateSafe(
      'theChapterContent()',
      operation: 'theChapterContent',
    );
    return value?.toString() ?? '';
  }

  Future<String> previousContent(int count) async {
    final value = await _evaluateSafe(
      'previousContent(${jsonEncode(count)})',
      operation: 'previousContent',
    );
    return value?.toString() ?? '';
  }

  Future<String> getChapterContentByHref(String href) async {
    if (href.isEmpty) return '';
    final result = await _callAsyncSafe(
      'return await getChapterContentByHref(${jsonEncode(href)})',
      operation: 'getChapterContentByHref',
    );
    final value = result.value;
    return value is String ? value : '';
  }

  // Read an unmodified spine document both at import and when resolving a
  // selection. Rendered pages can include translations and injected markup.
  // Prefix and full text must use exactly the same whitespace convention.
  static const _readText = '''
    function plainText(range) {
      const fragment = range.cloneContents();
      fragment.querySelectorAll('script,style,noscript').forEach(el => el.remove());
      fragment.querySelectorAll('p,div,li,h1,h2,h3,h4,h5,h6,br').forEach(el =>
        el.before('\\n'));
      return fragment.textContent;
    }
    const view = globalThis.reader.view;
  ''';

  Future<List<String>> readSpine({required bool Function() cancelled}) async {
    final count = await _evaluateSafe(
        'globalThis.reader.view.book.sections.length',
        operation: 'spineLength');
    if (count is! num || count <= 0) throw StateError('Missing book spine');
    final sections = <String>[];
    for (var index = 0; index < count; index++) {
      if (cancelled()) throw StateError('Stopped reading spine');
      final result = await _callAsyncSafe('''
        $_readText
        const section = view.book.sections[$index];
        if (!section.createDocument) return '';
        const doc = await section.createDocument();
        if (!doc || !doc.body) return '';
        const range = doc.createRange();
        range.selectNodeContents(doc.body);
        return plainText(range);
      ''', operation: 'readSpineSection');
      if (result.value is! String) throw StateError('Missing section text');
      sections.add(result.value as String);
    }
    return sections;
  }

  Future<({int section, String prefix})> textPosition(String cfi) async {
    final result = await _callAsyncSafe('''
      $_readText
      const { index, anchor } = view.resolveCFI(${jsonEncode(cfi)});
      const doc = await view.book.sections[index].createDocument();
      const selection = anchor(doc);
      if (!selection || !doc.body.contains(selection.endContainer)) return null;
      const prefix = doc.createRange();
      prefix.selectNodeContents(doc.body);
      prefix.setEnd(selection.endContainer, selection.endOffset);
      return [index, plainText(prefix)];
    ''', operation: 'textPosition');
    if (result.value case [int section, String prefix]
        when section >= 0 && prefix.isNotEmpty) {
      return (section: section, prefix: prefix);
    }
    throw StateError('Unresolved text position');
  }

  TtsSentence? _parseTtsSentence(dynamic value) {
    if (value is Map<dynamic, dynamic>) {
      try {
        return TtsSentence.fromMap(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  List<TtsSentence> _parseTtsSentences(dynamic value) {
    if (value is! List) return const [];
    final sentences = <TtsSentence>[];
    for (final item in value) {
      final sentence = _parseTtsSentence(item);
      if (sentence != null) {
        sentences.add(sentence);
      }
    }
    return sentences;
  }
}
