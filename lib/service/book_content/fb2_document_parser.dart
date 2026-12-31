import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/service/book_content/book_document_parser.dart';
import 'package:anx_reader/service/book_content/epub_cfi_builder.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/book_content/xml_dom.dart';

const String _nsXlink = 'http://www.w3.org/1999/xlink';
const String _nsEpub = 'http://www.idpf.org/2007/ops';
const String _dataIdAttr = 'data-foliate-id';

const Map<String, Object> _fb2Style = {
  'strong': ['strong', 'self'],
  'emphasis': ['em', 'self'],
  'style': ['span', 'self'],
  'a': 'anchor',
  'strikethrough': ['s', 'self'],
  'sub': ['sub', 'self'],
  'sup': ['sup', 'self'],
  'code': ['code', 'self'],
  'image': 'image',
};

const Map<String, Object> _fb2Table = {
  'tr': [
    'tr',
    ['align'],
  ],
  'th': [
    'th',
    ['colspan', 'rowspan', 'align', 'valign'],
  ],
  'td': [
    'td',
    ['colspan', 'rowspan', 'align', 'valign'],
  ],
};

final Map<String, Object> _fb2Poem = {
  'epigraph': <Object>['blockquote'],
  'subtitle': ['h2', _fb2Style],
  'text-author': ['p', _fb2Style],
  'date': ['p', _fb2Style],
  'stanza': 'stanza',
};

final Map<String, Object> _fb2Section = {
  'title': [
    'header',
    {
      'p': ['h1', _fb2Style],
      'empty-line': ['br'],
    },
  ],
  'epigraph': ['blockquote', 'self'],
  'image': 'image',
  'annotation': ['aside'],
  'section': ['section', 'self'],
  'p': ['p', _fb2Style],
  'poem': ['blockquote', _fb2Poem],
  'subtitle': ['h2', _fb2Style],
  'cite': ['blockquote', 'self'],
  'empty-line': ['br'],
  'table': ['table', _fb2Table],
  'text-author': ['p', _fb2Style],
};

final Map<String, Object> _fb2Body = {
  'image': 'image',
  'title': [
    'section',
    {
      'p': ['h1', _fb2Style],
      'empty-line': ['br'],
    },
  ],
  'epigraph': ['section', _fb2Section],
  'section': ['section', _fb2Section],
};

class _Fb2SectionData {
  _Fb2SectionData({
    required this.info,
    required this.markup,
  });

  final SpineSectionInfo info;
  final String markup;
}

/// Pure-Dart FB2 parser ported from `assets/foliate-js/src/fb2.js`.
class Fb2DocumentParser implements ParsedBookDocument {
  Fb2DocumentParser._({
    required this.metadata,
    required this.toc,
    required this.spine,
    required List<String> sectionMarkups,
    required Map<String, int> idMap,
  })  : _sectionMarkups = sectionMarkups,
        _idMap = idMap;

  @override
  BookFormat get format => BookFormat.fb2;

  @override
  final ParsedBookMetadata metadata;

  @override
  final List<TocItem> toc;

  @override
  final List<SpineSectionInfo> spine;

  final List<String> _sectionMarkups;
  final Map<String, int> _idMap;

  static Future<Fb2DocumentParser> open(String filePath) async {
    try {
      final bytes = await File(filePath).readAsBytes();
      return parseBytes(bytes);
    } catch (e) {
      if (e is BookContentException) rethrow;
      throw BookContentException('Failed to read FB2 file: $filePath', cause: e);
    }
  }

