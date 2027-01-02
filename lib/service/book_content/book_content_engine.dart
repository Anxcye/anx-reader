import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/service/book_content/book_document_parser.dart';
import 'package:anx_reader/service/book_content/epub_cfi_builder.dart';
import 'package:anx_reader/service/book_content/epub_document_parser.dart';
import 'package:anx_reader/service/book_content/lru_cache.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/book_content/sentence_segmenter.dart';
import 'package:anx_reader/service/book_content/xml_dom.dart';

/// Cache statistics exposed for unit tests and diagnostics.
class BookContentCacheStats {
  const BookContentCacheStats({
    required this.chapterHits,
    required this.chapterMisses,
    required this.chapterEvictions,
    required this.cachedChapters,
    required this.cachedBytes,
    required this.cachedBooks,
  });

  final int chapterHits;
  final int chapterMisses;
  final int chapterEvictions;
  final int cachedChapters;
  final int cachedBytes;
  final int cachedBooks;
}

final class _BookIndexCache {
  const _BookIndexCache({
    required this.spineCount,
    required this.spineLinear,
    required this.toc,
    required this.hrefToSpineIndex,
  });

  final int spineCount;
  final List<bool> spineLinear;
  final List<TocItem> toc;
  final Map<String, int> hrefToSpineIndex;
}

BookContentEngine? _sharedBookContentEngine;

/// Lazily initialized shared [BookContentEngine] reused across import, search,
/// and chapter content repositories so bounded LRU caches stay warm.
BookContentEngine get sharedBookContentEngine =>
    _sharedBookContentEngine ??= DefaultBookContentEngine();

/// Pure-Dart [BookContentEngine] supporting EPUB (incl. TXT->EPUB), FB2, MOBI,
/// and AZW3 with bounded LRU chapter caching and background [Isolate] parsing
/// and streaming keyword search.
class DefaultBookContentEngine implements BookContentEngine {
  DefaultBookContentEngine({
    int maxCachedChapters = 6,
    int maxCachedBytes = 8 * 1024 * 1024,
    int maxCachedBooks = 4,
    this.useIsolate = true,
  })  : _chapterCache = LruCache<String, ChapterContent>(
          maxEntries: maxCachedChapters,
          maxWeight: maxCachedBytes,
          weightOf: (c) => c.byteSize > 0 ? c.byteSize : c.rawMarkup.length * 2,
        ),
        _bookIndexCache = LruCache<String, _BookIndexCache>(
          maxEntries: maxCachedBooks,
        );

  final LruCache<String, ChapterContent> _chapterCache;
  final LruCache<String, _BookIndexCache> _bookIndexCache;
  final bool useIsolate;

  BookContentCacheStats get cacheStats => BookContentCacheStats(
        chapterHits: _chapterCache.hits,
        chapterMisses: _chapterCache.misses,
        chapterEvictions: _chapterCache.evictions,
        cachedChapters: _chapterCache.length,
        cachedBytes: _chapterCache.currentWeight,
        cachedBooks: _bookIndexCache.length,
      );

  @override
  Future<ParsedBookMetadata> readMetadata(BookRef book) {
    final path = book.path;
    final format = book.format;
    return _runTask(() => _readMetadataSync(path, format));
  }

  @override
  Future<List<TocItem>> readToc(BookRef book) async {
    final key = await _resolveBookKey(book);
    final cached = _bookIndexCache.get(key);
    if (cached != null) return cached.toc;

    final index = await _loadBookIndex(book, key);
    return index.toc;
  }

  @override
  Future<int> getSpineCount(BookRef book) async {
    final key = await _resolveBookKey(book);
    final cached = _bookIndexCache.get(key);
    if (cached != null) return cached.spineCount;

    final index = await _loadBookIndex(book, key);
    return index.spineCount;
  }

  @override
  Future<List<bool>> getSpineLinearity(BookRef book) async {
    final key = await _resolveBookKey(book);
    final cached = _bookIndexCache.get(key);
    if (cached != null) return cached.spineLinear;

    final index = await _loadBookIndex(book, key);
    return index.spineLinear;
  }

  @override
  Future<ChapterContent> readChapter(BookRef book, int spineIndex) async {
    final bookKey = await _resolveBookKey(book);
    final chapterKey = '$bookKey#$spineIndex';
    final cached = _chapterCache.get(chapterKey);
    if (cached != null) return cached;

    final path = book.path;
    final format = book.format;
    final chapter = await _runTask(() => _readChapterSync(path, format, spineIndex));
    _chapterCache.put(chapterKey, chapter);
    return chapter;
  }

