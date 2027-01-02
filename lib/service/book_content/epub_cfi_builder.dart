import 'package:anx_reader/service/book_content/xml_dom.dart';

/// Filter action mirroring DOM `NodeFilter` constants used by `epubcfi.js`.
enum CfiFilterAction {
  accept,
  reject,
  skip,
}

typedef CfiNodeFilter = CfiFilterAction Function(XmlEl element);

/// Sentinel markers inserted by [EpubCfiBuilder.indexChildNodes], matching
/// `assets/foliate-js/src/epubcfi.js`.
enum CfiVirtualPosition {
  before,
  first,
  last,
  after,
}

final class CfiPart {
  CfiPart({
    required this.index,
    this.id,
    this.offset,
    this.temporal,
    this.spatial,
    this.text,
    this.side,
  });

  final int index;
  String? id;
  int? offset;
  double? temporal;
  List<double>? spatial;
  List<String>? text;
  String? side;

  CfiPart copyWith({
    int? index,
    String? id,
    bool clearId = false,
    int? offset,
    double? temporal,
    List<double>? spatial,
    List<String>? text,
    String? side,
  }) {
    return CfiPart(
      index: index ?? this.index,
      id: clearId ? null : (id ?? this.id),
      offset: offset ?? this.offset,
      temporal: temporal ?? this.temporal,
      spatial: spatial ?? this.spatial,
      text: text ?? this.text,
      side: side ?? this.side,
    );
  }

  @override
  String toString() => EpubCfiBuilder._partToString(this);
}

final class ParsedCfi {
  const ParsedCfi.path(this.segments)
      : parent = null,
        start = null,
        end = null;

  const ParsedCfi.range({
    required List<List<CfiPart>> this.parent,
    required List<List<CfiPart>> this.start,
    required List<List<CfiPart>> this.end,
  }) : segments = null;

  final List<List<CfiPart>>? segments;
  final List<List<CfiPart>>? parent;
  final List<List<CfiPart>>? start;
  final List<List<CfiPart>>? end;

  bool get isRange => parent != null;
}

final class CfiEndpoint {
  const CfiEndpoint({
    required this.node,
    this.offset,
  });

  final XmlNode node;
  final int? offset;
}

final class ResolvedCfiNode {
  const ResolvedCfiNode({
    required this.node,
    this.offset,
    this.before = false,
    this.after = false,
  });

  final XmlNode? node;
  final int? offset;
  final bool before;
  final bool after;
}

final class _IndexedParent {
  const _IndexedParent({
    required this.nodeToIndex,
    required this.textPrefixLen,
  });

  final Map<XmlNode, int> nodeToIndex;
  final Map<XmlNode, int> textPrefixLen;
}

/// Per-document identity cache that turns repeated [EpubCfiBuilder.nodeToParts]
/// / [EpubCfiBuilder.buildRangeFromNodes] calls from O(N^2) into O(1) per node.
/// Critical for giant single-chapter EPUBs (e.g. 4.6 MB / 45,000 sentences).
final class CfiIndexCache {
  final Map<XmlEl, _IndexedParent> _parents =
      Map<XmlEl, _IndexedParent>.identity();

  _IndexedParent _get(XmlEl parent, {CfiNodeFilter? filter}) {
    return _parents.putIfAbsent(parent, () {
      final indexed = EpubCfiBuilder.indexChildNodes(parent, filter: filter);
      final nodeToIndex = Map<XmlNode, int>.identity();
      final textPrefixLen = Map<XmlNode, int>.identity();
      for (var i = 0; i < indexed.length; i++) {
        final entry = indexed[i];
        if (entry is XmlNode) {
          nodeToIndex[entry] = i;
        } else if (entry is List<XmlNode>) {
          var sum = 0;
          for (final piece in entry) {
            nodeToIndex[piece] = i;
            textPrefixLen[piece] = sum;
            sum += piece.textContent.length;
          }
        }
      }
      return _IndexedParent(
        nodeToIndex: nodeToIndex,
        textPrefixLen: textPrefixLen,
      );
    });
  }
}

