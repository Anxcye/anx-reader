import 'dart:convert';
import 'dart:typed_data';

import 'package:charset/charset.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html_parser;

/// Node kinds in our lightweight XML/XHTML DOM (mirrors W3C nodeType numbers).
enum XmlNodeType {
  element,
  text,
  cdata,
  comment,
}

sealed class XmlNode {
  XmlNodeType get nodeType;
  XmlEl? parentNode;
  String get textContent;
}

final class XmlText extends XmlNode {
  XmlText(this.value);

  final String value;

  @override
  XmlNodeType get nodeType => XmlNodeType.text;

  @override
  String get textContent => value;
}

final class XmlCdata extends XmlNode {
  XmlCdata(this.value);

  final String value;

  @override
  XmlNodeType get nodeType => XmlNodeType.cdata;

  @override
  String get textContent => value;
}

final class XmlComment extends XmlNode {
  XmlComment(this.value);

  final String value;

  @override
  XmlNodeType get nodeType => XmlNodeType.comment;

  @override
  String get textContent => value;
}

final class XmlEl extends XmlNode {
  XmlEl({
    required this.name,
    required this.localName,
    this.prefix,
    this.namespaceUri,
    Map<String, String>? attributes,
    Map<String, String>? namespaces,
    List<XmlNode>? children,
  })  : attributes = attributes ?? <String, String>{},
        namespaces = namespaces ?? <String, String>{},
        children = <XmlNode>[] {
    if (children != null) {
      for (final child in children) {
        appendChild(child);
      }
    }
  }

  /// Qualified tag name as it appeared in markup (e.g. `dc:title`, `itemref`).
  final String name;
  final String localName;
  final String? prefix;
  final String? namespaceUri;
  final Map<String, String> attributes;

  /// Active xmlns prefix -> URI map scoped to this element (`''` = default ns).
  final Map<String, String> namespaces;
  final List<XmlNode> children;

  @override
  XmlNodeType get nodeType => XmlNodeType.element;

  String? get id {
    final value = attributes['id'];
    if (value != null && value.isNotEmpty) return value;
    return attributes['xml:id']?.isNotEmpty == true
        ? attributes['xml:id']
        : null;
  }

  void appendChild(XmlNode node) {
    node.parentNode = this;
    children.add(node);
  }

  Iterable<XmlEl> get childElements sync* {
    for (final child in children) {
      if (child is XmlEl) yield child;
    }
  }

  String? getAttribute(String attrName) => attributes[attrName];

  String? getAttributeNs(String nsUri, String attrLocalName) {
    for (final entry in attributes.entries) {
      final colon = entry.key.indexOf(':');
      if (colon <= 0) continue;
      final attrPrefix = entry.key.substring(0, colon);
      final local = entry.key.substring(colon + 1);
      if (local != attrLocalName) continue;
      if (attrPrefix == 'xml' &&
          nsUri == 'http://www.w3.org/XML/1998/namespace') {
        return entry.value;
      }
      if (lookupNamespaceUri(attrPrefix) == nsUri) {
        return entry.value;
      }
    }
    return null;
  }

  String? lookupNamespaceUri(String? targetPrefix) {
    final key = targetPrefix ?? '';
    XmlEl? cursor = this;
    while (cursor != null) {
      final ns = cursor.namespaces[key];
      if (ns != null) return ns;
      cursor = cursor.parentNode;
    }
    return null;
  }

  XmlEl? firstChildElement(String targetLocalName, {String? namespaceUri}) {
    for (final child in children) {
      if (child is XmlEl &&
          child.localName == targetLocalName &&
          (namespaceUri == null || child.namespaceUri == namespaceUri)) {
        return child;
      }
    }
    return null;
  }

  XmlEl? firstChildElementInsensitive(String targetLocalName) {
    final lower = targetLocalName.toLowerCase();
    for (final child in children) {
      if (child is XmlEl && child.localName.toLowerCase() == lower) {
        return child;
      }
    }
    return null;
  }