  @override
  Future<String> readChapterByHref(
    BookRef book,
    String href, {
    int? maxChars,
  }) async {
    final trimmedHref = href.trim();
    if (trimmedHref.isEmpty) {
      throw ArgumentError('href must not be empty');
    }

    final bookKey = await _resolveBookKey(book);
    int? spineIndex = _bookIndexCache.get(bookKey)?.hrefToSpineIndex[trimmedHref];
    if (spineIndex == null) {
      final path = book.path;
      final format = book.format;
      spineIndex = await _runTask(
        () => _resolveHrefSync(path, format, trimmedHref),
      );
    }
    if (spineIndex == null) return '';

    return readChapterPlainText(book, spineIndex, maxChars: maxChars);
  }

  @override
  Future<String> readChapterPlainText(
    BookRef book,
    int spineIndex, {
    int? maxChars,
  }) async {
    final chapter = await readChapter(book, spineIndex);
    final text = chapter.plainText;
    if (maxChars == null || maxChars <= 0 || text.length <= maxChars) {
      return text;
    }
    return text.substring(0, maxChars);
  }

  @override
  Future<List<TtsSentenceUnit>> readChapterSentences(
    BookRef book,
    int spineIndex, {
    int maxSegmentLength = 400,
    bool skipLocalLinks = true,
  }) async {
    final chapter = await readChapter(book, spineIndex);
    final format = book.format ?? detectBookFormat(book.path);
    final preferHtml = format == BookFormat.mobi;
    final rawMarkup = chapter.rawMarkup;
    final title = chapter.title;
    final cfi = chapter.cfi;
    return _runTask(
      () => SentenceSegmenter(
        maxSegmentLength: maxSegmentLength,
        skipLocalLinks: skipLocalLinks,
      ).segmentMarkup(
        rawMarkup,
        spineIndex: spineIndex,
        chapterTitle: title,
        spineCfi: cfi,
        preferHtml: preferHtml,
      ),
    );
  }

  @override
  Stream<BookSearchProgress> search(
    BookRef book,
    String keyword, {
    SearchOptions options = const SearchOptions(),
  }) {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) {
      return Stream.error(ArgumentError('Search keyword must not be empty'));
    }

    if (!useIsolate) {
      return _searchInProcess(book.path, book.format, trimmed, options);
    }
    return _searchInIsolate(book.path, book.format, trimmed, options);
  }

  @override
  void evictBook(BookRef book) {
    final prefix = book.cacheKey ?? book.path;
    _bookIndexCache.removeWhere((k, _) => k.startsWith('$prefix|'));
    _chapterCache.removeWhere((k, _) => k.startsWith('$prefix|'));
  }

  @override
  void clearCache() {
    _bookIndexCache.clear();
    _chapterCache.clear();
  }

  Future<T> _runTask<T>(FutureOr<T> Function() task) {
    if (useIsolate) {
      return Isolate.run(task);
    }
    return Future<T>.sync(task);
  }

  Future<String> _resolveBookKey(BookRef book) async {
    final base = book.cacheKey ?? book.path;
    try {
      final stat = await File(book.path).stat();
      if (stat.type == FileSystemEntityType.notFound) {
        return '$base|missing';
      }
      return '$base|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
    } catch (_) {
      return '$base|unknown';
    }
  }

  Future<_BookIndexCache> _loadBookIndex(BookRef book, String key) async {
    final path = book.path;
    final format = book.format;
    final raw = await _runTask(() => _readIndexSync(path, format));
    final cached = _BookIndexCache(
      spineCount: raw.spineCount,
      spineLinear: raw.spineLinear,
      toc: raw.toc,
      hrefToSpineIndex: raw.hrefToSpineIndex,
    );
    _bookIndexCache.put(key, cached);
    return cached;
  }

  Stream<BookSearchProgress> _searchInIsolate(
    String path,
    BookFormat? format,
    String keyword,
    SearchOptions options,
  ) {
    late final StreamController<BookSearchProgress> controller;
    ReceivePort? receivePort;
    ReceivePort? errorPort;
    Isolate? isolate;
    var cancelled = false;

    void cleanup() {
      cancelled = true;
      isolate?.kill(priority: Isolate.immediate);
      isolate = null;
      receivePort?.close();
      receivePort = null;
      errorPort?.close();
      errorPort = null;
    }

    controller = StreamController<BookSearchProgress>(
      onListen: () async {
        final rp = ReceivePort();
        final ep = ReceivePort();
        receivePort = rp;
        errorPort = ep;

        rp.listen((message) {
          if (cancelled || controller.isClosed) return;
          if (message is Map<dynamic, dynamic>) {
            final type = message['type'];
            if (type == 'progress') {
              controller.add(
                BookSearchProgress.fromMap(
                  message['payload'] as Map<dynamic, dynamic>,
                ),
              );
            } else if (type == 'done') {
              cleanup();
              controller.close();
            } else if (type == 'error') {
              final err = message['message'] as String? ?? 'Search failed';
              cleanup();
              controller.addError(BookContentException(err));
              controller.close();
            }
          }
        });

        ep.listen((err) {
          if (cancelled || controller.isClosed) return;
          cleanup();
          controller.addError(BookContentException('Search isolate failed: $err'));
          controller.close();
        });

        try {
          isolate = await Isolate.spawn<_IsolateSearchArgs>(
            _isolateSearchEntry,
            _IsolateSearchArgs(
              sendPort: rp.sendPort,
              path: path,
              format: format,
              keyword: keyword,
              optionsMap: options.toMap(),
            ),
            onError: ep.sendPort,
          );
          if (cancelled) {
            cleanup();
          }
        } catch (e, st) {
          if (!controller.isClosed) {
            controller.addError(e, st);
            await controller.close();
          }
          cleanup();
        }
      },
      onCancel: cleanup,
    );

    return controller.stream;
  }

  Stream<BookSearchProgress> _searchInProcess(
    String path,
    BookFormat? format,
    String keyword,
    SearchOptions options,
  ) async* {
    final controller = StreamController<BookSearchProgress>();
    unawaited(
      _executeSearch(
        path: path,
        format: format,
        keyword: keyword,
        options: options,
        onProgress: controller.add,
      ).then<void>(
        (_) => controller.close(),
        onError: (Object e, StackTrace st) {
          controller.addError(e, st);
          controller.close();
        },
      ),
    );
    yield* controller.stream;
  }
}

