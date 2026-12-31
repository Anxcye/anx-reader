import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/service/book_content/epub_document_parser.dart';
import 'package:anx_reader/service/book_content/fb2_document_parser.dart';
import 'package:anx_reader/service/book_content/mobi_document_parser.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:path/path.dart' as p;

/// Lightweight descriptor for a spine entry (no decompressed body retained).
class SpineSectionInfo {
  const SpineSectionInfo({
    required this.index,
    required this.href,
    required this.title,
    this.linear = true,
    this.cfi,
    this.size = 0,
  });

  final int index;
  final String href;
  final String title;
  final bool linear;
  final String? cfi;
  final int size;
}

/// Raw decompressed section markup returned by format-specific parsers.
class RawChapterSection {
  const RawChapterSection({
    required this.spineIndex,
    required this.href,
    required this.title,
    required this.markup,
    this.preferHtml = false,
    this.linear = true,
    this.cfi,
    this.byteSize = 0,
  });

  final int spineIndex;
  final String href;
  final String title;
  final String markup;
  final bool preferHtml;
  final bool linear;
  final String? cfi;
  final int byteSize;
}

/// Internal contract implemented by EPUB, FB2, MOBI, and AZW3 parsers.
abstract interface class ParsedBookDocument {
  BookFormat get format;
  ParsedBookMetadata get metadata;
  List<TocItem> get toc;
  List<SpineSectionInfo> get spine;

  Future<RawChapterSection> readSection(int spineIndex);
  int? resolveHref(String href);
  Future<void> close();
}

/// Detects format by extension first, then falls back to file magic bytes.
BookFormat detectBookFormat(String filePath, {Uint8List? headerBytes}) {
  final ext = p.extension(filePath).toLowerCase();
  switch (ext) {
    case '.epub':
      return BookFormat.epub;
    case '.fb2':
      return BookFormat.fb2;
    case '.mobi':
      return BookFormat.mobi;
    case '.azw3':
    case '.azw':
    case '.kf8':
      return BookFormat.azw3;
  }

  final bytes = headerBytes ?? _readHeaderSafely(filePath);
  if (bytes == null || bytes.isEmpty) return BookFormat.unknown;

  if (bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      (bytes[2] == 0x03 || bytes[2] == 0x05 || bytes[2] == 0x07) &&
      (bytes[3] == 0x04 || bytes[3] == 0x06 || bytes[3] == 0x08)) {
    return BookFormat.epub;
  }
  if (bytes.length >= 68) {
    final magic = ascii.decode(bytes.sublist(60, 68), allowInvalid: true);
    if (magic == 'BOOKMOBI') {
      return BookFormat.mobi;
    }
  }
  final prefix = utf8
      .decode(
        bytes.length > 256 ? bytes.sublist(0, 256) : bytes,
        allowMalformed: true,
      )
      .toLowerCase();
  if (prefix.contains('<fictionbook')) {
    return BookFormat.fb2;
  }
  return BookFormat.unknown;
}

Uint8List? _readHeaderSafely(String filePath) {
  final file = File(filePath);
  if (!file.existsSync()) return null;
  RandomAccessFile? raf;
  try {
    raf = file.openSync(mode: FileMode.read);
    final length = raf.lengthSync();
    final readLen = length < 256 ? length : 256;
    return raf.readSync(readLen);
  } catch (_) {
    return null;
  } finally {
    raf?.closeSync();
  }
}

/// Returns true when [filePath] has a `.pdf` extension (case-insensitive).
bool isPdfFilePath(String filePath) =>
    p.extension(filePath).toLowerCase() == '.pdf';

/// Returns the supported pure-Dart [BookFormat], or `null` for PDF and
/// unsupported formats.
BookFormat? detectSupportedNativeBookFormat(String filePath) {
  if (isPdfFilePath(filePath)) return null;
  final format = detectBookFormat(filePath);
  return format == BookFormat.unknown ? null : format;
}

/// Opens a book using the appropriate pure-Dart format parser.
Future<ParsedBookDocument> openParsedBookDocument(
  String filePath, {
  BookFormat? formatHint,
}) async {
  final file = File(filePath);
  if (!await file.exists()) {
    throw BookContentException('Book file does not exist: $filePath');
  }
  final format = (formatHint != null && formatHint != BookFormat.unknown)
      ? formatHint
      : detectBookFormat(filePath);
  return switch (format) {
    BookFormat.epub => EpubDocumentParser.open(filePath),
    BookFormat.fb2 => Fb2DocumentParser.open(filePath),
    BookFormat.mobi || BookFormat.azw3 => MobiDocumentParser.open(filePath),
    BookFormat.unknown =>
      throw BookContentException('Unsupported book format for: $filePath'),
  };
}

/// Infer image MIME type from header magic bytes or file path extension.
String inferImageMediaType(Uint8List bytes, {String? fallbackPath}) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46) {
    return 'image/gif';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  final ext = fallbackPath == null ? '' : p.extension(fallbackPath).toLowerCase();
  return switch (ext) {
    '.png' => 'image/png',
    '.gif' => 'image/gif',
    '.webp' => 'image/webp',
    '.svg' => 'image/svg+xml',
    _ => 'image/jpeg',
  };
}