  static Fb2DocumentParser parseBytes(Uint8List bytes) {
    // Wire cyclic poem -> epigraph -> section reference once.
    final epigraphDef = _fb2Poem['epigraph'] as List<Object>;
    if (epigraphDef.length == 1) {
      epigraphDef.add(_fb2Section);
    }

    final doc = XmlDoc.parseBytes(bytes);
    final root = doc.documentElement;
    final binaries = <String, XmlEl>{};
    for (final bin in root.childElementsByName('binary')) {
      final id = bin.id;
      if (id != null && id.isNotEmpty) {
        binaries[id] = bin;
      }
    }

    final converter = _Fb2Converter(binaries);

    final titleInfo = root.firstDescendantByName('title-info');
    final docInfo = root.firstDescendantByName('document-info');
    final pubInfo = root.firstDescendantByName('publish-info');

    String getText(XmlEl? el) => normalizeWhitespace(el?.textContent);

    String getPerson(XmlEl el) {
      final nick = getText(el.firstChildElement('nickname'));
      if (nick.isNotEmpty) return nick;
      final first = getText(el.firstChildElement('first-name'));
      final middle = getText(el.firstChildElement('middle-name'));
      final last = getText(el.firstChildElement('last-name'));
      return [first, middle, last].where((s) => s.isNotEmpty).join(' ');
    }

    String? getDate(XmlEl? el) {
      if (el == null) return null;
      final val = el.getAttribute('value');
      if (val != null && val.trim().isNotEmpty) return val.trim();
      final txt = getText(el);
      return txt.isEmpty ? null : txt;
    }

    final annotationEl = titleInfo?.firstChildElement('annotation');
    String? description;
    if (annotationEl != null) {
      final converted = converter.convert(annotationEl, {
        'annotation': ['div', _fb2Section],
      });
      if (converted is XmlEl) {
        description = converted.children.map((c) {
          if (c is XmlEl) return c.toXmlString();
          return escapeXmlText(c.textContent);
        }).join();
      }
    }

    Uint8List? coverBytes;
    String? coverMediaType;
    final coverImgEl =
        titleInfo?.firstChildElement('coverpage')?.firstChildElement('image');
    if (coverImgEl != null) {
      final href = _getXlinkHref(coverImgEl);
      final hashIdx = href.indexOf('#');
      if (hashIdx >= 0) {
        final binId = href.substring(hashIdx + 1);
        final binEl = binaries[binId];
        if (binEl != null) {
          final cleanedB64 =
              binEl.textContent.replaceAll(RegExp(r'\s+'), '');
          try {
            coverBytes = base64Decode(cleanedB64);
            coverMediaType = binEl.getAttribute('content-type') ??
                inferImageMediaType(coverBytes);
          } catch (_) {
            coverBytes = null;
            coverMediaType = null;
          }
        }
      }
    }

    final authors = (titleInfo?.childElementsByName('author') ?? const [])
        .map(getPerson)
        .where((s) => s.isNotEmpty)
        .toList();
    final translators =
        (titleInfo?.childElementsByName('translator') ?? const [])
            .map(getPerson)
            .where((s) => s.isNotEmpty)
            .toList();
    final contributors = <String>[
      ...(docInfo?.childElementsByName('author') ?? const [])
          .map(getPerson)
          .where((s) => s.isNotEmpty),
      ...(docInfo?.childElementsByName('program-used') ?? const [])
          .map(getText)
          .where((s) => s.isNotEmpty),
    ];
    final lang = getText(titleInfo?.firstChildElement('lang'));
    final subjects = (titleInfo?.childElementsByName('genre') ?? const [])
        .map(getText)
        .where((s) => s.isNotEmpty)
        .toList();
    final bookTitle = getText(titleInfo?.firstChildElement('book-title'));
    final identifier = getText(docInfo?.firstChildElement('id'));
    final publisher = getText(pubInfo?.firstChildElement('publisher'));

    final metadata = ParsedBookMetadata(
      format: BookFormat.fb2,
      title: bookTitle.isEmpty ? 'Unknown' : bookTitle,
      authors: authors,
      translators: translators,
      contributors: contributors,
      publisher: publisher.isEmpty ? null : publisher,
      description: description?.isEmpty == true ? null : description,
      languages: lang.isEmpty ? const [] : [lang],
      identifier: identifier.isEmpty ? null : identifier,
      published: getDate(titleInfo?.firstChildElement('date')),
      modified: getDate(docInfo?.firstChildElement('date')),
      subjects: subjects,
      coverBytes: coverBytes,
      coverMediaType: coverMediaType,
    );

    // Convert each <body> following `fb2.js`.
    final rawBodies = root.childElementsByName('body');
    if (rawBodies.isEmpty) {
      throw const BookContentException('FB2 document contains no <body> element');
    }

    final convertedBodies = <(List<XmlEl>, XmlEl)>[];
    for (final body in rawBodies) {
      final converted = converter.convert(body, {
        'body': ['body', _fb2Body],
      });
      if (converted is XmlEl) {
        convertedBodies.add((converted.childElements.toList(), converted));
      }
    }

    final sections = <_Fb2SectionData>[];
    final toc = <TocItem>[];
    final idMap = <String, int>{};

    void registerIds(XmlEl el, int sectionIndex) {
      final elId = el.id;
      if (elId != null && elId.isNotEmpty) {
        idMap.putIfAbsent(elId, () => sectionIndex);
      }
      for (final child in el.childElements) {
        registerIds(child, sectionIndex);
      }
    }

    String extractSectionTitle(XmlEl el) {
      final candidate = el.firstDescendantByName('header') ??
          el.firstChildElement('h1') ??
          el.firstDescendantByName('h2') ??
          el.firstDescendantByName('p');
      if (candidate != null) {
        final t = normalizeWhitespace(candidate.textContent);
        if (t.isNotEmpty) return t;
      }
      if (el.attributes['class'] == 'title') {
        return normalizeWhitespace(el.textContent);
      }
      return '';
    }

    int computeTextSize(XmlEl el) {
      var total = 0;
      void walk(XmlNode n) {
        if (n is XmlText || n is XmlCdata) {
          total += utf8.encode(n.textContent).length;
        } else if (n is XmlEl) {
          for (final child in n.children) {
            walk(child);
          }
        }
      }

      walk(el);
      return total;
    }

    // First body: each top-level element becomes its own section.
    final (primaryChildren, _) = convertedBodies.first;
    for (final el in primaryChildren) {
      final sectionIndex = sections.length;
      registerIds(el, sectionIndex);

      // Direct child <section> -> .title becomes nested TOC subitems.
      final subitems = <TocItem>[];
      var subIdx = 0;
      for (final child in el.childElements) {
        if (child.localName != 'section') continue;
        final titleEl = child.firstChildElement('header');
        if (titleEl != null &&
            (titleEl.attributes['class'] ?? '').split(' ').contains('title')) {
          titleEl.attributes[_dataIdAttr] = '$subIdx';
          final subTitle = normalizeWhitespace(titleEl.textContent);
          subitems.add(
            TocItem(
              id: '$sectionIndex#$subIdx',
              href: '$sectionIndex#$subIdx',
              label: subTitle,
              level: 1,
              startPage: 0,
              startPercentage: 0,
              subitems: const [],
            ),
          );
          subIdx++;
        }
      }

      final title = extractSectionTitle(el);
      final markup = _wrapXhtml(el.toXmlString());
      final cfi = EpubCfiBuilder.fromSpineIndex(sectionIndex);
      sections.add(
        _Fb2SectionData(
          info: SpineSectionInfo(
            index: sectionIndex,
            href: '$sectionIndex',
            title: title,
            linear: true,
            cfi: cfi,
            size: computeTextSize(el),
          ),
          markup: markup,
        ),
      );
      toc.add(
        TocItem(
          id: '$sectionIndex',
          href: '$sectionIndex',
          label: title,
          level: 0,
          startPage: 0,
          startPercentage: 0,
          subitems: subitems,
        ),
      );
    }

    // Additional bodies (e.g. footnotes): one non-linear section per body.
    for (final (_, bodyEl) in convertedBodies.skip(1)) {
      final sectionIndex = sections.length;
      bodyEl.attributes['class'] = 'notesBodyType';
      registerIds(bodyEl, sectionIndex);
      final title = extractSectionTitle(bodyEl);
      final markup = _wrapXhtml(
        bodyEl.children.map((c) => c is XmlEl ? c.toXmlString() : escapeXmlText(c.textContent)).join(),
        bodyClass: 'notesBodyType',
      );
      final cfi = EpubCfiBuilder.fromSpineIndex(sectionIndex);
      sections.add(
        _Fb2SectionData(
          info: SpineSectionInfo(
            index: sectionIndex,
            href: '$sectionIndex',
            title: title,
            linear: false,
            cfi: cfi,
            size: computeTextSize(bodyEl),
          ),
          markup: markup,
        ),
      );
      toc.add(
        TocItem(
          id: '$sectionIndex',
          href: '$sectionIndex',
          label: title,
          level: 0,
          startPage: 0,
          startPercentage: 0,
          subitems: const [],
        ),
      );
    }

    return Fb2DocumentParser._(
      metadata: metadata,
      toc: toc,
      spine: sections.map((s) => s.info).toList(),
      sectionMarkups: sections.map((s) => s.markup).toList(),
      idMap: idMap,
    );
  }