final class _RawBookIndex {
  const _RawBookIndex({
    required this.spineCount,
    required this.spineLinear,
    required this.toc,
    required this.hrefToSpineIndex,
  });

  final int spineCount;
  final List<bool> spineLinear;
  final List<TocItem> toc;
  final Map<String, int> hrefToSpineIndex;
}

final class _IsolateSearchArgs {
  const _IsolateSearchArgs({
    required this.sendPort,
    required this.path,
    required this.format,
    required this.keyword,
    required this.optionsMap,
  });

  final SendPort sendPort;
  final String path;
  final BookFormat? format;
  final String keyword;
  final Map<String, Object?> optionsMap;
}

Future<void> _isolateSearchEntry(_IsolateSearchArgs args) async {
  try {
    final options = SearchOptions.fromMap(args.optionsMap);
    await _executeSearch(
      path: args.path,
      format: args.format,
      keyword: args.keyword,
      options: options,
      onProgress: (progress) {
        args.sendPort.send({
          'type': 'progress',
          'payload': progress.toMap(),
        });
      },
    );
    args.sendPort.send({'type': 'done'});
  } catch (e) {
    args.sendPort.send({
      'type': 'error',
      'message': e.toString(),
    });
  }
}

Future<ParsedBookMetadata> _readMetadataSync(
  String path,
  BookFormat? format,
) async {
  final doc = await openParsedBookDocument(path, formatHint: format);
  try {
    return doc.metadata;
  } finally {
    await doc.close();
  }
}

Future<_RawBookIndex> _readIndexSync(
  String path,
  BookFormat? format,
) async {
  final doc = await openParsedBookDocument(path, formatHint: format);
  try {
    final hrefMap = <String, int>{};
    final spineLinear = <bool>[];
    for (final sec in doc.spine) {
      hrefMap[sec.href] = sec.index;
      spineLinear.add(sec.linear);
    }
    return _RawBookIndex(
      spineCount: doc.spine.length,
      spineLinear: List<bool>.unmodifiable(spineLinear),
      toc: doc.toc,
      hrefToSpineIndex: hrefMap,
    );
  } finally {
    await doc.close();
  }
}

Future<int?> _resolveHrefSync(
  String path,
  BookFormat? format,
  String href,
) async {
  final doc = await openParsedBookDocument(path, formatHint: format);
  try {
    return doc.resolveHref(href);
  } finally {
    await doc.close();
  }
}

