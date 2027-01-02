import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/service/book_content/book_document_parser.dart';
import 'package:anx_reader/service/book_content/epub_cfi_builder.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/book_content/xml_dom.dart';
import 'package:path/path.dart' as p;

const Map<int, String> _mobiEncodingMap = {
  1252: 'windows-1252',
  65001: 'utf-8',
};

const Map<int, (String name, bool isUint, bool many)> _exthRecordTypes = {
  100: ('creator', false, true),
  101: ('publisher', false, false),
  103: ('description', false, false),
  104: ('isbn', false, false),
  105: ('subject', false, true),
  106: ('date', false, false),
  108: ('contributor', false, true),
  109: ('rights', false, false),
  110: ('subjectCode', false, true),
  112: ('source', false, true),
  113: ('asin', false, false),
  121: ('boundary', true, false),
  122: ('fixedLayout', false, false),
  125: ('numResources', true, false),
  126: ('originalResolution', false, false),
  127: ('zeroGutter', false, false),
  128: ('zeroMargin', false, false),
  129: ('coverURI', false, false),
  132: ('regionMagnification', false, false),
  201: ('coverOffset', true, false),
  202: ('thumbnailOffset', true, false),
  503: ('title', false, false),
  524: ('language', false, true),
  527: ('pageProgressionDirection', false, false),
};

const Map<int, List<String?>> _mobiLangTable = {
  1: [
    'ar', 'ar-SA', 'ar-IQ', 'ar-EG', 'ar-LY', 'ar-DZ', 'ar-MA', 'ar-TN',
    'ar-OM', 'ar-YE', 'ar-SY', 'ar-JO', 'ar-LB', 'ar-KW', 'ar-AE', 'ar-BH',
    'ar-QA',
  ],
  2: ['bg'],
  3: ['ca'],
  4: ['zh', 'zh-TW', 'zh-CN', 'zh-HK', 'zh-SG'],
  5: ['cs'],
  6: ['da'],
  7: ['de', 'de-DE', 'de-CH', 'de-AT', 'de-LU', 'de-LI'],
  8: ['el'],
  9: [
    'en', 'en-US', 'en-GB', 'en-AU', 'en-CA', 'en-NZ', 'en-IE', 'en-ZA',
    'en-JM', null, 'en-BZ', 'en-TT', 'en-ZW', 'en-PH',
  ],
  10: [
    'es', 'es-ES', 'es-MX', null, 'es-GT', 'es-CR', 'es-PA', 'es-DO',
    'es-VE', 'es-CO', 'es-PE', 'es-AR', 'es-EC', 'es-CL', 'es-UY', 'es-PY',
    'es-BO', 'es-SV', 'es-HN', 'es-NI', 'es-PR',
  ],
  11: ['fi'],
  12: ['fr', 'fr-FR', 'fr-BE', 'fr-CA', 'fr-CH', 'fr-LU', 'fr-MC'],
  13: ['he'],
  14: ['hu'],
  15: ['is'],
  16: ['it', 'it-IT', 'it-CH'],
  17: ['ja'],
  18: ['ko'],
  19: ['nl', 'nl-NL', 'nl-BE'],
  20: ['no', 'nb', 'nn'],
  21: ['pl'],
  22: ['pt', 'pt-BR', 'pt-PT'],
  23: ['rm'],
  24: ['ro'],
  25: ['ru'],
  26: ['hr', null, 'sr'],
  27: ['sk'],
  28: ['sq'],
  29: ['sv', 'sv-SE', 'sv-FI'],
  30: ['th'],
  31: ['tr'],
  32: ['ur'],
  33: ['id'],
  34: ['uk'],
  35: ['be'],
  36: ['sl'],
  37: ['et'],
  38: ['lv'],
  39: ['lt'],
  41: ['fa'],
  42: ['vi'],
};

final RegExp _mbpPagebreakRegex = RegExp(
  r'<\s*(?:mbp:)?pagebreak[^>]*>',
  caseSensitive: false,
);
final RegExp _fileposRegex = RegExp(
  r'''<[^<>]+filepos=['"]?(\d+)[^<>]*>''',
  caseSensitive: false,
);
final RegExp _kindlePosRegex = RegExp(r'kindle:pos:fid:(\w+):off:(\w+)');
final RegExp _fragmentSelectorRegex = RegExp(
  r'''\s(id|name|aid)\s*=\s*['"]([^'"]*)['"]''',
  caseSensitive: false,
);

/// Pure-Dart MOBI6 / AZW3 (KF8) / Combo MOBI+KF8 parser ported from
/// `assets/foliate-js/src/mobi.js` with random-access PDB record reading.
class MobiDocumentParser implements ParsedBookDocument {
  MobiDocumentParser._({
    required _MobiContainer container,
    required this.format,
    required this.metadata,
    required this.toc,
    required this.spine,
    required _MobiImpl impl,
  })  : _container = container,
        _impl = impl;

  final _MobiContainer _container;
  final _MobiImpl _impl;

  @override
  final BookFormat format;

  @override
  final ParsedBookMetadata metadata;

  @override
  final List<TocItem> toc;

  @override
  final List<SpineSectionInfo> spine;

  static Future<MobiDocumentParser> open(String filePath) async {
    final container = await _MobiContainer.open(filePath);
    try {
      final header0 = container.readRawRecord(0);
      var headers = _parseHeaders(header0);
      var startRecord = 0;
      var isKf8 = headers.mobi.version >= 8;

      if (!isKf8) {
        final boundary = headers.exth.getUint('boundary');
        if (boundary != null &&
            boundary < 0xFFFFFFFF &&
            boundary < container.numRecords) {
          try {
            final kf8Header = _parseHeaders(container.readRawRecord(boundary));
            headers = kf8Header;
            startRecord = boundary;
            isKf8 = true;
          } catch (_) {
            // Fall back to MOBI6 part if combo KF8 header is invalid.
          }
        }
      }

      if (headers.palmdoc.encryption != 0) {
        throw const BookContentException(
          'DRM-protected MOBI/AZW3 files are not supported',
        );
      }

      container.configure(headers: headers, startRecord: startRecord);

      final _MobiImpl impl;
      if (isKf8) {
        impl = _Kf8Impl(container);
      } else {
        impl = _Mobi6Impl(container);
      }
      await impl.init();

      final ext = p.extension(filePath).toLowerCase();
      final resolvedFormat = isKf8
          ? BookFormat.azw3
          : (ext == '.azw3' ? BookFormat.azw3 : BookFormat.mobi);

      final coverData = container.extractCover();
      final metadata = container.buildMetadata(
        format: resolvedFormat,
        coverBytes: coverData?.$1,
        coverMediaType: coverData?.$2,
      );

      return MobiDocumentParser._(
        container: container,
        format: resolvedFormat,
        metadata: metadata,
        toc: impl.toc,
        spine: impl.spine,
        impl: impl,
      );
    } catch (e) {
      await container.close();
      if (e is BookContentException) rethrow;
      throw BookContentException(
        'Failed to parse MOBI/AZW3 file: $filePath',
        cause: e,
      );
    }
  }

