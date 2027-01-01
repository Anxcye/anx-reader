import 'dart:convert';
import 'dart:typed_data';

import 'package:anx_reader/models/toc_item.dart';
import 'package:crypto/crypto.dart';

/// Supported pure-Dart book container formats.
enum BookFormat {
  epub,
  fb2,
  mobi,
  azw3,
  unknown,
}

/// Lightweight book reference accepted by [BookContentEngine].
class BookRef {
  const BookRef({
    required this.path,
    this.format,
    this.cacheKey,
  });

  final String path;
  final BookFormat? format;
  final String? cacheKey;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BookRef &&
        other.path == path &&
        other.format == format &&
        other.cacheKey == cacheKey;
  }

  @override
  int get hashCode => Object.hash(path, format, cacheKey);
}

/// Parsed book metadata and optional embedded cover bytes.
class ParsedBookMetadata {
  const ParsedBookMetadata({
    required this.format,
    required this.title,
    this.subtitle,
    this.sortAs,
    this.authors = const [],
    this.contributors = const [],
    this.translators = const [],
    this.publisher,
    this.description,
    this.languages = const [],
    this.identifier,
    this.published,
    this.modified,
    this.subjects = const [],
    this.rights,
    this.coverBytes,
    this.coverMediaType,
  });

  /// Detected container format. For combo MOBI/KF8 files opened as KF8, this
  /// reports [BookFormat.azw3].
  final BookFormat format;
  final String title;
  final String? subtitle;
  final String? sortAs;
  final List<String> authors;
  final List<String> contributors;
  final List<String> translators;
  final String? publisher;
  final String? description;
  final List<String> languages;
  final String? identifier;
  final String? published;
  final String? modified;
  final List<String> subjects;
  final String? rights;
  final Uint8List? coverBytes;
  final String? coverMediaType;

  String get author => authors.join(', ');
  String? get language => languages.isEmpty ? null : languages.first;

  String? get coverBase64DataUri {
    final bytes = coverBytes;
    if (bytes == null || bytes.isEmpty) return null;
    final mime = (coverMediaType != null && coverMediaType!.isNotEmpty)
        ? coverMediaType!
        : 'image/jpeg';
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }
}

/// A single decompressed and parsed spine chapter.
class ChapterContent {
  const ChapterContent({
    required this.spineIndex,
    required this.href,
    required this.title,
    required this.plainText,
    required this.rawMarkup,
    this.linear = true,
    this.cfi,
    this.byteSize = 0,
  });

  final int spineIndex;
  final String href;
  final String title;
  final String plainText;
  final String rawMarkup;
  final bool linear;
  final String? cfi;
  final int byteSize;
}

/// Structured TTS sentence unit carrying dual positioning info (CFI + text
/// anchor fingerprint) so foreground highlight can recover from DOM drift.
final class TtsSentenceUnit {
  const TtsSentenceUnit({
    required this.spineIndex,
    required this.chapterTitle,
    required this.sentenceIndex,
    required this.text,
    required this.charOffset,
    this.cfi,
    this.contextHash,
  });

  final int spineIndex;
  final String chapterTitle;
  final int sentenceIndex;
  final String text;
  final int charOffset;
  final String? cfi;
  final String? contextHash;

  Map<String, Object?> toMap() => {
        'spineIndex': spineIndex,
        'chapterTitle': chapterTitle,
        'sentenceIndex': sentenceIndex,
        'text': text,
        'charOffset': charOffset,
        if (cfi != null) 'cfi': cfi,
        if (contextHash != null) 'contextHash': contextHash,
      };

  static TtsSentenceUnit fromMap(Map<dynamic, dynamic> map) {
    return TtsSentenceUnit(
      spineIndex: map['spineIndex'] as int,
      chapterTitle: map['chapterTitle'] as String? ?? '',
      sentenceIndex: map['sentenceIndex'] as int,
      text: map['text'] as String,
      charOffset: map['charOffset'] as int,
      cfi: map['cfi'] as String?,
      contextHash: map['contextHash'] as String?,
    );
  }

  /// Compute a stable compact fingerprint for fuzzy fallback matching when the
  /// WebView DOM diverges from raw chapter markup (e.g., whitespace, footnotes,
  /// or Simplified/Traditional conversion).
  static String computeContextHash(String text) {
    final normalized = text
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAll(
          RegExp(r'^[\p{P}\p{S}]+|[\p{P}\p{S}]+$', unicode: true),
          '',
        );
    final seed = normalized.isEmpty ? text.trim().toLowerCase() : normalized;
    final digest = sha1.convert(utf8.encode(seed)).toString();
    return digest.substring(0, 16);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TtsSentenceUnit &&
        other.spineIndex == spineIndex &&
        other.chapterTitle == chapterTitle &&
        other.sentenceIndex == sentenceIndex &&
        other.text == text &&
        other.charOffset == charOffset &&
        other.cfi == cfi &&
        other.contextHash == contextHash;
  }

  @override
  int get hashCode => Object.hash(
        spineIndex,
        chapterTitle,
        sentenceIndex,
        text,
        charOffset,
        cfi,
        contextHash,
      );

  @override
  String toString() =>
      'TtsSentenceUnit(spine: $spineIndex, idx: $sentenceIndex, offset: $charOffset, cfi: $cfi, text: $text)';
}

/// Configuration for streaming full-book keyword search.
class SearchOptions {
  const SearchOptions({
    this.matchCase = false,
    this.maxResults = 50,
    this.maxSnippetsPerChapter = 5,
    this.maxCharactersPerSnippet,
    this.contextLength = 50,
  });