  @override
  Future<RawChapterSection> readSection(int spineIndex) async {
    if (spineIndex < 0 || spineIndex >= spine.length) {
      throw RangeError.range(spineIndex, 0, spine.length - 1, 'spineIndex');
    }
    final info = spine[spineIndex];
    return RawChapterSection(
      spineIndex: info.index,
      href: info.href,
      title: info.title,
      markup: _sectionMarkups[spineIndex],
      linear: info.linear,
      cfi: info.cfi,
      byteSize: utf8.encode(_sectionMarkups[spineIndex]).length,
    );
  }

  @override
  int? resolveHref(String href) {
    final hashIdx = href.indexOf('#');
    final sectionPart = hashIdx >= 0 ? href.substring(0, hashIdx) : href;
    final fragPart = hashIdx >= 0 ? href.substring(hashIdx + 1) : '';
    if (sectionPart.isNotEmpty) {
      final index = int.tryParse(sectionPart);
      if (index != null && index >= 0 && index < spine.length) {
        return index;
      }
    }
    if (fragPart.isNotEmpty) {
      return _idMap[fragPart];
    }
    return null;
  }

  @override
  Future<void> close() async {}

  static String _wrapXhtml(String bodyContent, {String? bodyClass}) {
    final cls = bodyClass == null ? '' : ' class="$bodyClass"';
    return '<?xml version="1.0" encoding="utf-8"?>'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="$_nsEpub">'
        '<head><meta charset="utf-8"/></head>'
        '<body$cls>$bodyContent</body>'
        '</html>';
  }
}