/// Pure-Dart port of `assets/foliate-js/src/epubcfi.js` for consistent spine
/// steps, DOM path construction, range CFIs, parsing, collapsing, and ordering.
class EpubCfiBuilder {
  const EpubCfiBuilder._();

  static final RegExp _cfiRegex = RegExp(r'^epubcfi\((.*)\)$');
  static final RegExp _digitRegex = RegExp(r'\d');
  static final RegExp _escapeRegex = RegExp(r'[\^\[\](),;=]');

  static bool isCfi(String value) => _cfiRegex.hasMatch(value);

  static String escapeCfi(String value) =>
      value.replaceAllMapped(_escapeRegex, (m) => '^${m.group(0)}');

  static String _wrap(String value) =>
      isCfi(value) ? value : 'epubcfi($value)';

  static String _unwrap(String value) =>
      _cfiRegex.firstMatch(value)?.group(1) ?? value;

  /// Generates a standard fake spine CFI matching `CFI.fake.fromIndex(index)`.
  static String fromSpineIndex(int spineIndex) =>
      _wrap('/6/${(spineIndex + 1) * 2}');

  /// Converts a parsed spine CFI back to a zero-based spine index.
  static int? toSpineIndex(ParsedCfi parsed) {
    final segments = parsed.parent ?? parsed.segments;
    if (segments == null || segments.isEmpty || segments.first.isEmpty) {
      return null;
    }
    final step = segments.first.last.index;
    if (step.isOdd) return null;
    return step ~/ 2 - 1;
  }

  /// Joins one or more CFI expressions with step indirection (`!`).
  static String joinIndir(List<String> parts) =>
      _wrap(parts.map(_unwrap).join('!'));

  static ParsedCfi parse(String cfi) {
    final tokens = _tokenize(_unwrap(cfi));
    final commaIndices = <int>[];
    for (var i = 0; i < tokens.length; i++) {
      if (tokens[i].$1 == ',') commaIndices.add(i);
    }
    if (commaIndices.isEmpty) {
      return ParsedCfi.path(_parseIndir(tokens));
    }
    final split = _splitAt(tokens, commaIndices);
    return ParsedCfi.range(
      parent: _parseIndir(split[0]),
      start: _parseIndir(split[1]),
      end: _parseIndir(split[2]),
    );
  }

  static String serialize(ParsedCfi parsed) => _wrap(_toInnerString(parsed));

  static String collapse(String cfi, {bool toEnd = false}) =>
      serialize(ParsedCfi.path(_collapseSegments(parse(cfi), toEnd: toEnd)));

  static int compare(String a, String b) =>
      _compareParsed(parse(a), parse(b));

  /// Mirrors `indexChildNodes` from `epubcfi.js`.
  ///
  /// Returned list elements are:
  /// - [CfiVirtualPosition.before] at index `0`
  /// - [CfiVirtualPosition.first] / [CfiVirtualPosition.last] for virtual text
  ///   slots before/after bounding elements
  /// - [XmlEl] at even indices
  /// - `List<XmlNode>` (merged contiguous text/CDATA chunk) or `null` (empty
  ///   slot between adjacent elements) at odd indices
  /// - [CfiVirtualPosition.after] at final index `n + 2`
  static List<Object?> indexChildNodes(
    XmlEl node, {
    CfiNodeFilter? filter,
  }) {
    final filtered = _getChildNodes(node, filter);
    final nodes = <Object?>[];

    for (final child in filtered) {
      if (nodes.isEmpty) {
        nodes.add(child);
      } else if (_isTextNode(child)) {
        final last = nodes.last;
        if (last is List<XmlNode>) {
          last.add(child);
        } else if (last is XmlNode && _isTextNode(last)) {
          nodes[nodes.length - 1] = <XmlNode>[last, child];
        } else {
          nodes.add(child);
        }
      } else {
        final last = nodes.last;
        if (last is XmlEl) {
          nodes.add(null);
          nodes.add(child);
        } else {
          nodes.add(child);
        }
      }
    }

    if (nodes.isNotEmpty && nodes.first is XmlEl) {
      nodes.insert(0, CfiVirtualPosition.first);
    }
    if (nodes.isNotEmpty && nodes.last is XmlEl) {
      nodes.add(CfiVirtualPosition.last);
    }

    nodes.insert(0, CfiVirtualPosition.before);
    nodes.add(CfiVirtualPosition.after);
    return nodes;
  }