  final bool matchCase;
  final int maxResults;
  final int maxSnippetsPerChapter;
  final int? maxCharactersPerSnippet;
  final int contextLength;

  Map<String, Object?> toMap() => {
        'matchCase': matchCase,
        'maxResults': maxResults,
        'maxSnippetsPerChapter': maxSnippetsPerChapter,
        'maxCharactersPerSnippet': maxCharactersPerSnippet,
        'contextLength': contextLength,
      };

  static SearchOptions fromMap(Map<dynamic, dynamic> map) {
    return SearchOptions(
      matchCase: map['matchCase'] as bool? ?? false,
      maxResults: map['maxResults'] as int? ?? 50,
      maxSnippetsPerChapter: map['maxSnippetsPerChapter'] as int? ?? 5,
      maxCharactersPerSnippet: map['maxCharactersPerSnippet'] as int?,
      contextLength: map['contextLength'] as int? ?? 50,
    );
  }
}

/// A single keyword hit within a chapter.
class BookSearchMatch {
  const BookSearchMatch({
    required this.spineIndex,
    required this.chapterTitle,
    required this.cfi,
    required this.pre,
    required this.match,
    required this.post,
    required this.charOffset,
  });

  final int spineIndex;
  final String chapterTitle;
  final String cfi;
  final String pre;
  final String match;
  final String post;
  final int charOffset;

  Map<String, Object?> toMap() => {
        'spineIndex': spineIndex,
        'chapterTitle': chapterTitle,
        'cfi': cfi,
        'pre': pre,
        'match': match,
        'post': post,
        'charOffset': charOffset,
      };

  static BookSearchMatch fromMap(Map<dynamic, dynamic> map) {
    return BookSearchMatch(
      spineIndex: map['spineIndex'] as int,
      chapterTitle: map['chapterTitle'] as String? ?? '',
      cfi: map['cfi'] as String? ?? '',
      pre: map['pre'] as String? ?? '',
      match: map['match'] as String? ?? '',
      post: map['post'] as String? ?? '',
      charOffset: map['charOffset'] as int? ?? 0,
    );
  }
}

/// All matched snippets grouped under a single chapter.
class BookSearchChapterResult {
  const BookSearchChapterResult({
    required this.spineIndex,
    required this.chapterTitle,
    required this.chapterCfi,
    required this.matches,
  });

  final int spineIndex;
  final String chapterTitle;
  final String chapterCfi;
  final List<BookSearchMatch> matches;

  Map<String, Object?> toMap() => {
        'spineIndex': spineIndex,
        'chapterTitle': chapterTitle,
        'chapterCfi': chapterCfi,
        'matches': matches.map((m) => m.toMap()).toList(),
      };

  static BookSearchChapterResult fromMap(Map<dynamic, dynamic> map) {
    final rawMatches = map['matches'] as List? ?? const [];
    return BookSearchChapterResult(
      spineIndex: map['spineIndex'] as int,
      chapterTitle: map['chapterTitle'] as String? ?? '',
      chapterCfi: map['chapterCfi'] as String? ?? '',
      matches: rawMatches
          .whereType<Map<dynamic, dynamic>>()
          .map(BookSearchMatch.fromMap)
          .toList(),
    );
  }
}

/// Incremental progress event emitted by [BookContentEngine.search].
class BookSearchProgress {
  const BookSearchProgress({
    required this.progress,
    required this.completed,
    required this.totalMatches,
    this.chapterResult,
  });

  final double progress;
  final bool completed;
  final int totalMatches;
  final BookSearchChapterResult? chapterResult;

  Map<String, Object?> toMap() => {
        'progress': progress,
        'completed': completed,
        'totalMatches': totalMatches,
        if (chapterResult != null) 'chapterResult': chapterResult!.toMap(),
      };

  static BookSearchProgress fromMap(Map<dynamic, dynamic> map) {
    final rawChapter = map['chapterResult'];
    return BookSearchProgress(
      progress: (map['progress'] as num).toDouble(),
      completed: map['completed'] as bool? ?? false,
      totalMatches: map['totalMatches'] as int? ?? 0,
      chapterResult: rawChapter is Map<dynamic, dynamic>
          ? BookSearchChapterResult.fromMap(rawChapter)
          : null,
    );
  }
}

/// Typed exception raised for unsupported, encrypted, or malformed books.
class BookContentException implements Exception {
  const BookContentException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => cause == null
      ? 'BookContentException: $message'
      : 'BookContentException: $message ($cause)';
}

/// Pure-Dart book content engine (no Flutter UI, no WebView, no native FFI).
abstract interface class BookContentEngine {
  Future<ParsedBookMetadata> readMetadata(BookRef book);

  Future<List<TocItem>> readToc(BookRef book);

  Future<int> getSpineCount(BookRef book);

  /// Returns the `linear` flag for each spine item in reading order (`false`
  /// for OPF `<itemref linear="no"/>` auxiliary/footnote items).
  Future<List<bool>> getSpineLinearity(BookRef book);

  Future<ChapterContent> readChapter(BookRef book, int spineIndex);

  Future<String> readChapterByHref(
    BookRef book,
    String href, {
    int? maxChars,
  });

  Future<String> readChapterPlainText(
    BookRef book,
    int spineIndex, {
    int? maxChars,
  });

  Future<List<TtsSentenceUnit>> readChapterSentences(
    BookRef book,
    int spineIndex, {
    int maxSegmentLength = 400,
    bool skipLocalLinks = true,
  });

  Stream<BookSearchProgress> search(
    BookRef book,
    String keyword, {
    SearchOptions options = const SearchOptions(),
  });

  void evictBook(BookRef book);

  void clearCache();
}