  List<XmlEl> childElementsByName(
    String targetLocalName, {
    String? namespaceUri,
    bool caseInsensitive = false,
  }) {
    final result = <XmlEl>[];
    final target =
        caseInsensitive ? targetLocalName.toLowerCase() : targetLocalName;
    for (final child in children) {
      if (child is! XmlEl) continue;
      final nameMatches = caseInsensitive
          ? child.localName.toLowerCase() == target
          : child.localName == target;
      if (nameMatches &&
          (namespaceUri == null || child.namespaceUri == namespaceUri)) {
        result.add(child);
      }
    }
    return result;
  }

  List<XmlEl> descendantsByName(
    String targetLocalName, {
    String? namespaceUri,
    bool caseInsensitive = false,
  }) {
    final result = <XmlEl>[];
    final target =
        caseInsensitive ? targetLocalName.toLowerCase() : targetLocalName;
    void walk(XmlEl el) {
      for (final child in el.children) {
        if (child is! XmlEl) continue;
        final nameMatches = caseInsensitive
            ? child.localName.toLowerCase() == target
            : child.localName == target;
        if (nameMatches &&
            (namespaceUri == null || child.namespaceUri == namespaceUri)) {
          result.add(child);
        }
        walk(child);
      }
    }

    walk(this);
    return result;
  }

  XmlEl? firstDescendantByName(
    String targetLocalName, {
    String? namespaceUri,
    bool caseInsensitive = false,
  }) {
    final target =
        caseInsensitive ? targetLocalName.toLowerCase() : targetLocalName;
    XmlEl? walk(XmlEl el) {
      for (final child in el.children) {
        if (child is! XmlEl) continue;
        final nameMatches = caseInsensitive
            ? child.localName.toLowerCase() == target
            : child.localName == target;
        if (nameMatches &&
            (namespaceUri == null || child.namespaceUri == namespaceUri)) {
          return child;
        }
        final nested = walk(child);
        if (nested != null) return nested;
      }
      return null;
    }

    return walk(this);
  }

  XmlEl? getElementById(String targetId) {
    if (id == targetId) return this;
    for (final child in children) {
      if (child is XmlEl) {
        final found = child.getElementById(targetId);
        if (found != null) return found;
      }
    }
    return null;
  }

  @override
  String get textContent {
    final buffer = StringBuffer();
    void collect(XmlNode node) {
      if (node is XmlText) {
        buffer.write(node.value);
      } else if (node is XmlCdata) {
        buffer.write(node.value);
      } else if (node is XmlEl) {
        for (final child in node.children) {
          collect(child);
        }
      }
    }

    collect(this);
    return buffer.toString();
  }

  String toXmlString() {
    final buffer = StringBuffer();
    _writeXml(buffer);
    return buffer.toString();
  }

  void _writeXml(StringBuffer buffer) {
    buffer.write('<$name');
    for (final entry in attributes.entries) {
      buffer.write(' ${entry.key}="${escapeXmlAttr(entry.value)}"');
    }
    if (children.isEmpty) {
      buffer.write('/>');
      return;
    }
    buffer.write('>');
    for (final child in children) {
      if (child is XmlText) {
        buffer.write(escapeXmlText(child.value));
      } else if (child is XmlCdata) {
        buffer.write('<![CDATA[${child.value}]]>');
      } else if (child is XmlComment) {
        buffer.write('<!--${child.value}-->');
      } else if (child is XmlEl) {
        child._writeXml(buffer);
      }
    }
    buffer.write('</$name>');
  }
}

final class XmlDoc {
  XmlDoc(this.documentElement, {this.xmlEncoding});

  final XmlEl documentElement;
  final String? xmlEncoding;

  XmlEl? get body =>
      documentElement.firstChildElementInsensitive('body') ??
      documentElement.firstDescendantByName('body', caseInsensitive: true);

  XmlEl? getElementById(String id) => documentElement.getElementById(id);