  @override
  Future<RawChapterSection> readSection(int spineIndex) async {
    if (spineIndex < 0 || spineIndex >= spine.length) {
      throw RangeError.range(spineIndex, 0, spine.length - 1, 'spineIndex');
    }
    return _impl.readSection(spineIndex);
  }

  @override
  int? resolveHref(String href) => _impl.resolveHref(href);

  @override
  Future<void> close() => _container.close();
}

// =============================================================================
// Headers & PDB Container
// =============================================================================

final class _PalmDocHeader {
  const _PalmDocHeader({
    required this.compression,
    required this.numTextRecords,
    required this.recordSize,
    required this.encryption,
  });

  final int compression;
  final int numTextRecords;
  final int recordSize;
  final int encryption;
}

final class _MobiHeader {
  const _MobiHeader({
    required this.magic,
    required this.length,
    required this.type,
    required this.encoding,
    required this.uid,
    required this.version,
    required this.titleBytes,
    required this.language,
    required this.resourceStart,
    required this.huffcdic,
    required this.numHuffcdic,
    required this.exthFlag,
    required this.trailingFlags,
    required this.indx,
  });

  final String magic;
  final int length;
  final int type;
  final int encoding;
  final int uid;
  final int version;
  final Uint8List titleBytes;
  final String? language;
  final int resourceStart;
  final int huffcdic;
  final int numHuffcdic;
  final int exthFlag;
  final int trailingFlags;
  final int indx;
}

final class _Kf8Header {
  const _Kf8Header({
    required this.resourceStart,
    required this.fdst,
    required this.numFdst,
    required this.frag,
    required this.skel,
    required this.guide,
  });

  final int resourceStart;
  final int fdst;
  final int numFdst;
  final int frag;
  final int skel;
  final int guide;
}

final class _ExthData {
  const _ExthData(this.strings, this.lists, this.uints);

  final Map<String, String> strings;
  final Map<String, List<String>> lists;
  final Map<String, int> uints;

  String? getString(String key) => strings[key];
  List<String> getList(String key) => lists[key] ?? const [];
  int? getUint(String key) => uints[key];

  static const _ExthData empty = _ExthData({}, {}, {});
}

final class _MobiHeaders {
  const _MobiHeaders({
    required this.palmdoc,
    required this.mobi,
    required this.exth,
    required this.kf8,
  });

  final _PalmDocHeader palmdoc;
  final _MobiHeader mobi;
  final _ExthData exth;
  final _Kf8Header? kf8;
}

int _u8(Uint8List b, int offset) =>
    (offset >= 0 && offset < b.length) ? b[offset] : 0;

int _u16(Uint8List b, int offset) =>
    (offset >= 0 && offset + 2 <= b.length)
        ? ByteData.sublistView(b, offset, offset + 2).getUint16(0)
        : 0;

int _u32(Uint8List b, int offset) =>
    (offset >= 0 && offset + 4 <= b.length)
        ? ByteData.sublistView(b, offset, offset + 4).getUint32(0)
        : 0;

String _ascii(Uint8List b, int start, int length) {
  if (start < 0 || start >= b.length) return '';
  final end = math.min(start + length, b.length);
  return ascii.decode(b.sublist(start, end), allowInvalid: true);
}

_MobiHeaders _parseHeaders(Uint8List buf) {
  if (buf.length < 132) {
    throw const BookContentException('MOBI header record is too short');
  }
  final palmdoc = _PalmDocHeader(
    compression: _u16(buf, 0),
    numTextRecords: _u16(buf, 8),
    recordSize: _u16(buf, 10),
    encryption: _u16(buf, 12),
  );
  final magic = _ascii(buf, 16, 4);
  if (magic != 'MOBI') {
    throw BookContentException('Missing MOBI header magic (got "$magic")');
  }

  final length = _u32(buf, 20);
  final encoding = _u32(buf, 28);
  final version = _u32(buf, 36);
  final titleOffset = _u32(buf, 84);
  final titleLength = _u32(buf, 88);
  final localeRegion = _u8(buf, 94);
  final localeLang = _u8(buf, 95);

  final titleEnd = math.min(titleOffset + titleLength, buf.length);
  final titleBytes = (titleOffset < titleEnd)
      ? buf.sublist(titleOffset, titleEnd)
      : Uint8List(0);

  final langList = _mobiLangTable[localeLang];
  final regionIdx = localeRegion >> 2;
  final language = langList == null
      ? null
      : ((regionIdx < langList.length ? langList[regionIdx] : null) ??
          langList.first);

  final exthFlag = _u32(buf, 128);
  final trailingFlags = buf.length >= 244 ? _u32(buf, 240) : 0;
  final indx = buf.length >= 248 ? _u32(buf, 244) : 0xFFFFFFFF;

  final mobi = _MobiHeader(
    magic: magic,
    length: length,
    type: _u32(buf, 24),
    encoding: encoding,
    uid: _u32(buf, 32),
    version: version,
    titleBytes: titleBytes,
    language: language,
    resourceStart: _u32(buf, 108),
    huffcdic: _u32(buf, 112),
    numHuffcdic: _u32(buf, 116),
    exthFlag: exthFlag,
    trailingFlags: trailingFlags,
    indx: indx,
  );

  final exth = (exthFlag & 0x40) != 0 && length + 16 < buf.length
      ? _parseExth(buf.sublist(length + 16), encoding)
      : _ExthData.empty;

  final kf8 = (version >= 8 && buf.length >= 264)
      ? _Kf8Header(
          resourceStart: _u32(buf, 108),
          fdst: _u32(buf, 192),
          numFdst: _u32(buf, 196),
          frag: _u32(buf, 248),
          skel: _u32(buf, 252),
          guide: _u32(buf, 260),
        )
      : null;

  return _MobiHeaders(palmdoc: palmdoc, mobi: mobi, exth: exth, kf8: kf8);
}

_ExthData _parseExth(Uint8List buf, int encodingCode) {
  if (buf.length < 12) return _ExthData.empty;
  final magic = _ascii(buf, 0, 4);
  if (magic != 'EXTH') return _ExthData.empty;
  final count = _u32(buf, 8);
  final encodingName = _mobiEncodingMap[encodingCode] ?? 'utf-8';

  final strings = <String, String>{};
  final lists = <String, List<String>>{};
  final uints = <String, int>{};

  var offset = 12;
  for (var i = 0; i < count; i++) {
    if (offset + 8 > buf.length) break;
    final type = _u32(buf, offset);
    final recLen = _u32(buf, offset + 4);
    if (recLen < 8 || offset + recLen > buf.length) break;

    final spec = _exthRecordTypes[type];
    if (spec != null) {
      final (name, isUint, many) = spec;
      final data = buf.sublist(offset + 8, offset + recLen);
      if (isUint) {
        if (data.length >= 4) {
          uints[name] = _u32(data, 0);
        } else if (data.length >= 2) {
          uints[name] = _u16(data, 0);
        } else if (data.isNotEmpty) {
          uints[name] = data[0];
        }
      } else {
        final decoded = decodeBytesWithEncoding(data, encodingName);
        if (many) {
          lists.putIfAbsent(name, () => []).add(decoded);
        } else {
          strings[name] = decoded;
        }
      }
    }
    offset += recLen;
  }

  return _ExthData(strings, lists, uints);
}