  /// Computes local CFI step parts from [root] down to [node].
  static List<CfiPart> nodeToParts(
    XmlNode node, {
    int? offset,
    XmlEl? root,
    CfiNodeFilter? filter,
    CfiIndexCache? indexCache,
  }) {
    final parent = node.parentNode;
    if (parent == null) return const [];

    final effectiveRoot = root ?? _findRoot(parent);
    final int index;
    var adjustedOffset = offset;
    if (indexCache != null) {
      final cached = indexCache._get(parent, filter: filter);
      index = cached.nodeToIndex[node] ?? -1;
      if (index >= 0 && offset != null) {
        final prefix = cached.textPrefixLen[node];
        if (prefix != null) {
          adjustedOffset = prefix + offset;
        }
      }
    } else {
      final indexed = indexChildNodes(parent, filter: filter);
      index = indexed.indexWhere((entry) {
        if (entry is List<XmlNode>) {
          return entry.any((n) => identical(n, node));
        }
        return identical(entry, node);
      });

      if (index >= 0) {
        final chunk = indexed[index];
        if (chunk is List<XmlNode> && offset != null) {
          var sum = 0;
          for (final piece in chunk) {
            if (identical(piece, node)) {
              sum += offset;
              break;
            }
            sum += piece.textContent.length;
          }
          adjustedOffset = sum;
        }
      }
    }

    final id = node is XmlEl ? node.id : null;
    final part = CfiPart(index: index, id: id, offset: adjustedOffset);
    final chain = identical(parent, effectiveRoot)
        ? <CfiPart>[part]
        : [
            ...nodeToParts(
              parent,
              root: effectiveRoot,
              filter: filter,
              indexCache: indexCache,
            ),
            part,
          ];
    return chain.where((p) => p.index != -1).toList();
  }

  /// Builds a point CFI for a single element/text node, optionally prefixed
  /// with a spine step indirection (e.g. `epubcfi(/6/4!/4/2/1:0)`).
  static String buildFromNode(
    XmlNode node, {
    int? offset,
    String? spineCfi,
    int? spineIndex,
    XmlEl? root,
    CfiNodeFilter? filter,
  }) {
    final parts =
        nodeToParts(node, offset: offset, root: root, filter: filter);
    final local = serialize(ParsedCfi.path([parts]));
    if (spineCfi != null && spineCfi.isNotEmpty) {
      return joinIndir([spineCfi, local]);
    }
    if (spineIndex != null) {
      return joinIndir([fromSpineIndex(spineIndex), local]);
    }
    return local;
  }

  /// Builds a range CFI between two endpoints in the same document, mirroring
  /// `buildRange` in `assets/foliate-js/src/epubcfi.js`.
  static String buildRangeFromNodes(
    CfiEndpoint start,
    CfiEndpoint end, {
    String? spineCfi,
    int? spineIndex,
    XmlEl? root,
    CfiNodeFilter? filter,
    CfiIndexCache? indexCache,
  }) {
    final startParts = nodeToParts(
      start.node,
      offset: start.offset,
      root: root,
      filter: filter,
      indexCache: indexCache,
    );
    if (identical(start.node, end.node) && start.offset == end.offset) {
      final local = serialize(ParsedCfi.path([startParts]));
      if (spineCfi != null && spineCfi.isNotEmpty) {
        return joinIndir([spineCfi, local]);
      }
      if (spineIndex != null) {
        return joinIndir([fromSpineIndex(spineIndex), local]);
      }
      return local;
    }
    final endParts = nodeToParts(
      end.node,
      offset: end.offset,
      root: root,
      filter: filter,
      indexCache: indexCache,
    );
    final rangeCfi = buildRange(
      serialize(ParsedCfi.path([startParts])),
      serialize(ParsedCfi.path([endParts])),
    );
    if (spineCfi != null && spineCfi.isNotEmpty) {
      return joinIndir([spineCfi, rangeCfi]);
    }
    if (spineIndex != null) {
      return joinIndir([fromSpineIndex(spineIndex), rangeCfi]);
    }
    return rangeCfi;
  }