Future<ChapterContent> _readChapterSync(
  String path,
  BookFormat? format,
  int spineIndex,
) async {
  final doc = await openParsedBookDocument(path, formatHint: format);
  try {
    final raw = await doc.readSection(spineIndex);
    final plainText = SentenceSegmenter.extractPlainTextFromMarkup(
      raw.markup,
      preferHtml: raw.preferHtml,
      skipLocalLinks: false,
    );
    return ChapterContent(
      spineIndex: raw.spineIndex,
      href: raw.href,
      title: raw.title,
      plainText: plainText,
      rawMarkup: raw.markup,
      linear: raw.linear,
      cfi: raw.cfi ?? EpubCfiBuilder.fromSpineIndex(raw.spineIndex),
      byteSize: raw.byteSize > 0 ? raw.byteSize : raw.markup.length * 2,
    );
  } finally {
    await doc.close();
  }
}

Future<void> _executeSearch({
  required String path,
  required BookFormat? format,
  required String keyword,
  required SearchOptions options,
  required void Function(BookSearchProgress progress) onProgress,
}) async {
  final doc = await openParsedBookDocument(path, formatHint: format);
  try {
    final totalChapters = doc.spine.length;
    if (totalChapters == 0) {
      onProgress(
        const BookSearchProgress(
          progress: 1.0,
          completed: true,
          totalMatches: 0,
        ),
      );
      return;
    }

    final needle = options.matchCase ? keyword : keyword.toLowerCase();
    var totalMatches = 0;
    var emittedChapters = 0;

    void processSection(RawChapterSection section, int index) {
      final isDoneByLimit = emittedChapters >= options.maxResults;
      if (isDoneByLimit) return;

      final xmlDoc = section.markup.trim().isEmpty
          ? null
          : XmlDoc.parseXhtmlOrHtml(
              section.markup,
              preferHtml: section.preferHtml,
            );
      final plainText = xmlDoc == null
          ? ''
          : SentenceSegmenter.extractPlainText(xmlDoc, skipLocalLinks: false);
      final chapterCfi =
          section.cfi ?? EpubCfiBuilder.fromSpineIndex(section.spineIndex);

      final matches = _findMatchesInText(
        plainText: plainText,
        xmlDoc: xmlDoc,
        needle: needle,
        keywordLength: keyword.length,
        spineIndex: section.spineIndex,
        chapterTitle: section.title,
        chapterCfi: chapterCfi,
        options: options,
      );

      BookSearchChapterResult? chapterResult;
      if (matches.isNotEmpty) {
        chapterResult = BookSearchChapterResult(
          spineIndex: section.spineIndex,
          chapterTitle: section.title,
          chapterCfi: chapterCfi,
          matches: matches,
        );
        totalMatches += matches.length;
        emittedChapters++;
      }

      final progress = (index + 1) / totalChapters;
      final completed =
          index + 1 >= totalChapters || emittedChapters >= options.maxResults;
      onProgress(
        BookSearchProgress(
          progress: completed ? 1.0 : progress,
          completed: completed,
          totalMatches: totalMatches,
          chapterResult: chapterResult,
        ),
      );
    }

    if (doc is EpubDocumentParser) {
      await doc.withBatchReader((readOne) {
        for (var i = 0; i < totalChapters; i++) {
          if (emittedChapters >= options.maxResults) break;
          final section = readOne(i);
          processSection(section, i);
        }
      });
    } else {
      for (var i = 0; i < totalChapters; i++) {
        if (emittedChapters >= options.maxResults) break;
        final section = await doc.readSection(i);
        processSection(section, i);
      }
    }
  } finally {
    await doc.close();
  }
}