class _MobiContainer {
  _MobiContainer._({
    required RandomAccessFile raf,
    required this.pdbName,
    required this.pdbType,
    required this.pdbCreator,
    required List<(int start, int end)> offsets,
  })  : _raf = raf,
        _offsets = offsets;

  final RandomAccessFile _raf;
  final String pdbName;
  final String pdbType;
  final String pdbCreator;
  final List<(int start, int end)> _offsets;

  late _MobiHeaders headers;
  int _startRecord = 0;
  late String _encodingName;
  late Uint8List Function(Uint8List) _decompress;
  late int _numTrailingEntries;
  late bool _hasMultibyte;

  int get numRecords => _offsets.length;

  static Future<_MobiContainer> open(String filePath) async {
    final raf = await File(filePath).open(mode: FileMode.read);
    try {
      final fileLen = await raf.length();
      if (fileLen < 78) {
        throw const BookContentException('File too small to be a PDB/MOBI book');
      }
      final pdbBuf = await raf.read(78);
      final pdbName = _ascii(pdbBuf, 0, 32).replaceAll('\u0000', '').trim();
      final pdbType = _ascii(pdbBuf, 60, 4);
      final pdbCreator = _ascii(pdbBuf, 64, 4);
      final numRecords = _u16(pdbBuf, 76);

      if (pdbType != 'BOOK' && pdbCreator != 'MOBI') {
        throw BookContentException(
          'Unsupported PDB type/creator: $pdbType/$pdbCreator',
        );
      }
      if (78 + numRecords * 8 > fileLen) {
        throw const BookContentException('Corrupt PDB record table');
      }

      final tableBuf = await raf.read(numRecords * 8);
      final starts = List<int>.generate(
        numRecords,
        (i) => _u32(tableBuf, i * 8),
      );
      final offsets = <(int, int)>[];
      for (var i = 0; i < numRecords; i++) {
        final start = starts[i];
        final end = (i + 1 < numRecords) ? starts[i + 1] : fileLen;
        if (start > fileLen || end < start) {
          throw const BookContentException('Invalid PDB record offset bounds');
        }
        offsets.add((start, end));
      }

      return _MobiContainer._(
        raf: raf,
        pdbName: pdbName,
        pdbType: pdbType,
        pdbCreator: pdbCreator,
        offsets: offsets,
      );
    } catch (e) {
      await raf.close();
      if (e is BookContentException) rethrow;
      throw BookContentException('Failed to open MOBI container', cause: e);
    }
  }

  void configure({
    required _MobiHeaders headers,
    required int startRecord,
  }) {
    this.headers = headers;
    _startRecord = startRecord;
    _encodingName = _mobiEncodingMap[headers.mobi.encoding] ?? 'utf-8';

    final flags = headers.mobi.trailingFlags;
    _hasMultibyte = (flags & 1) != 0;
    _numTrailingEntries = _countBitsSet(flags >>> 1);

    final compression = headers.palmdoc.compression;
    if (compression == 1) {
      _decompress = (data) => data;
    } else if (compression == 2) {
      _decompress = _decompressPalmDoc;
    } else if (compression == 17480) {
      _decompress = _buildHuffCdicDecompressor(headers.mobi, readRecord);
    } else {
      throw BookContentException('Unsupported MOBI compression: $compression');
    }
  }

  Uint8List readRawRecord(int absIndex) {
    if (absIndex < 0 || absIndex >= _offsets.length) {
      throw RangeError.range(absIndex, 0, _offsets.length - 1, 'recordIndex');
    }
    final (start, end) = _offsets[absIndex];
    _raf.setPositionSync(start);
    return _raf.readSync(end - start);
  }

  Uint8List readRecord(int relIndex) => readRawRecord(_startRecord + relIndex);

  Uint8List readTextRecord(int textIndex) {
    final raw = readRecord(textIndex + 1);
    final stripped = _removeTrailingEntries(raw);
    return _decompress(stripped);
  }

  Uint8List readResource(int resourceIndex) {
    final absIndex = headers.mobi.resourceStart + resourceIndex;
    final raw = readRawRecord(absIndex);
    if (raw.length >= 12) {
      final magic = _ascii(raw, 0, 4);
      if (magic == 'VIDE' || magic == 'AUDI') {
        return raw.sublist(12);
      }
    }
    return raw;
  }

  String decode(Uint8List bytes) =>
      decodeBytesWithEncoding(bytes, _encodingName);

  Uint8List encodeAscii(String text) => Uint8List.fromList(utf8.encode(text));

  (Uint8List, String)? extractCover() {
    final exth = headers.exth;
    final coverOffset = exth.getUint('coverOffset');
    final thumbOffset = exth.getUint('thumbnailOffset');
    final offset = (coverOffset != null && coverOffset < 0xFFFFFFFF)
        ? coverOffset
        : ((thumbOffset != null && thumbOffset < 0xFFFFFFFF)
            ? thumbOffset
            : null);
    if (offset == null) return null;
    try {
      final bytes = readResource(offset);
      if (bytes.isEmpty) return null;
      return (bytes, inferImageMediaType(bytes));
    } catch (_) {
      return null;
    }
  }