  /// Builds a range CFI from two existing CFI strings, mirroring `buildRange`.
  static String buildRange(String fromCfi, String toCfi) {
    final from = _collapseSegments(parse(fromCfi));
    final to = _collapseSegments(parse(toCfi), toEnd: true);
    final localFrom = from.last;
    final localTo = to.last;
    final localParent = <CfiPart>[];
    final localStart = <CfiPart>[];
    final localEnd = <CfiPart>[];

    var pushToParent = true;
    final len = localFrom.length > localTo.length
        ? localFrom.length
        : localTo.length;
    for (var i = 0; i < len; i++) {
      final a = i < localFrom.length ? localFrom[i] : null;
      final b = i < localTo.length ? localTo[i] : null;
      pushToParent = pushToParent &&
          a != null &&
          b != null &&
          a.index == b.index &&
          (a.offset == null || a.offset == 0) &&
          (b.offset == null || b.offset == 0);
      if (pushToParent) {
        localParent.add(a);
      } else {
        if (a != null) localStart.add(a);
        if (b != null) localEnd.add(b);
      }
    }

    final parent = [
      ...from.sublist(0, from.length - 1),
      localParent,
    ];
    return serialize(
      ParsedCfi.range(
        parent: parent,
        start: [localStart],
        end: [localEnd],
      ),
    );
  }

  /// Mirrors `CFI.fromElements(elements)` for OPF `<spine><itemref/></spine>`.
  static List<String> fromElements(List<XmlEl> elements, {XmlEl? root}) {
    if (elements.isEmpty) return const [];
    final parent = elements.first.parentNode;
    if (parent == null) return const [];
    final parentParts = nodeToParts(parent, root: root);
    final indexed = indexChildNodes(parent);
    final results = <String>[];
    for (var index = 0; index < indexed.length; index++) {
      if (results.length >= elements.length) break;
      final target = elements[results.length];
      if (identical(indexed[index], target)) {
        results.add(
          serialize(
            ParsedCfi.path([
              [
                ...parentParts,
                CfiPart(index: index, id: target.id),
              ],
            ]),
          ),
        );
      }
    }
    return results;
  }

  /// Mirrors `partsToNode` in `epubcfi.js` for round-trip verification.
  static ResolvedCfiNode resolveNode(
    XmlEl root,
    List<CfiPart> parts, {
    CfiNodeFilter? filter,
  }) {
    if (parts.isEmpty) return ResolvedCfiNode(node: root);
    final lastPart = parts.last;
    if (lastPart.id != null && lastPart.id!.isNotEmpty) {
      final el = root.getElementById(lastPart.id!);
      if (el != null) return ResolvedCfiNode(node: el, offset: 0);
    }

    Object? current = root;
    for (final part in parts) {
      if (current is! XmlEl) {
        current = null;
        break;
      }
      final indexed = indexChildNodes(current, filter: filter);
      final next = (part.index >= 0 && part.index < indexed.length)
          ? indexed[part.index]
          : null;
      if (next == CfiVirtualPosition.first) {
        return ResolvedCfiNode(
          node: current.children.isNotEmpty ? current.children.first : current,
        );
      }
      if (next == CfiVirtualPosition.last) {
        return ResolvedCfiNode(
          node: current.children.isNotEmpty ? current.children.last : current,
        );
      }
      if (next == CfiVirtualPosition.before) {
        return ResolvedCfiNode(node: current, before: true);
      }
      if (next == CfiVirtualPosition.after) {
        return ResolvedCfiNode(node: current, after: true);
      }
      current = next;
    }

    if (current is List<XmlNode>) {
      final targetOffset = lastPart.offset ?? 0;
      var sum = 0;
      for (final node in current) {
        final len = node.textContent.length;
        if (sum + len >= targetOffset) {
          return ResolvedCfiNode(node: node, offset: targetOffset - sum);
        }
        sum += len;
      }
      return const ResolvedCfiNode(node: null);
    }
    return ResolvedCfiNode(
      node: current is XmlNode ? current : null,
      offset: lastPart.offset,
    );
  }