List<BookSearchMatch> _findMatchesInText({
  required String plainText,
  required XmlDoc? xmlDoc,
  required String needle,
  required int keywordLength,
  required int spineIndex,
  required String chapterTitle,
  required String chapterCfi,
  required SearchOptions options,
}) {
  if (plainText.isEmpty || needle.isEmpty) return const [];
  final haystack = options.matchCase ? plainText : plainText.toLowerCase();
  final matches = <BookSearchMatch>[];
  _ChapterDomTextIndex? domIndex;
  var domSearchCursor = 0;

  var pos = 0;
  while (matches.length < options.maxSnippetsPerChapter) {
    final hit = haystack.indexOf(needle, pos);
    if (hit < 0) break;
    final end = math.min(hit + keywordLength, plainText.length);

    final ctxLen = options.contextLength;
    final rawPreStart = math.max(0, hit - ctxLen);
    final rawPostEnd = math.min(plainText.length, end + ctxLen);

    var pre = plainText
        .substring(rawPreStart, hit)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trimLeft();
    var matchText = plainText.substring(hit, end);
    var post = plainText
        .substring(end, rawPostEnd)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trimRight();

    if (rawPreStart > 0 && pre.isNotEmpty) {
      pre = '…$pre';
    }
    if (rawPostEnd < plainText.length && post.isNotEmpty) {
      post = '$post…';
    }

    final snippetLimit = options.maxCharactersPerSnippet;
    if (snippetLimit != null && snippetLimit > 0) {
      if (pre.length > snippetLimit) {
        pre = pre.substring(pre.length - snippetLimit);
      }
      if (matchText.length > snippetLimit) {
        matchText = matchText.substring(0, snippetLimit);
      }
      if (post.length > snippetLimit) {
        post = post.substring(0, snippetLimit);
      }
    }

    // Lazily index DOM text nodes only when there is at least one hit, and
    // compute exact range CFIs ONLY for the matched snippets (avoiding full
    // chapter sentence segmentation on multi-megabyte single-chapter books).
    String? matchCfi;
    if (xmlDoc != null) {
      domIndex ??= _ChapterDomTextIndex.build(
        xmlDoc,
        matchCase: options.matchCase,
      );
      final located = domIndex.locateNext(
        needle: needle,
        keywordLength: keywordLength,
        startOffset: domSearchCursor,
        spineIndex: spineIndex,
        chapterCfi: chapterCfi,
      );
      if (located != null) {
        matchCfi = located.cfi;
        domSearchCursor = located.nextCursor;
      }
    }

    matches.add(
      BookSearchMatch(
        spineIndex: spineIndex,
        chapterTitle: chapterTitle,
        cfi: matchCfi ?? chapterCfi,
        pre: pre,
        match: matchText,
        post: post,
        charOffset: hit,
      ),
    );
    pos = hit + math.max(1, keywordLength);
  }

  return matches;
}

const Set<String> _searchIgnoredTags = {
  'script',
  'style',
  'head',
  'noscript',
  'template',
  'svg',
  'math',
  'rt',
  'rp',
};

final class _DomTextSpan {
  const _DomTextSpan(this.start, this.end, this.node);
  final int start;
  final int end;
  final XmlText node;
}

final class _ChapterDomTextIndex {
  _ChapterDomTextIndex._({
    required this.root,
    required this.haystack,
    required this.spans,
  });

  final XmlEl? root;
  final String haystack;
  final List<_DomTextSpan> spans;

  static _ChapterDomTextIndex build(XmlDoc doc, {required bool matchCase}) {
    final body = doc.body ?? doc.documentElement;
    final buffer = StringBuffer();
    final spans = <_DomTextSpan>[];
    var offset = 0;

    void walk(XmlNode node) {
      if (node is XmlEl) {
        if (_searchIgnoredTags.contains(node.localName.toLowerCase())) return;
        for (final child in node.children) {
          walk(child);
        }
      } else if (node is XmlText) {
        final data = node.value;
        if (data.isEmpty) return;
        final start = offset;
        offset += data.length;
        buffer.write(data);
        spans.add(_DomTextSpan(start, offset, node));
      }
    }

    walk(body);
    final raw = buffer.toString();
    return _ChapterDomTextIndex._(
      root: doc.documentElement,
      haystack: matchCase ? raw : raw.toLowerCase(),
      spans: spans,
    );
  }

  ({String cfi, int nextCursor})? locateNext({
    required String needle,
    required int keywordLength,
    required int startOffset,
    required int spineIndex,
    required String chapterCfi,
  }) {
    if (spans.isEmpty || startOffset >= haystack.length) return null;
    final hit = haystack.indexOf(needle, startOffset);
    if (hit < 0) return null;
    final end = math.min(hit + keywordLength, haystack.length);

    final startSpan = _findSpan(hit);
    final endSpan = _findSpan(math.max(hit, end - 1));
    if (startSpan == null || endSpan == null) return null;

    final startLocal = hit - startSpan.start;
    final endLocal = math.min(end - endSpan.start, endSpan.node.value.length);

    try {
      final cfi = EpubCfiBuilder.buildRangeFromNodes(
        CfiEndpoint(node: startSpan.node, offset: startLocal),
        CfiEndpoint(node: endSpan.node, offset: endLocal),
        spineCfi: chapterCfi,
        spineIndex: spineIndex,
        root: root,
      );
      return (cfi: cfi, nextCursor: hit + math.max(1, keywordLength));
    } catch (_) {
      return null;
    }
  }

  _DomTextSpan? _findSpan(int offset) {
    var lo = 0;
    var hi = spans.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final span = spans[mid];
      if (offset < span.start) {
        hi = mid - 1;
      } else if (offset >= span.end) {
        lo = mid + 1;
      } else {
        return span;
      }
    }
    return null;
  }
}