  ParsedBookMetadata buildMetadata({
    required BookFormat format,
    Uint8List? coverBytes,
    String? coverMediaType,
  }) {
    final exth = headers.exth;
    final rawTitle = exth.getString('title') ?? decode(headers.mobi.titleBytes);
    final title = unescapeEntities(rawTitle).trim();
    final authors = exth
        .getList('creator')
        .map((e) => unescapeEntities(e).trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final contributors = exth
        .getList('contributor')
        .map((e) => unescapeEntities(e).trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final subjects = exth
        .getList('subject')
        .map((e) => unescapeEntities(e).trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final languages = exth.getList('language').isNotEmpty
        ? exth.getList('language')
        : (headers.mobi.language != null ? [headers.mobi.language!] : const <String>[]);

    String? unesc(String? v) {
      if (v == null) return null;
      final t = unescapeEntities(v).trim();
      return t.isEmpty ? null : t;
    }

    return ParsedBookMetadata(
      format: format,
      title: title.isNotEmpty ? title : (pdbName.isNotEmpty ? pdbName : 'Unknown'),
      authors: authors,
      contributors: contributors,
      publisher: unesc(exth.getString('publisher')),
      description: unesc(exth.getString('description')),
      languages: languages,
      identifier: headers.mobi.uid.toString(),
      published: unesc(exth.getString('date')),
      subjects: subjects,
      rights: unesc(exth.getString('rights')),
      coverBytes: coverBytes,
      coverMediaType: coverMediaType,
    );
  }

  List<_NcxEntry>? readNcx() {
    final indx = headers.mobi.indx;
    if (indx >= 0xFFFFFFFF) return null;
    try {
      return _getNcx(indx, readRecord);
    } catch (_) {
      return null;
    }
  }

  Uint8List _removeTrailingEntries(Uint8List array) {
    var current = array;
    for (var i = 0; i < _numTrailingEntries; i++) {
      if (current.isEmpty) break;
      final len = _getVarLenFromEnd(current);
      if (len <= 0 || len > current.length) break;
      current = current.sublist(0, current.length - len);
    }
    if (_hasMultibyte && current.isNotEmpty) {
      final len = (current.last & 0x3) + 1;
      if (len <= current.length) {
        current = current.sublist(0, current.length - len);
      }
    }
    return current;
  }

  Future<void> close() async {
    await _raf.close();
  }
}

// =============================================================================
// Compression & VarLen Helpers
// =============================================================================

(int value, int length) _getVarLen(Uint8List bytes, int start) {
  var value = 0;
  var length = 0;
  final end = math.min(start + 4, bytes.length);
  for (var i = start; i < end; i++) {
    final b = bytes[i];
    value = ((value << 7) | (b & 0x7F)) & 0xFFFFFFFF;
    length++;
    if ((b & 0x80) != 0) break;
  }
  return (value, length);
}

int _getVarLenFromEnd(Uint8List bytes) {
  var value = 0;
  final start = math.max(0, bytes.length - 4);
  for (var i = start; i < bytes.length; i++) {
    final b = bytes[i];
    if ((b & 0x80) != 0) value = 0;
    value = (value << 7) | (b & 0x7F);
  }
  return value;
}

int _countBitsSet(int value) {
  var v = value;
  var count = 0;
  while (v > 0) {
    if ((v & 1) == 1) count++;
    v >>= 1;
  }
  return count;
}

int _countUnsetEnd(int value) {
  if (value == 0) return 0;
  var v = value;
  var count = 0;
  while ((v & 1) == 0) {
    v >>= 1;
    count++;
  }
  return count;
}

Uint8List _decompressPalmDoc(Uint8List input) {
  final out = BytesBuilder(copy: false);
  final outBytes = <int>[];
  for (var i = 0; i < input.length; i++) {
    final b = input[i];
    if (b == 0) {
      outBytes.add(0);
    } else if (b <= 8) {
      final end = math.min(i + b + 1, input.length);
      for (var j = i + 1; j < end; j++) {
        outBytes.add(input[j]);
      }
      i += b;
    } else if (b <= 0x7F) {
      outBytes.add(b);
    } else if (b <= 0xBF) {
      if (i + 1 >= input.length) break;
      final next = input[++i];
      final combined = (b << 8) | next;
      final distance = (combined & 0x3FFF) >>> 3;
      final length = (combined & 0x7) + 3;
      if (distance > 0 && distance <= outBytes.length) {
        for (var j = 0; j < length; j++) {
          outBytes.add(outBytes[outBytes.length - distance]);
        }
      }
    } else {
      outBytes.add(32);
      outBytes.add(b ^ 0x80);
    }
  }
  out.add(outBytes);
  return out.takeBytes();
}

int _read32Bits(Uint8List bytes, int bitOffset) {
  final startByte = bitOffset >> 3;
  final endBit = bitOffset + 32;
  final endByte = endBit >> 3;
  var bits = 0;
  for (var i = startByte; i <= endByte; i++) {
    final b = (i >= 0 && i < bytes.length) ? bytes[i] : 0;
    bits = (bits << 8) | b;
  }
  return (bits >> (8 - (endBit & 7))) & 0xFFFFFFFF;
}

Uint8List Function(Uint8List) _buildHuffCdicDecompressor(
  _MobiHeader mobi,
  Uint8List Function(int index) readRecord,
) {
  final huff = readRecord(mobi.huffcdic);
  if (_ascii(huff, 0, 4) != 'HUFF') {
    throw const BookContentException('Invalid HUFF record');
  }
  final offset1 = _u32(huff, 8);
  final offset2 = _u32(huff, 12);

  final table1 = List<(bool found, int codeLength, int value)>.generate(
    256,
    (i) {
      final x = _u32(huff, offset1 + i * 4);
      return ((x & 0x80) != 0, x & 0x1F, x >>> 8);
    },
  );
  final table2 = <(int minCode, int maxCode)?>[null];
  for (var i = 0; i < 32; i++) {
    final pos = offset2 + i * 8;
    table2.add((_u32(huff, pos), _u32(huff, pos + 4)));
  }

  final dictionary = <(Uint8List bytes, bool decompressed)>[];
  for (var i = 1; i < mobi.numHuffcdic; i++) {
    final rec = readRecord(mobi.huffcdic + i);
    if (_ascii(rec, 0, 4) != 'CDIC') {
      throw const BookContentException('Invalid CDIC record');
    }
    final cdicLength = _u32(rec, 4);
    final numEntries = _u32(rec, 8);
    final codeLength = _u32(rec, 12);
    final n = math.min(1 << codeLength, numEntries - dictionary.length);
    final buffer = rec.sublist(cdicLength);
    for (var j = 0; j < n; j++) {
      final offset = _u16(buffer, j * 2);
      final x = _u16(buffer, offset);
      final length = x & 0x7FFF;
      final decompressed = (x & 0x8000) != 0;
      final value = buffer.sublist(offset + 2, offset + 2 + length);
      dictionary.add((value, decompressed));
    }
  }

  Uint8List decompress(Uint8List input, [int depth = 0]) {
    if (depth > 32) {
      throw const BookContentException('HUFF/CDIC recursion limit exceeded');
    }
    final out = BytesBuilder(copy: false);
    final bitLength = input.length * 8;
    var i = 0;
    while (i < bitLength) {
      final bits = _read32Bits(input, i);
      final entry = table1[bits >>> 24];
      var found = entry.$1;
      var codeLength = entry.$2;
      var value = entry.$3;
      if (!found) {
        while (codeLength > 0 &&
            codeLength < table2.length &&
            (bits >>> (32 - codeLength)) < table2[codeLength]!.$1) {
          codeLength++;
        }
        if (codeLength <= 0 || codeLength >= table2.length) break;
        value = table2[codeLength]!.$2;
      }
      i += codeLength;
      if (i > bitLength) break;
      final code = value - (bits >>> (32 - codeLength));
      if (code < 0 || code >= dictionary.length) {
        throw const BookContentException('HUFF/CDIC dictionary index out of bounds');
      }
      var (result, decompressed) = dictionary[code];
      if (!decompressed) {
        result = decompress(result, depth + 1);
        dictionary[code] = (result, true);
      }
      out.add(result);
    }
    return out.takeBytes();
  }

  return decompress;
}

// =============================================================================
// INDX / TAGX / CNCX / NCX Parsing
// =============================================================================

final class _IndexRow {
  const _IndexRow(this.name, this.tagMap);
  final String name;
  final Map<int, List<int>> tagMap;
}

final class _IndexData {
  const _IndexData(this.table, this.cncx);
  final List<_IndexRow> table;
  final Map<int, String> cncx;
}

_IndexData _getIndexData(
  int indxIndex,
  Uint8List Function(int index) readRecord,
) {
  final indxRec = readRecord(indxIndex);
  if (_ascii(indxRec, 0, 4) != 'INDX') {
    throw const BookContentException('Invalid INDX record');
  }
  final headerLen = _u32(indxRec, 4);
  final numRecords = _u32(indxRec, 24);
  final encodingCode = _u32(indxRec, 28);
  final numCncx = _u32(indxRec, 52);
  final encodingName = _mobiEncodingMap[encodingCode] ?? 'utf-8';

  final tagxBuf = indxRec.sublist(headerLen);
  if (_ascii(tagxBuf, 0, 4) != 'TAGX') {
    throw const BookContentException('Invalid TAGX section');
  }
  final tagxLen = _u32(tagxBuf, 4);
  final numControlBytes = _u32(tagxBuf, 8);
  final numTags = (tagxLen - 12) ~/ 4;
  final tagTable = List<(int tag, int numValues, int mask, int end)>.generate(
    numTags,
    (i) {
      final base = 12 + i * 4;
      return (tagxBuf[base], tagxBuf[base + 1], tagxBuf[base + 2], tagxBuf[base + 3]);
    },
  );

  final cncx = <int, String>{};
  var cncxRecordOffset = 0;
  for (var i = 0; i < numCncx; i++) {
    final rec = readRecord(indxIndex + numRecords + i + 1);
    var pos = 0;
    while (pos < rec.length) {
      final idx = pos;
      final (len, varLenBytes) = _getVarLen(rec, pos);
      pos += varLenBytes;
      if (pos + len > rec.length) break;
      cncx[cncxRecordOffset + idx] =
          decodeBytesWithEncoding(rec.sublist(pos, pos + len), encodingName);
      pos += len;
    }
    cncxRecordOffset += 0x10000;
  }

  final table = <_IndexRow>[];
  for (var i = 0; i < numRecords; i++) {
    final rec = readRecord(indxIndex + 1 + i);
    if (_ascii(rec, 0, 4) != 'INDX') {
      throw const BookContentException('Invalid child INDX record');
    }
    final idxt = _u32(rec, 20);
    final entryCount = _u32(rec, 24);
    for (var j = 0; j < entryCount; j++) {
      final offset = _u16(rec, idxt + 4 + 2 * j);
      if (offset >= rec.length) continue;
      final nameLen = _u8(rec, offset);
      final nameEnd = math.min(offset + 1 + nameLen, rec.length);
      final name = _ascii(rec, offset + 1, nameEnd - (offset + 1));

      final startPos = offset + 1 + nameLen;
      var controlByteIndex = 0;
      var pos = startPos + numControlBytes;
      final tagSpecs = <(int tag, int? valueCount, int? valueBytes, int numValues)>[];

      for (final (tag, numValues, mask, end) in tagTable) {
        if ((end & 1) != 0) {
          controlByteIndex++;
          continue;
        }
        final value = _u8(rec, startPos + controlByteIndex) & mask;
        if (value == mask) {
          if (_countBitsSet(mask) > 1) {
            final (byteCount, lenBytes) = _getVarLen(rec, pos);
            tagSpecs.add((tag, null, byteCount, numValues));
            pos += lenBytes;
          } else {
            tagSpecs.add((tag, 1, null, numValues));
          }
        } else {
          final shifted = value >> _countUnsetEnd(mask);
          tagSpecs.add((tag, shifted, null, numValues));
        }
      }

      final tagMap = <int, List<int>>{};
      for (final (tag, valueCount, valueBytes, numValues) in tagSpecs) {
        final values = <int>[];
        if (valueCount != null) {
          for (var k = 0; k < valueCount * numValues; k++) {
            if (pos >= rec.length) break;
            final (val, lenBytes) = _getVarLen(rec, pos);
            values.add(val);
            pos += lenBytes;
          }
        } else if (valueBytes != null) {
          var consumed = 0;
          while (consumed < valueBytes && pos < rec.length) {
            final (val, lenBytes) = _getVarLen(rec, pos);
            values.add(val);
            pos += lenBytes;
            consumed += lenBytes;
          }
        }
        tagMap[tag] = values;
      }

      table.add(_IndexRow(name, tagMap));
    }
  }

  return _IndexData(table, cncx);
}

final class _NcxEntry {
  _NcxEntry({
    required this.index,
    required this.label,
    this.offset,
    this.size,
    this.headingLevel,
    this.pos,
    this.parent,
    this.firstChild,
    this.lastChild,
  });

  final int index;
  final String label;
  final int? offset;
  final int? size;
  final int? headingLevel;
  final List<int>? pos;
  final int? parent;
  final int? firstChild;
  final int? lastChild;
  List<_NcxEntry> children = const [];
}

List<_NcxEntry> _getNcx(
  int indxIndex,
  Uint8List Function(int index) readRecord,
) {
  final data = _getIndexData(indxIndex, readRecord);
  final items = <_NcxEntry>[];
  for (var i = 0; i < data.table.length; i++) {
    final map = data.table[i].tagMap;
    final labelOffset = map[3]?.isNotEmpty == true ? map[3]!.first : null;
    items.add(
      _NcxEntry(
        index: i,
        offset: map[1]?.isNotEmpty == true ? map[1]!.first : null,
        size: map[2]?.isNotEmpty == true ? map[2]!.first : null,
        label: labelOffset != null ? (data.cncx[labelOffset] ?? '') : '',
        headingLevel: map[4]?.isNotEmpty == true ? map[4]!.first : null,
        pos: map[6],
        parent: map[21]?.isNotEmpty == true ? map[21]!.first : null,
        firstChild: map[22]?.isNotEmpty == true ? map[22]!.first : null,
        lastChild: map[23]?.isNotEmpty == true ? map[23]!.first : null,
      ),
    );
  }

  final visited = <int>{};
  _NcxEntry buildTree(_NcxEntry item) {
    if (!visited.add(item.index)) return item;
    if (item.firstChild != null) {
      item.children = items
          .where((x) => x.parent == item.index && !visited.contains(x.index))
          .map(buildTree)
          .toList();
    }
    return item;
  }

  final roots = items.any((i) => i.headingLevel == 0)
      ? items.where((i) => i.headingLevel == 0).toList()
      : items.where((i) => i.parent == null).toList();
  return roots.map(buildTree).toList();
}

// =============================================================================
// Internal Format Implementations (MOBI6 vs KF8/AZW3)
// =============================================================================

abstract interface class _MobiImpl {
  List<SpineSectionInfo> get spine;
  List<TocItem> get toc;
  Future<void> init();
  RawChapterSection readSection(int spineIndex);
  int? resolveHref(String href);
}

final class _Mobi6Section {
  const _Mobi6Section({
    required this.start,
    required this.end,
  });

  final int start;
  final int end;
}

class _Mobi6Impl implements _MobiImpl {
  _Mobi6Impl(this._container);

  final _MobiContainer _container;
  final List<_Mobi6Section> _sections = [];
  final List<(int start, int end)> _recordRanges = [];
  final List<int> _fileposList = [];

  @override
  final List<SpineSectionInfo> spine = [];

  @override
  List<TocItem> toc = const [];

  @override
  Future<void> init() async {
    final numRecords = _container.headers.palmdoc.numTextRecords;
    final breakOffsets = <int>[0];
    final fileposSet = <int>{};
    var totalBytes = 0;

    // Scan text records one at a time without retaining the full book in RAM.
    const overlapSize = 128;
    var tailBytes = Uint8List(0);
    var tailStartGlobal = 0;

    for (var i = 0; i < numRecords; i++) {
      final chunk = _container.readTextRecord(i);
      final recStart = totalBytes;
      final recEnd = recStart + chunk.length;
      _recordRanges.add((recStart, recEnd));
      totalBytes = recEnd;

      final combined = BytesBuilder(copy: false)
        ..add(tailBytes)
        ..add(chunk);
      final combinedBytes = combined.takeBytes();
      final latin1 = String.fromCharCodes(combinedBytes);

      for (final m in _mbpPagebreakRegex.allMatches(latin1)) {
        final globalIdx = tailStartGlobal + m.start;
        if (globalIdx >= recStart && globalIdx > breakOffsets.last) {
          breakOffsets.add(globalIdx);
        } else if (globalIdx < recStart &&
            !breakOffsets.contains(globalIdx) &&
            globalIdx > 0) {
          breakOffsets.add(globalIdx);
        }
      }
      for (final m in _fileposRegex.allMatches(latin1)) {
        final parsed = int.tryParse(m.group(1)!);
        if (parsed != null) fileposSet.add(parsed);
      }

      if (combinedBytes.length > overlapSize) {
        tailStartGlobal = totalBytes - overlapSize;
        tailBytes = combinedBytes.sublist(combinedBytes.length - overlapSize);
      } else {
        tailBytes = combinedBytes;
      }
    }

    breakOffsets.sort();
    for (var i = 0; i < breakOffsets.length; i++) {
      final start = breakOffsets[i];
      final end = (i + 1 < breakOffsets.length) ? breakOffsets[i + 1] : totalBytes;
      if (end >= start) {
        _sections.add(_Mobi6Section(start: start, end: end));
      }
    }
    if (_sections.isEmpty) {
      _sections.add(const _Mobi6Section(start: 0, end: 0));
    }

    _fileposList
      ..addAll(fileposSet)
      ..sort();

    for (var i = 0; i < _sections.length; i++) {
      final sec = _sections[i];
      spine.add(
        SpineSectionInfo(
          index: i,
          href: 'section:$i',
          title: 'Section ${i + 1}',
          cfi: EpubCfiBuilder.fromSpineIndex(i),
          size: sec.end - sec.start,
        ),
      );
    }

    _buildToc();
    _applyTocTitlesToSpine();
  }

  void _buildToc() {
    // 1. Try guide TOC reference matching `mobi.js`.
    try {
      final firstMarkup = readSection(0).markup;
      if (firstMarkup.isNotEmpty) {
        final doc = XmlDoc.parseXhtmlOrHtml(firstMarkup, preferHtml: true);
        String? tocFilepos;
        for (final ref
            in doc.documentElement.descendantsByName('reference', caseInsensitive: true)) {
          final types = (ref.getAttribute('type') ?? '').split(RegExp(r'\s+'));
          if (types.contains('toc')) {
            tocFilepos = ref.getAttribute('filepos');
            break;
          }
        }
        if (tocFilepos != null) {
          final secIdx = resolveHref('filepos:$tocFilepos');
          if (secIdx != null) {
            final tocDoc = XmlDoc.parseXhtmlOrHtml(
              readSection(secIdx).markup,
              preferHtml: true,
            );
            final parsed = _extractHtmlFileposToc(tocDoc);
            if (parsed.isNotEmpty) {
              toc = parsed;
              return;
            }
          }
        }
      }
    } catch (_) {
      // Fall through to NCX if guide/HTML TOC fails.
    }

    // 2. Fallback to INDX/NCX if present.
    final ncx = _container.readNcx();
    if (ncx != null && ncx.isNotEmpty) {
      var counter = 0;
      TocItem mapNcx(_NcxEntry entry, int level) {
        final href = entry.offset != null
            ? 'filepos:${entry.offset}'
            : (entry.pos != null && entry.pos!.isNotEmpty
                ? 'filepos:${entry.pos!.first}'
                : '');
        return TocItem(
          id: (counter++).toString(),
          href: href,
          label: unescapeEntities(entry.label).trim(),
          level: level,
          startPage: 0,
          startPercentage: 0,
          subitems: entry.children.map((c) => mapNcx(c, level + 1)).toList(),
        );
      }

      toc = ncx.map((e) => mapNcx(e, 0)).toList();
    }
  }

  List<TocItem> _extractHtmlFileposToc(XmlDoc doc) {
    final anchors = doc.documentElement
        .descendantsByName('a', caseInsensitive: true)
        .where((a) => a.getAttribute('filepos') != null)
        .toList();
    if (anchors.isEmpty) return const [];

    double indentOf(XmlEl el) {
      var x = 0.0;
      var cursor = el.parentNode;
      while (cursor != null) {
        final tag = cursor.localName.toLowerCase();
        if (tag == 'p') {
          x += 1.5;
        } else if (tag == 'blockquote') {
          x += 2.0;
        }
        cursor = cursor.parentNode;
      }
      return x;
    }

    final roots = <_MutableTocItem>[];
    _MutableTocItem? lastItem;
    var lastLevel = 0;
    var lastIndent = 0.0;
    final lastLevelOfIndent = <double, int>{};
    final lastParentOfLevel = <int, _MutableTocItem>{};
    var idCounter = 0;

    for (final a in anchors) {
      final fp = a.getAttribute('filepos')!;
      final label = normalizeWhitespace(a.textContent);
      final indent = indentOf(a);
      final int level;
      if (indent > lastIndent) {
        level = lastLevel + 1;
      } else if (indent == lastIndent) {
        level = lastLevel;
      } else {
        level = lastLevelOfIndent[indent] ?? math.max(0, lastLevel - 1);
      }

      final node = _MutableTocItem(
        id: (idCounter++).toString(),
        href: 'filepos:$fp',
        label: label,
        level: level,
      );

      if (level > lastLevel) {
        if (lastItem != null) {
          lastItem.subitems.add(node);
          lastParentOfLevel[level] = lastItem;
        } else {
          roots.add(node);
        }
      } else {
        final parent = lastParentOfLevel[level];
        if (parent != null) {
          parent.subitems.add(node);
        } else {
          roots.add(node);
        }
      }
      lastItem = node;
      lastLevel = level;
      lastIndent = indent;
      lastLevelOfIndent[indent] = level;
    }

    return roots.map((r) => r.freeze()).toList();
  }

  void _applyTocTitlesToSpine() {
    void visit(List<TocItem> items) {
      for (final item in items) {
        final idx = resolveHref(item.href);
        if (idx != null &&
            idx >= 0 &&
            idx < spine.length &&
            item.label.trim().isNotEmpty &&
            spine[idx].title.startsWith('Section ')) {
          final existing = spine[idx];
          spine[idx] = SpineSectionInfo(
            index: existing.index,
            href: existing.href,
            title: item.label.trim(),
            linear: existing.linear,
            cfi: existing.cfi,
            size: existing.size,
          );
        }
        visit(item.subitems);
      }
    }

    visit(toc);
  }

  Uint8List _readRawSlice(int start, int end) {
    if (end <= start) return Uint8List(0);
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < _recordRanges.length; i++) {
      final (recStart, recEnd) = _recordRanges[i];
      if (recEnd <= start) continue;
      if (recStart >= end) break;
      final data = _container.readTextRecord(i);
      final localStart = math.max(0, start - recStart);
      final localEnd = math.min(data.length, end - recStart);
      if (localEnd > localStart) {
        out.add(data.sublist(localStart, localEnd));
      }
    }
    return out.takeBytes();
  }

  @override
  RawChapterSection readSection(int spineIndex) {
    final sec = _sections[spineIndex];
    final info = spine[spineIndex];
    final raw = _readRawSlice(sec.start, sec.end);

    final anchors = _fileposList
        .where((fp) => fp >= sec.start && fp < sec.end)
        .toList();
    Uint8List withAnchors = raw;
    if (anchors.isNotEmpty) {
      final builder = BytesBuilder(copy: false);
      final firstOff = anchors.first - sec.start;
      builder.add(raw.sublist(0, math.min(firstOff, raw.length)));
      for (var i = 0; i < anchors.length; i++) {
        final fp = anchors[i];
        final offset = math.min(fp - sec.start, raw.length);
        final nextOffset = (i + 1 < anchors.length)
            ? math.min(anchors[i + 1] - sec.start, raw.length)
            : raw.length;
        builder.add(_container.encodeAscii('<a id="filepos$fp"></a>'));
        if (nextOffset > offset) {
          builder.add(raw.sublist(offset, nextOffset));
        }
      }
      withAnchors = builder.takeBytes();
    }

    final decoded = _container.decode(withAnchors).replaceAll(_mbpPagebreakRegex, '');
    return RawChapterSection(
      spineIndex: spineIndex,
      href: info.href,
      title: info.title,
      markup: decoded,
      preferHtml: true,
      linear: info.linear,
      cfi: info.cfi,
      byteSize: withAnchors.length,
    );
  }

  @override
  int? resolveHref(String href) {
    if (href.startsWith('section:')) {
      final idx = int.tryParse(href.substring('section:'.length));
      if (idx != null && idx >= 0 && idx < spine.length) return idx;
      return null;
    }
    final match = RegExp(r'filepos:(\d+)').firstMatch(href);
    if (match == null) return null;
    final pos = int.tryParse(match.group(1)!);
    if (pos == null) return null;
    for (var i = 0; i < _sections.length; i++) {
      if (_sections[i].end > pos) return i;
    }
    return _sections.isEmpty ? null : _sections.length - 1;
  }
}

final class _SkelEntry {
  const _SkelEntry({
    required this.index,
    required this.name,
    required this.numFrag,
    required this.offset,
    required this.length,
  });

  final int index;
  final String name;
  final int numFrag;
  final int offset;
  final int length;
}

final class _FragEntry {
  const _FragEntry({
    required this.insertOffset,
    required this.index,
    required this.offset,
    required this.length,
    this.selector,
  });

  final int insertOffset;
  final String? selector;
  final int index;
  final int offset;
  final int length;
}

final class _Kf8Section {
  const _Kf8Section({
    required this.skel,
    required this.frags,
    required this.length,
  });

  final _SkelEntry skel;
  final List<_FragEntry> frags;
  final int length;
}

class _Kf8Impl implements _MobiImpl {
  _Kf8Impl(this._container);

  final _MobiContainer _container;
  final List<_Kf8Section> _sections = [];
  final List<(int start, int end)> _knownRecordRanges = [];
  final Map<int, Map<int, String?>> _fragmentSelectors = {};

  @override
  final List<SpineSectionInfo> spine = [];

  @override
  List<TocItem> toc = const [];

  @override
  Future<void> init() async {
    final kf8 = _container.headers.kf8;
    if (kf8 == null) {
      throw const BookContentException('Missing KF8 header');
    }

    final skelData = _getIndexData(kf8.skel, _container.readRecord);
    final skelTable = <_SkelEntry>[];
    for (var i = 0; i < skelData.table.length; i++) {
      final row = skelData.table[i];
      skelTable.add(
        _SkelEntry(
          index: i,
          name: row.name,
          numFrag: row.tagMap[1]?[0] ?? 0,
          offset: row.tagMap[6]?[0] ?? 0,
          length: row.tagMap[6]?[1] ?? 0,
        ),
      );
    }

    final fragData = _getIndexData(kf8.frag, _container.readRecord);
    final fragTable = <_FragEntry>[];
    for (final row in fragData.table) {
      final selectorIdx = row.tagMap[2]?[0];
      fragTable.add(
        _FragEntry(
          insertOffset: int.tryParse(row.name) ?? 0,
          selector: selectorIdx != null ? fragData.cncx[selectorIdx] : null,
          index: row.tagMap[4]?[0] ?? 0,
          offset: row.tagMap[6]?[0] ?? 0,
          length: row.tagMap[6]?[1] ?? 0,
        ),
      );
    }

    var fragStart = 0;
    for (final skel in skelTable) {
      final fragEnd = math.min(fragStart + skel.numFrag, fragTable.length);
      final frags = fragTable.sublist(fragStart, fragEnd);
      fragStart = fragEnd;
      var totalLen = skel.length;
      for (final f in frags) {
        totalLen += f.length;
      }
      _sections.add(_Kf8Section(skel: skel, frags: frags, length: totalLen));
    }

    // Build NCX TOC.
    final ncx = _container.readNcx();
    if (ncx != null && ncx.isNotEmpty) {
      var counter = 0;
      TocItem mapNcx(_NcxEntry entry, int level) {
        final pos = entry.pos ?? const [0, 0];
        final fid = pos.isNotEmpty ? pos[0] : 0;
        final off = pos.length > 1 ? pos[1] : 0;
        final href = _makePosUri(fid, off);
        return TocItem(
          id: (counter++).toString(),
          href: href,
          label: unescapeEntities(entry.label).trim(),
          level: level,
          startPage: 0,
          startPercentage: 0,
          subitems: entry.children.map((c) => mapNcx(c, level + 1)).toList(),
        );
      }

      toc = ncx.map((e) => mapNcx(e, 0)).toList();
    }

    final titleBySpine = <int, String>{};
    void indexTitles(List<TocItem> items) {
      for (final item in items) {
        final idx = resolveHref(item.href);
        if (idx != null &&
            item.label.trim().isNotEmpty &&
            !titleBySpine.containsKey(idx)) {
          titleBySpine[idx] = item.label.trim();
        }
        indexTitles(item.subitems);
      }
    }

    indexTitles(toc);

    for (var i = 0; i < _sections.length; i++) {
      final sec = _sections[i];
      spine.add(
        SpineSectionInfo(
          index: i,
          href: 'kf8:$i',
          title: titleBySpine[i] ?? (sec.skel.name.isNotEmpty ? sec.skel.name : 'Section ${i + 1}'),
          linear: sec.frags.isNotEmpty,
          cfi: EpubCfiBuilder.fromSpineIndex(i),
          size: sec.length,
        ),
      );
    }
  }

  /// Lazily decompresses only the text records intersecting `[start, end)`
  /// while remembering record byte boundaries so previous chapters are not
  /// retained in RAM.
  Uint8List _loadRaw(int start, int end) {
    if (end <= start) return Uint8List(0);
    final numRecords = _container.headers.palmdoc.numTextRecords;
    final out = BytesBuilder(copy: false);

    // Ensure record ranges cover up to `end`.
    var cursor = _knownRecordRanges.isEmpty ? 0 : _knownRecordRanges.last.$2;
    while (cursor < end && _knownRecordRanges.length < numRecords) {
      final recIndex = _knownRecordRanges.length;
      final data = _container.readTextRecord(recIndex);
      final recStart = cursor;
      final recEnd = cursor + data.length;
      _knownRecordRanges.add((recStart, recEnd));
      cursor = recEnd;

      final localStart = math.max(0, start - recStart);
      final localEnd = math.min(data.length, end - recStart);
      if (localEnd > localStart) {
        out.add(data.sublist(localStart, localEnd));
      }
    }

    // If part of `[start, end)` sits in already-indexed earlier records, read
    // just those records on demand.
    if (_knownRecordRanges.isNotEmpty && start < _knownRecordRanges.last.$2) {
      final firstSlice = out.takeBytes();
      final merged = BytesBuilder(copy: false);
      final firstNewStart = firstSlice.isEmpty ? end : end - firstSlice.length;
      for (var i = 0; i < _knownRecordRanges.length; i++) {
        final (recStart, recEnd) = _knownRecordRanges[i];
        if (recEnd <= start) continue;
        if (recStart >= firstNewStart) break;
        final data = _container.readTextRecord(i);
        final localStart = math.max(0, start - recStart);
        final localEnd = math.min(data.length, firstNewStart - recStart);
        if (localEnd > localStart) {
          merged.add(data.sublist(localStart, localEnd));
        }
      }
      if (firstSlice.isNotEmpty) {
        merged.add(firstSlice);
      }
      return merged.takeBytes();
    }

    return out.takeBytes();
  }

  @override
  RawChapterSection readSection(int spineIndex) {
    final sec = _sections[spineIndex];
    final info = spine[spineIndex];
    if (sec.length <= 0) {
      return RawChapterSection(
        spineIndex: spineIndex,
        href: info.href,
        title: info.title,
        markup: '',
        linear: info.linear,
        cfi: info.cfi,
      );
    }

    final raw = _loadRaw(sec.skel.offset, sec.skel.offset + sec.length);
    var skeleton = raw.sublist(0, math.min(sec.skel.length, raw.length));

    for (final frag in sec.frags) {
      final insertOff = (frag.insertOffset - sec.skel.offset).clamp(0, skeleton.length);
      final fragStart = (sec.skel.length + frag.offset).clamp(0, raw.length);
      final fragEnd = (fragStart + frag.length).clamp(fragStart, raw.length);
      final fragRaw = raw.sublist(fragStart, fragEnd);

      final builder = BytesBuilder(copy: false)
        ..add(skeleton.sublist(0, insertOff))
        ..add(fragRaw)
        ..add(skeleton.sublist(insertOff));
      skeleton = builder.takeBytes();

      final fragStr = _container.decode(fragRaw);
      final selMatch = _fragmentSelectorRegex.firstMatch(fragStr);
      if (selMatch != null) {
        _fragmentSelectors.putIfAbsent(frag.index, () => {})[0] =
            '[${selMatch.group(1)}="${selMatch.group(2)}"]';
      }
    }

    final markup = _container.decode(skeleton);
    return RawChapterSection(
      spineIndex: spineIndex,
      href: info.href,
      title: info.title,
      markup: markup,
      preferHtml: false,
      linear: info.linear,
      cfi: info.cfi,
      byteSize: skeleton.length,
    );
  }

  @override
  int? resolveHref(String href) {
    if (href.startsWith('kf8:')) {
      final idx = int.tryParse(href.substring('kf8:'.length));
      if (idx != null && idx >= 0 && idx < spine.length) return idx;
      return null;
    }
    final match = _kindlePosRegex.firstMatch(href);
    if (match == null) return null;
    final fid = int.tryParse(match.group(1)!, radix: 32);
    if (fid == null) return null;
    for (var i = 0; i < _sections.length; i++) {
      if (_sections[i].frags.any((f) => f.index == fid)) return i;
    }
    return null;
  }

  String _makePosUri(int fid, int off) {
    final fidStr = fid.toRadixString(32).toUpperCase().padLeft(4, '0');
    final offStr = off.toRadixString(32).toUpperCase().padLeft(10, '0');
    return 'kindle:pos:fid:$fidStr:off:$offStr';
  }
}

class _MutableTocItem {
  _MutableTocItem({
    required this.id,
    required this.href,
    required this.label,
    required this.level,
  });

  final String id;
  final String href;
  final String label;
  final int level;
  final List<_MutableTocItem> subitems = [];

  TocItem freeze() => TocItem(
        id: id,
        href: href,
        label: label,
        level: level,
        startPage: 0,
        startPercentage: 0,
        subitems: subitems.map((s) => s.freeze()).toList(),
      );
}