  static List<XmlNode> _getChildNodes(XmlEl node, CfiNodeFilter? filter) {
    final result = <XmlNode>[];
    for (final child in node.children) {
      if (!_isTextNode(child) && child is! XmlEl) continue;
      if (filter != null && child is XmlEl) {
        final action = filter(child);
        if (action == CfiFilterAction.reject) continue;
        if (action == CfiFilterAction.skip) {
          result.addAll(_getChildNodes(child, filter));
          continue;
        }
      }
      result.add(child);
    }
    return result;
  }

  static bool _isTextNode(XmlNode node) =>
      node is XmlText || node is XmlCdata;

  static XmlEl _findRoot(XmlEl node) {
    var cursor = node;
    while (cursor.parentNode != null) {
      cursor = cursor.parentNode!;
    }
    return cursor;
  }

  static List<List<CfiPart>> _collapseSegments(
    ParsedCfi parsed, {
    bool toEnd = false,
  }) {
    if (!parsed.isRange) return parsed.segments!;
    final parent = parsed.parent!;
    final branch = (toEnd ? parsed.end! : parsed.start!);
    if (parent.isEmpty) return branch;
    if (branch.isEmpty) return parent;
    return [
      ...parent.sublist(0, parent.length - 1),
      [...parent.last, ...branch.first],
      ...branch.sublist(1),
    ];
  }

  static int _compareParsed(ParsedCfi a, ParsedCfi b) {
    if (a.isRange || b.isRange) {
      final startCmp = _compareSegments(
        _collapseSegments(a),
        _collapseSegments(b),
      );
      if (startCmp != 0) return startCmp;
      return _compareSegments(
        _collapseSegments(a, toEnd: true),
        _collapseSegments(b, toEnd: true),
      );
    }
    return _compareSegments(a.segments!, b.segments!);
  }