  /// Strict XML parse preserving namespaces, case sensitivity, and exact child
  /// order. Returns `null` if markup is malformed.
  static XmlDoc? tryParse(String source, {String? xmlEncoding}) {
    try {
      return parse(source, xmlEncoding: xmlEncoding);
    } on FormatException {
      return null;
    }
  }

  /// Normalizes XML/HTML line endings (`\r\n` and standalone `\r` -> `\n`)
  /// before tokenization per XML 1.0 §2.11 and WHATWG HTML5 §13.2.3.5 so text
  /// node offsets and CFI ranges match Chromium/WebView DOM parsers across
  /// LF, CRLF, and CR input files.
  static String normalizeLineEndings(String source) {
    if (!source.contains('\r')) return source;
    return source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  static XmlDoc parse(String source, {String? xmlEncoding}) {
    final parser = _XmlParser(normalizeLineEndings(source));
    return parser.parseDocument(declaredEncoding: xmlEncoding);
  }

  /// Parse XHTML strictly first, falling back to the HTML5 parser (mirroring
  /// `epub.js` and `mobi.js`) so non-well-formed HTML/XHTML chapters still
  /// produce a valid DOM tree with accurate child order for CFI & segmentation.
  static XmlDoc parseXhtmlOrHtml(String source, {bool preferHtml = false}) {
    final normalized = normalizeLineEndings(source);
    if (!preferHtml) {
      final strict = tryParse(normalized);
      if (strict != null &&
          strict.documentElement.localName.toLowerCase() == 'html') {
        return strict;
      }
    }
    final htmlDoc = html_parser.parse(normalized);
    final rootHtml = htmlDoc.documentElement;
    if (rootHtml == null) {
      return XmlDoc(XmlEl(name: 'html', localName: 'html'));
    }
    return XmlDoc(_convertHtmlElement(rootHtml));
  }

  /// Parse an HTML fragment inside a synthetic `<html><body>...</body></html>`.
  static XmlDoc parseHtmlFragment(String source) {
    final htmlDoc = html_parser.parse(normalizeLineEndings(source));
    final rootHtml = htmlDoc.documentElement;
    if (rootHtml == null) {
      return XmlDoc(XmlEl(name: 'html', localName: 'html'));
    }
    return XmlDoc(_convertHtmlElement(rootHtml));
  }

  /// Decode raw XML bytes respecting UTF-8/UTF-16 BOM and `<?xml encoding?>`.
  static XmlDoc parseBytes(Uint8List bytes) {
    final decoded = decodeXmlBytes(bytes);
    return parse(decoded.text, xmlEncoding: decoded.encoding);
  }

  static XmlEl _convertHtmlElement(html_dom.Element element) {
    final tagName = element.localName ?? 'div';
    final attrs = <String, String>{};
    for (final entry in element.attributes.entries) {
      attrs[entry.key.toString()] = entry.value;
    }
    final xmlEl = XmlEl(
      name: tagName,
      localName: tagName,
      namespaceUri: element.namespaceUri,
      attributes: attrs,
    );
    for (final child in element.nodes) {
      if (child is html_dom.Element) {
        xmlEl.appendChild(_convertHtmlElement(child));
      } else if (child is html_dom.Text) {
        if (child.data.isNotEmpty) {
          xmlEl.appendChild(XmlText(child.data));
        }
      } else if (child is html_dom.Comment) {
        xmlEl.appendChild(XmlComment(child.data ?? ''));
      }
    }
    return xmlEl;
  }
}

final class DecodedText {
  const DecodedText(this.text, this.encoding);
  final String text;
  final String encoding;
}

final RegExp _xmlEncodingRegex = RegExp(
  r'''^<\?xml\s+[^>]*encoding\s*=\s*["']([A-Za-z0-9._-]+)["']''',
);

/// Decode bytes using an optional declared encoding, falling back to UTF-8.
String decodeBytesWithEncoding(Uint8List bytes, String? encodingName) {
  if (bytes.isEmpty) return '';

  // Handle BOM directly first.
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16(bytes.sublist(2), Endian.little);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16(bytes.sublist(2), Endian.big);
  }