String _getXlinkHref(XmlEl el) =>
    el.getAttributeNs(_nsXlink, 'href') ??
    el.getAttribute('l:href') ??
    el.getAttribute('xlink:href') ??
    el.getAttribute('href') ??
    '';

class _Fb2Converter {
  _Fb2Converter(this._binaries);

  final Map<String, XmlEl> _binaries;

  XmlNode? convert(XmlNode node, Map<String, Object>? def) {
    if (node is XmlText) return XmlText(node.value);
    if (node is XmlCdata) return XmlCdata(node.value);
    if (node is XmlComment) return XmlComment(node.value);
    if (node is! XmlEl) return null;

    final rule = def?[node.localName];
    if (rule == null) return null;
    if (rule is String) {
      return switch (rule) {
        'image' => _convertImage(node),
        'anchor' => _convertAnchor(node),
        'stanza' => _convertStanza(node),
        _ => null,
      };
    }

    final spec = rule as List<Object>;
    final tagName = spec[0] as String;
    final opts = spec.length > 1 ? spec[1] : null;
    final el = XmlEl(name: tagName, localName: tagName);

    final id = node.id;
    if (id != null && id.isNotEmpty) {
      el.attributes['id'] = id;
    }
    el.attributes['class'] = node.localName;

    if (opts is List<String>) {
      for (final attr in opts) {
        final val = node.getAttribute(attr);
        if (val != null) el.attributes[attr] = val;
      }
    }

    final Map<String, Object>? childDef;
    if (opts == 'self') {
      childDef = def;
    } else if (opts is Map<String, Object>) {
      childDef = opts;
    } else {
      childDef = null;
    }

    for (final child in node.children) {
      final converted = convert(child, childDef);
      if (converted != null) el.appendChild(converted);
    }
    return el;
  }

  XmlEl _convertImage(XmlEl node) {
    final el = XmlEl(name: 'img', localName: 'img');
    final alt = node.getAttribute('alt');
    final title = node.getAttribute('title');
    if (alt != null) el.attributes['alt'] = alt;
    if (title != null) el.attributes['title'] = title;
    final href = _getXlinkHref(node);
    // Avoid bloating in-memory chapter markup with base64 blobs when not needed
    // for text extraction, while retaining reference identity.
    final hashIdx = href.indexOf('#');
    if (hashIdx >= 0 && _binaries.containsKey(href.substring(hashIdx + 1))) {
      el.attributes['src'] = href;
    } else if (href.isNotEmpty) {
      el.attributes['src'] = href;
    }
    return el;
  }

  XmlEl _convertAnchor(XmlEl node) {
    final converted = convert(node, {
      'a': ['a', _fb2Style],
    })! as XmlEl;
    final href = _getXlinkHref(node);
    if (href.isNotEmpty) {
      converted.attributes['href'] = href;
    }
    if (node.getAttribute('type') == 'note') {
      converted.attributes['epub:type'] = 'noteref';
      converted.namespaces['epub'] = _nsEpub;
    }
    return converted;
  }

  XmlEl _convertStanza(XmlEl node) {
    final converted = convert(node, {
      'stanza': [
        'p',
        {
          'title': [
            'header',
            {
              'p': ['strong', _fb2Style],
              'empty-line': ['br'],
            },
          ],
          'subtitle': ['p', _fb2Style],
        },
      ],
    })! as XmlEl;
    for (final child in node.childElements) {
      if (child.localName == 'v') {
        converted.appendChild(XmlText(child.textContent));
        converted.appendChild(XmlEl(name: 'br', localName: 'br'));
      }
    }
    return converted;
  }
}