  static int _compareSegments(
    List<List<CfiPart>> a,
    List<List<CfiPart>> b,
  ) {
    final segCount = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < segCount; i++) {
      if (i >= a.length) return -1;
      if (i >= b.length) return 1;
      final p = a[i];
      final q = b[i];
      final maxIndex = (p.length > q.length ? p.length : q.length) - 1;
      for (var j = 0; j <= maxIndex; j++) {
        if (j >= p.length) return -1;
        if (j >= q.length) return 1;
        final x = p[j];
        final y = q[j];
        if (x.index > y.index) return 1;
        if (x.index < y.index) return -1;
        if (j == maxIndex) {
          final xo = x.offset;
          final yo = y.offset;
          if (xo != null && yo != null) {
            if (xo > yo) return 1;
            if (xo < yo) return -1;
          }
        }
      }
    }
    return 0;
  }

  static List<(String, Object?)> _tokenize(String str) {
    final tokens = <(String, Object?)>[];
    String? state;
    var escape = false;
    final value = StringBuffer();

    void push((String, Object?) token) {
      tokens.add(token);
      state = null;
      value.clear();
    }

    final chars = str.trim().runes.map(String.fromCharCode).toList()..add('');
    for (final ch in chars) {
      if (ch == '^' && !escape) {
        escape = true;
        continue;
      }
      if (state == '!') {
        push(('!', null));
      } else if (state == ',') {
        push((',', null));
      } else if (state == '/' || state == ':') {
        if (_digitRegex.hasMatch(ch)) {
          value.write(ch);
          escape = false;
          continue;
        }
        push((state!, int.parse(value.toString())));
      } else if (state == '~') {
        if (_digitRegex.hasMatch(ch) || ch == '.') {
          value.write(ch);
          escape = false;
          continue;
        }
        push(('~', double.parse(value.toString())));
      } else if (state == '@') {
        if (ch == ':') {
          push(('@', double.parse(value.toString())));
          state = '@';
          continue;
        }
        if (_digitRegex.hasMatch(ch) || ch == '.') {
          value.write(ch);
          escape = false;
          continue;
        }
        push(('@', double.parse(value.toString())));
      } else if (state == '[') {
        if (ch == ';' && !escape) {
          push(('[', value.toString()));
          state = ';';
        } else if (ch == ',' && !escape) {
          push(('[', value.toString()));
          state = '[';
        } else if (ch == ']' && !escape) {
          push(('[', value.toString()));
        } else {
          value.write(ch);
          escape = false;
        }
        continue;
      } else if (state != null && state!.startsWith(';')) {
        if (ch == '=' && !escape) {
          state = ';${value.toString()}';
          value.clear();
        } else if (ch == ';' && !escape) {
          push((state!, value.toString()));
          state = ';';
        } else if (ch == ']' && !escape) {
          push((state!, value.toString()));
        } else {
          value.write(ch);
          escape = false;
        }
        continue;
      }

      if (ch == '/' ||
          ch == ':' ||
          ch == '~' ||
          ch == '@' ||
          ch == '[' ||
          ch == '!' ||
          ch == ',') {
        state = ch;
      }
      escape = false;
    }
    return tokens;
  }

  static List<List<(String, Object?)>> _splitAt(
    List<(String, Object?)> tokens,
    List<int> indices,
  ) {
    final result = <List<(String, Object?)>>[];
    var start = 0;
    for (final idx in indices) {
      result.add(tokens.sublist(start, idx));
      start = idx + 1;
    }
    result.add(tokens.sublist(start));
    return result;
  }

  static List<List<CfiPart>> _parseIndir(List<(String, Object?)> tokens) {
    final bangIndices = <int>[];
    for (var i = 0; i < tokens.length; i++) {
      if (tokens[i].$1 == '!') bangIndices.add(i);
    }
    return _splitAt(tokens, bangIndices).map(_parseParts).toList();
  }

  static List<CfiPart> _parseParts(List<(String, Object?)> tokens) {
    final parts = <CfiPart>[];
    String? state;
    for (final (type, val) in tokens) {
      if (type == '/') {
        parts.add(CfiPart(index: val as int));
      } else if (parts.isNotEmpty) {
        final last = parts.last;
        if (type == ':') {
          last.offset = val as int;
        } else if (type == '~') {
          last.temporal = val as double;
        } else if (type == '@') {
          last.spatial = [...?last.spatial, val as double];
        } else if (type == ';s') {
          last.side = val as String;
        } else if (type == '[') {
          final str = val as String;
          if (state == '/' && str.isNotEmpty) {
            last.id = str;
          } else {
            last.text = [...?last.text, str];
            continue;
          }
        }
      }
      state = type;
    }
    return parts;
  }

  static String _toInnerString(ParsedCfi parsed) {
    if (parsed.isRange) {
      return [
        _toInnerString(ParsedCfi.path(parsed.parent!)),
        _toInnerString(ParsedCfi.path(parsed.start!)),
        _toInnerString(ParsedCfi.path(parsed.end!)),
      ].join(',');
    }
    return parsed.segments!
        .map((parts) => parts.map(_partToString).join())
        .join('!');
  }

  static String _partToString(CfiPart part) {
    final param = part.side != null ? ';s=${part.side}' : '';
    final buffer = StringBuffer('/${part.index}');
    if (part.id != null && part.id!.isNotEmpty) {
      buffer.write('[${escapeCfi(part.id!)}$param]');
    }
    if (part.offset != null && part.index.isOdd) {
      buffer.write(':${part.offset}');
    }
    if (part.temporal != null) {
      final t = part.temporal!;
      buffer.write('~${_formatNumber(t)}');
    }
    if (part.spatial != null && part.spatial!.isNotEmpty) {
      buffer.write('@${part.spatial!.map(_formatNumber).join(':')}');
    }
    if ((part.text != null && part.text!.isNotEmpty) ||
        ((part.id == null || part.id!.isEmpty) && part.side != null)) {
      final escaped = part.text?.map(escapeCfi).join(',') ?? '';
      buffer.write('[$escaped$param]');
    }
    return buffer.toString();
  }

  static String _formatNumber(double value) {
    if (value == value.truncateToDouble()) {
      return value.toInt().toString();
    }
    return value.toString();
  }
}