  final name = encodingName?.trim().toLowerCase();
  if (name == null || name.isEmpty || name == 'utf-8' || name == 'utf8') {
    return utf8.decode(bytes, allowMalformed: true);
  }
  if (name == 'utf-16le') {
    return _decodeUtf16(bytes, Endian.little);
  }
  if (name == 'utf-16be') {
    return _decodeUtf16(bytes, Endian.big);
  }
  final codec = Charset.getByName(name);
  if (codec != null) {
    try {
      return codec.decode(bytes);
    } catch (_) {
      // Fall back to UTF-8 below.
    }
  }
  return utf8.decode(bytes, allowMalformed: true);
}

DecodedText decodeXmlBytes(Uint8List bytes) {
  if (bytes.isEmpty) return const DecodedText('', 'utf-8');
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return DecodedText(utf8.decode(bytes.sublist(3), allowMalformed: true), 'utf-8');
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return DecodedText(_decodeUtf16(bytes.sublist(2), Endian.little), 'utf-16le');
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return DecodedText(_decodeUtf16(bytes.sublist(2), Endian.big), 'utf-16be');
  }

  final utf8Text = utf8.decode(bytes, allowMalformed: true);
  final match = _xmlEncodingRegex.firstMatch(utf8Text.trimLeft());
  final declared = match?.group(1);
  if (declared != null &&
      declared.toLowerCase() != 'utf-8' &&
      declared.toLowerCase() != 'utf8') {
    return DecodedText(decodeBytesWithEncoding(bytes, declared), declared);
  }
  return DecodedText(utf8Text, declared ?? 'utf-8');
}

String _decodeUtf16(Uint8List bytes, Endian endian) {
  final length = bytes.length & ~1;
  final data = ByteData.sublistView(bytes, 0, length);
  final codeUnits = Uint16List(length ~/ 2);
  for (var i = 0; i < codeUnits.length; i++) {
    codeUnits[i] = data.getUint16(i * 2, endian);
  }
  return String.fromCharCodes(codeUnits);
}

/// Strip and collapse ASCII whitespace matching WHATWG / foliate-js behavior.
String normalizeWhitespace(String? str) {
  if (str == null || str.isEmpty) return '';
  return str
      .replaceAll(RegExp(r'[\t\n\f\r ]+'), ' ')
      .replaceFirst(RegExp(r'^[\t\n\f\r ]+'), '')
      .replaceFirst(RegExp(r'[\t\n\f\r ]+$'), '');
}

