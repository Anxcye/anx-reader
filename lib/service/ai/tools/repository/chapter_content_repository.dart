import 'package:anx_reader/models/current_reading_state.dart';
import 'package:anx_reader/providers/chapter_content_bridge.dart';
import 'package:anx_reader/providers/current_reading.dart';
import 'package:anx_reader/service/book_content/book_content.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ChapterContentRepository {
  const ChapterContentRepository({
    BookContentEngine? bookContentEngine,
    @visibleForTesting bool? useNativeEngine,
  })  : _bookContentEngine = bookContentEngine,
        _useNativeEngine = useNativeEngine;

  final BookContentEngine? _bookContentEngine;
  final bool? _useNativeEngine;

  static const int _minLimit = 500;
  static const int _maxLimit = 12000;

  BookContentEngine get _engine =>
      _bookContentEngine ?? sharedBookContentEngine;

  int? _resolveLimit(int? value) {
    if (value == null) {
      return null;
    }
    if (value <= 0) {
      return null;
    }
    return value.clamp(_minLimit, _maxLimit);
  }

  Future<String> fetchCurrent(
    WidgetRef ref, {
    int? maxCharacters,
  }) async {
    final readingState = ref.read(currentReadingProvider);
    if (!readingState.isReading) {
      throw StateError('No active reading session.');
    }

    final limit = _resolveLimit(maxCharacters);
    final nativeContent = await _tryFetchCurrentWithNativeEngine(
      ref,
      readingState: readingState,
      limit: limit,
    );
    if (nativeContent != null) {
      return nativeContent;
    }

    final handlers = ref.read(chapterContentBridgeProvider);
    if (handlers == null) {
      throw StateError('Reader bridge is not available.');
    }

    final content = await handlers.fetchCurrentChapter(maxCharacters: limit);
    return _sanitizeContent(content, limit);
  }

  Future<String> fetchByHref(
    WidgetRef ref, {
    required String href,
    int? maxCharacters,
  }) async {
    final normalizedHref = href.trim();
    if (normalizedHref.isEmpty) {
      throw ArgumentError('href must not be empty');
    }

    final readingState = ref.read(currentReadingProvider);
    if (!readingState.isReading) {
      throw StateError('No active reading session.');
    }

    final limit = _resolveLimit(maxCharacters);
    final nativeContent = await _tryFetchByHrefWithNativeEngine(
      ref,
      readingState: readingState,
      href: normalizedHref,
      limit: limit,
    );
    if (nativeContent != null) {
      return nativeContent;
    }

    final handlers = ref.read(chapterContentBridgeProvider);
    if (handlers == null) {
      throw StateError('Reader bridge is not available.');
    }

    final content = await handlers.fetchChapterByHref(
      normalizedHref,
      maxCharacters: limit,
    );
    return _sanitizeContent(content, limit);
  }

  Future<String?> _tryFetchCurrentWithNativeEngine(
    WidgetRef ref, {
    required CurrentReadingState readingState,
    required int? limit,
  }) async {
    final bookRef = _resolveNativeBookRef(readingState);
    if (bookRef == null) return null;

    final cfi = readingState.cfi?.trim() ?? '';
    final chapterHref = readingState.chapterHref?.trim() ?? '';
    if (cfi.isEmpty && chapterHref.isEmpty) {
      return null;
    }

    try {
      if (cfi.isNotEmpty) {
        int? spineIndex;
        try {
          final parsed = EpubCfiBuilder.parse(cfi);
          spineIndex = EpubCfiBuilder.toSpineIndex(parsed);
        } catch (_) {
          spineIndex = null;
        }
        if (spineIndex != null && spineIndex >= 0) {
          final content = await _engine.readChapterPlainText(
            bookRef,
            spineIndex,
            maxChars: limit,
          );
          final sanitized = _sanitizeContent(content, limit);
          if (sanitized.isNotEmpty ||
              ref.read(chapterContentBridgeProvider) == null) {
            return sanitized;
          }
          AnxLog.info(
            'ChapterContentRepository: native readChapterPlainText returned empty '
            'for spineIndex=$spineIndex, falling back to legacy bridge',
          );
          return null;
        }
      }

      if (chapterHref.isNotEmpty) {
        final content = await _engine.readChapterByHref(
          bookRef,
          chapterHref,
          maxChars: limit,
        );
        final sanitized = _sanitizeContent(content, limit);
        if (sanitized.isNotEmpty ||
            ref.read(chapterContentBridgeProvider) == null) {
          return sanitized;
        }
        AnxLog.info(
          'ChapterContentRepository: native readChapterByHref returned empty '
          'for current chapter href="$chapterHref", falling back to legacy bridge',
        );
      }
      return null;
    } on Object catch (error, stackTrace) {
      AnxLog.warning(
        'ChapterContentRepository: native fetchCurrent failed for '
        'book=${readingState.book?.id} (format=${bookRef.format}), falling '
        'back to legacy bridge: $error\n$stackTrace',
      );
      return null;
    }
  }

  Future<String?> _tryFetchByHrefWithNativeEngine(
    WidgetRef ref, {
    required CurrentReadingState readingState,
    required String href,
    required int? limit,
  }) async {
    final bookRef = _resolveNativeBookRef(readingState);
    if (bookRef == null) return null;

    try {
      final content = await _engine.readChapterByHref(
        bookRef,
        href,
        maxChars: limit,
      );
      final sanitized = _sanitizeContent(content, limit);
      if (sanitized.isNotEmpty ||
          ref.read(chapterContentBridgeProvider) == null) {
        return sanitized;
      }
      AnxLog.info(
        'ChapterContentRepository: native readChapterByHref returned empty '
        'for href="$href", falling back to legacy bridge',
      );
      return null;
    } on Object catch (error, stackTrace) {
      AnxLog.warning(
        'ChapterContentRepository: native fetchByHref failed for '
        'book=${readingState.book?.id}, href="$href" (format=${bookRef.format}), '
        'falling back to legacy bridge: $error\n$stackTrace',
      );
      return null;
    }
  }

  BookRef? _resolveNativeBookRef(CurrentReadingState readingState) {
    final enableNative = _useNativeEngine ?? true;
    if (!enableNative) return null;

    final book = readingState.book;
    if (book == null) return null;

    final format = detectSupportedNativeBookFormat(book.fileFullPath);
    if (format == null) {
      if (isPdfFilePath(book.fileFullPath)) {
        AnxLog.info(
          'ChapterContentRepository: PDF book=${book.id}; using legacy bridge',
        );
      }
      return null;
    }

    return BookRef(
      path: book.fileFullPath,
      format: format,
      cacheKey: '${book.id}:${book.fileFullPath}',
    );
  }

  String _sanitizeContent(String content, int? limit) {
    final trimmed = content.trim();
    if (limit == null || trimmed.length <= limit) {
      return trimmed;
    }
    return trimmed.substring(0, limit);
  }
}