String escapeXmlText(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

String escapeXmlAttr(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

const Map<String, String> _commonHtmlEntities = {
  'nbsp': '\u00A0',
  'mdash': '\u2014',
  'ndash': '\u2013',
  'hellip': '\u2026',
  'lsquo': '\u2018',
  'rsquo': '\u2019',
  'ldquo': '\u201C',
  'rdquo': '\u201D',
  'laquo': '\u00AB',
  'raquo': '\u00BB',
  'copy': '\u00A9',
  'reg': '\u00AE',
  'trade': '\u2122',
  'times': '\u00D7',
  'divide': '\u00F7',
  'deg': '\u00B0',
  'plusmn': '\u00B1',
  'middot': '\u00B7',
  'bull': '\u2022',
  'sect': '\u00A7',
  'para': '\u00B6',
  'euro': '\u20AC',
  'pound': '\u00A3',
  'yen': '\u00A5',
  'cent': '\u00A2',
  'shy': '\u00AD',
  'ensp': '\u2002',
  'emsp': '\u2003',
  'thinsp': '\u2009',
  'zwnj': '\u200C',
  'zwj': '\u200D',
};

final RegExp _entityRegex = RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[A-Za-z][A-Za-z0-9]+);');

/// Decode XML and common HTML character entities without relying on a browser.
String unescapeEntities(String input) {
  if (!input.contains('&')) return input;
  return input.replaceAllMapped(_entityRegex, (match) {
    final token = match.group(1)!;
    if (token == 'amp') return '&';
    if (token == 'lt') return '<';
    if (token == 'gt') return '>';
    if (token == 'quot') return '"';
    if (token == 'apos') return "'";
    if (token.startsWith('#x') || token.startsWith('#X')) {
      final code = int.tryParse(token.substring(2), radix: 16);
      if (code != null && code >= 0 && code <= 0x10FFFF) {
        return String.fromCharCode(code);
      }
      return match.group(0)!;
    }
    if (token.startsWith('#')) {
      final code = int.tryParse(token.substring(1), radix: 10);
      if (code != null && code >= 0 && code <= 0x10FFFF) {
        return String.fromCharCode(code);
      }
      return match.group(0)!;
    }
    return _commonHtmlEntities[token] ?? match.group(0)!;
  });
}

class _XmlParser {
  _XmlParser(this._src) : _len = _src.length;

  final String _src;
  final int _len;
  int _pos = 0;

  XmlDoc parseDocument({String? declaredEncoding}) {
    String? encoding = declaredEncoding;
    if (_src.startsWith('\uFEFF')) {
      _pos = 1;
    }
    XmlEl? root;
    final stack = <XmlEl>[];

    while (_pos < _len) {
      final lt = _src.indexOf('<', _pos);
      if (lt < 0) {
        if (stack.isNotEmpty) {
          final text = _src.substring(_pos);
          if (text.isNotEmpty) {
            stack.last.appendChild(XmlText(unescapeEntities(text)));
          }
        }
        break;
      }

      if (lt > _pos && stack.isNotEmpty) {
        final rawText = _src.substring(_pos, lt);
        if (rawText.isNotEmpty) {
          stack.last.appendChild(XmlText(unescapeEntities(rawText)));
        }
      }

      _pos = lt;
      if (_startsWith('<!--')) {
        final end = _src.indexOf('-->', _pos + 4);
        if (end < 0) throw const FormatException('Unterminated XML comment');
        if (stack.isNotEmpty) {
          stack.last.appendChild(XmlComment(_src.substring(_pos + 4, end)));
        }
        _pos = end + 3;
      } else if (_startsWith('<![CDATA[')) {
        final end = _src.indexOf(']]>', _pos + 9);
        if (end < 0) throw const FormatException('Unterminated CDATA section');
        if (stack.isNotEmpty) {
          stack.last.appendChild(XmlCdata(_src.substring(_pos + 9, end)));
        }
        _pos = end + 3;
      } else if (_startsWith('<?')) {
        final end = _src.indexOf('?>', _pos + 2);
        if (end < 0) {
          throw const FormatException('Unterminated processing instruction');
        }
        final piContent = _src.substring(_pos + 2, end);
        if (encoding == null && piContent.startsWith('xml')) {
          final match = _xmlEncodingRegex.firstMatch('<?$piContent?>');
          encoding = match?.group(1);
        }
        _pos = end + 2;
      } else if (_startsWith('<!DOCTYPE') || _startsWith('<!doctype')) {
        _skipDoctype();
      } else if (_startsWith('</')) {
        _pos += 2;
        _skipWs();
        final closeName = _readName();
        _skipWs();
        if (_pos >= _len || _src[_pos] != '>') {
          throw FormatException('Malformed closing tag </$closeName');
        }
        _pos++;
        if (stack.isEmpty || stack.last.name != closeName) {
          throw FormatException('Mismatched closing tag </$closeName>');
        }
        stack.removeLast();
      } else {
        final (element, selfClosing) =
            _readOpenTag(stack.isEmpty ? null : stack.last);
        if (stack.isEmpty) {
          if (root != null) {
            throw const FormatException('Multiple root XML elements');
          }
          root = element;
        } else {
          stack.last.appendChild(element);
        }
        if (!selfClosing) {
          stack.add(element);
        }
      }
    }

    if (stack.isNotEmpty) {
      throw FormatException('Unclosed XML tag <${stack.last.name}>');
    }
    if (root == null) {
      throw const FormatException('Empty XML document');
    }
    return XmlDoc(root, xmlEncoding: encoding);
  }

  (XmlEl, bool) _readOpenTag(XmlEl? parent) {
    _pos++; // consume '<'
    final rawName = _readName();
    if (rawName.isEmpty) {
      throw const FormatException('Missing XML element name');
    }

    final attrs = <String, String>{};
    final nsDecls = <String, String>{};
    var selfClosing = false;

    while (_pos < _len) {
      _skipWs();
      if (_pos >= _len) {
        throw FormatException('Unterminated XML tag <$rawName');
      }
      if (_src[_pos] == '>') {
        _pos++;
        break;
      }
      if (_startsWith('/>')) {
        _pos += 2;
        selfClosing = true;
        break;
      }
      final attrName = _readName();
      if (attrName.isEmpty) {
        throw FormatException('Invalid attribute in <$rawName>');
      }
      _skipWs();
      if (_pos >= _len || _src[_pos] != '=') {
        throw FormatException('Missing "=" for attribute $attrName in <$rawName>');
      }
      _pos++;
      _skipWs();
      final value = _readAttrValue();
      attrs[attrName] = unescapeEntities(value);
      if (attrName == 'xmlns') {
        nsDecls[''] = attrs[attrName]!;
      } else if (attrName.startsWith('xmlns:')) {
        nsDecls[attrName.substring(6)] = attrs[attrName]!;
      }
    }

    String? lookup(String prefix) {
      final localNs = nsDecls[prefix];
      if (localNs != null) return localNs;
      return parent?.lookupNamespaceUri(prefix);
    }

    final colon = rawName.indexOf(':');
    final prefix = colon > 0 ? rawName.substring(0, colon) : null;
    final localName = colon > 0 ? rawName.substring(colon + 1) : rawName;
    final nsUri = prefix != null ? lookup(prefix) : lookup('');

    final el = XmlEl(
      name: rawName,
      localName: localName,
      prefix: prefix,
      namespaceUri: nsUri,
      attributes: attrs,
      namespaces: nsDecls,
    );
    return (el, selfClosing);
  }

  void _skipDoctype() {
    _pos += 9;
    var depth = 0;
    while (_pos < _len) {
      final ch = _src[_pos++];
      if (ch == '[') {
        depth++;
      } else if (ch == ']') {
        if (depth > 0) depth--;
      } else if (ch == '"' || ch == "'") {
        final end = _src.indexOf(ch, _pos);
        if (end < 0) throw const FormatException('Unterminated DOCTYPE quote');
        _pos = end + 1;
      } else if (ch == '>' && depth == 0) {
        return;
      }
    }
    throw const FormatException('Unterminated DOCTYPE declaration');
  }

  String _readName() {
    final start = _pos;
    while (_pos < _len) {
      final c = _src.codeUnitAt(_pos);
      if (c <= 0x20 ||
          c == 0x3E /* > */ ||
          c == 0x2F /* / */ ||
          c == 0x3D /* = */ ||
          c == 0x22 /* " */ ||
          c == 0x27 /* ' */) {
        break;
      }
      _pos++;
    }
    return _src.substring(start, _pos);
  }

  String _readAttrValue() {
    if (_pos >= _len) throw const FormatException('Missing attribute value');
    final quote = _src[_pos];
    if (quote != '"' && quote != "'") {
      throw const FormatException('Expected quoted XML attribute value');
    }
    _pos++;
    final end = _src.indexOf(quote, _pos);
    if (end < 0) throw const FormatException('Unterminated XML attribute value');
    final value = _src.substring(_pos, end);
    _pos = end + 1;
    return value;
  }

  void _skipWs() {
    while (_pos < _len) {
      final c = _src.codeUnitAt(_pos);
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
        _pos++;
      } else {
        break;
      }
    }
  }

  bool _startsWith(String prefix) => _src.startsWith(prefix, _pos);
}
