import 'dart:typed_data';

import 'package:anx_reader/models/toc_item.dart';
import 'package:anx_reader/service/book_content/book_document_parser.dart';
import 'package:anx_reader/service/book_content/epub_cfi_builder.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/book_content/xml_dom.dart';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

const String _nsContainer = 'urn:oasis:names:tc:opendocument:xmlns:container';
const String _nsOpf = 'http://www.idpf.org/2007/opf';
const String _nsEpub = 'http://www.idpf.org/2007/ops';
const String _nsDc = 'http://purl.org/dc/elements/1.1/';
const String _nsXlink = 'http://www.w3.org/1999/xlink';
const String _nsEnc = 'http://www.w3.org/2001/04/xmlenc#';
const String _mimeNcx = 'application/x-dtbncx+xml';

const Set<String> _fontObfuscationAlgorithms = {
  'http://www.idpf.org/2008/embedding',
  'http://ns.adobe.com/pdf/enc#RC',
};

const Map<String, String> _relatorRoles = {
  'aut': 'author',
  'trl': 'translator',
  'edt': 'contributor',
  'ill': 'contributor',
  'art': 'contributor',
  'bkp': 'contributor',
  'clr': 'contributor',
  'nrt': 'contributor',
  'pbl': 'publisher',
};

final class _ManifestItem {
  const _ManifestItem({
    required this.id,
    required this.href,
    required this.mediaType,
    this.properties = const [],
  });

  final String id;
  final String href;
  final String mediaType;
  final List<String> properties;
}

final class _GuideRef {
  const _GuideRef({
    required this.types,
    required this.href,
    this.title,
  });

  final List<String> types;
  final String href;
  final String? title;
}

/// Pure-Dart lazy EPUB2 / EPUB3 parser (supports TXT-converted EPUBs as well).
///
/// Opens ZIP archives via [InputFileStream] so individual chapter entries are
/// decompressed strictly on demand and file handles are closed after each read.
class EpubDocumentParser implements ParsedBookDocument {
  EpubDocumentParser._({
    required this.filePath,
    required this.metadata,
    required this.toc,
    required this.spine,
    required Set<String> encryptedContentHrefs,
    required Map<String, int> hrefToSpineIndex,
  })  : _encryptedContentHrefs = encryptedContentHrefs,
        _hrefToSpineIndex = hrefToSpineIndex;

  final String filePath;

  @override
  BookFormat get format => BookFormat.epub;

  @override
  final ParsedBookMetadata metadata;

  @override
  final List<TocItem> toc;

  @override
  final List<SpineSectionInfo> spine;

  final Set<String> _encryptedContentHrefs;
  final Map<String, int> _hrefToSpineIndex;

  static Future<EpubDocumentParser> open(String filePath) async {
    return _withArchive(filePath, (entries) {
      final containerBytes = _readEntryBytes(entries, 'META-INF/container.xml');
      if (containerBytes == null) {
        throw const BookContentException(
          'Missing META-INF/container.xml in EPUB archive',
        );
      }
      final containerDoc = XmlDoc.parseBytes(containerBytes);
      final rootfiles = containerDoc.documentElement.descendantsByName(
        'rootfile',
        namespaceUri: _nsContainer,
        caseInsensitive: false,
      );
      final candidateRootfiles = rootfiles.isNotEmpty
          ? rootfiles
          : containerDoc.documentElement
              .descendantsByName('rootfile', caseInsensitive: true);
      if (candidateRootfiles.isEmpty) {
        throw const BookContentException('No <rootfile> found in container.xml');
      }
      final opfRootfile = candidateRootfiles.firstWhere(
        (el) =>
            el.getAttribute('media-type') == 'application/oebps-package+xml',
        orElse: () => candidateRootfiles.first,
      );
      final rawOpfPath = opfRootfile.getAttribute('full-path');
      if (rawOpfPath == null || rawOpfPath.trim().isEmpty) {
        throw const BookContentException('container.xml rootfile missing full-path');
      }
      final opfPath = _normalizeZipPath(rawOpfPath);
      final opfBytes = _readEntryBytes(entries, opfPath);
      if (opfBytes == null) {
        throw BookContentException('Missing OPF package document: $opfPath');
      }
      final opfDoc = XmlDoc.parseBytes(opfBytes);
      final packageEl = opfDoc.documentElement;

      // Check encryption.xml for non-font encrypted content.
      final encryptedContentHrefs = _parseEncryptedContentUris(entries);

      // Parse manifest.
      final manifestEl =
          packageEl.firstChildElementInsensitive('manifest');
      final manifest = <_ManifestItem>[];
      final manifestById = <String, _ManifestItem>{};
      final manifestByHref = <String, _ManifestItem>{};
      if (manifestEl != null) {
        for (final itemEl in manifestEl.childElements) {
          if (itemEl.localName.toLowerCase() != 'item') continue;
          final id = itemEl.getAttribute('id') ?? '';
          final rawHref = itemEl.getAttribute('href') ?? '';
          final mediaType = itemEl.getAttribute('media-type') ?? '';
          final propsRaw = itemEl.getAttribute('properties');
          if (id.isEmpty || rawHref.isEmpty) continue;
          final href = _resolveZipPath(rawHref, opfPath);
          final item = _ManifestItem(
            id: id,
            href: href,
            mediaType: mediaType,
            properties: propsRaw == null || propsRaw.trim().isEmpty
                ? const []
                : propsRaw.trim().split(RegExp(r'\s+')),
          );
          manifest.add(item);
          manifestById[id] = item;
          manifestByHref[href] = item;
        }
      }

      // Parse guide.
      final guideRefs = <_GuideRef>[];
      final guideEl = packageEl.firstChildElementInsensitive('guide');
      if (guideEl != null) {
        for (final refEl in guideEl.childElements) {
          if (refEl.localName.toLowerCase() != 'reference') continue;
          final rawHref = refEl.getAttribute('href') ?? '';
          if (rawHref.isEmpty) continue;
          final typeRaw = refEl.getAttribute('type') ?? '';
          guideRefs.add(
            _GuideRef(
              types: typeRaw.trim().split(RegExp(r'\s+')),
              href: _resolveZipPath(rawHref, opfPath),
              title: refEl.getAttribute('title'),
            ),
          );
        }
      }

      // Parse spine and compute exact EPUB CFIs matching `epub.js`.
      final spineEl = packageEl.firstChildElementInsensitive('spine');
      if (spineEl == null) {
        throw const BookContentException('OPF package document missing <spine>');
      }
      final itemrefs = spineEl.childElements
          .where((el) => el.localName.toLowerCase() == 'itemref')
          .toList();
      final spineCfis = EpubCfiBuilder.fromElements(itemrefs, root: packageEl);

      // Parse TOC (EPUB3 nav first, falling back to EPUB2 NCX).
      final navItem = manifest.cast<_ManifestItem?>().firstWhere(
            (item) => item!.properties.contains('nav'),
            orElse: () => null,
          );
      final tocAttr = spineEl.getAttribute('toc');
      final ncxItem = (tocAttr != null ? manifestById[tocAttr] : null) ??
          manifest.cast<_ManifestItem?>().firstWhere(
                (item) => item!.mediaType == _mimeNcx,
                orElse: () => null,
              );

      List<TocItem> toc = const [];
      if (navItem != null) {
        final navBytes = _readEntryBytes(entries, navItem.href);
        if (navBytes != null) {
          try {
            final navDoc = XmlDoc.parseBytes(navBytes);
            toc = _parseNav(navDoc, navItem.href);
          } catch (_) {
            // Fall through to NCX if nav XHTML cannot be parsed strictly.
            final htmlDoc = XmlDoc.parseXhtmlOrHtml(
              decodeXmlBytes(navBytes).text,
            );
            toc = _parseNav(htmlDoc, navItem.href);
          }
        }
      }
      if (toc.isEmpty && ncxItem != null) {
        final ncxBytes = _readEntryBytes(entries, ncxItem.href);
        if (ncxBytes != null) {
          try {
            final ncxDoc = XmlDoc.parseBytes(ncxBytes);
            toc = _parseNcx(ncxDoc, ncxItem.href);
          } catch (_) {
            // Leave empty TOC if NCX is broken.
          }
        }
      }

      final tocTitlesByHref = <String, String>{};
      void indexTocTitles(List<TocItem> items) {
        for (final item in items) {
          final baseHref = _stripFragment(item.href);
          if (baseHref.isNotEmpty &&
              item.label.trim().isNotEmpty &&
              !tocTitlesByHref.containsKey(baseHref)) {
            tocTitlesByHref[baseHref] = item.label.trim();
          }
          indexTocTitles(item.subitems);
        }
      }

      indexTocTitles(toc);

      final spine = <SpineSectionInfo>[];
      final hrefToSpineIndex = <String, int>{};
      for (var i = 0; i < itemrefs.length; i++) {
        final itemref = itemrefs[i];
        final idref = itemref.getAttribute('idref');
        if (idref == null) continue;
        final item = manifestById[idref];
        if (item == null) continue;
        final linearAttr = itemref.getAttribute('linear')?.trim().toLowerCase();
        final entry = entries[item.href];
        final spineIndex = spine.length;
        final title = tocTitlesByHref[item.href] ??
            p.basenameWithoutExtension(item.href);
        final cfi = i < spineCfis.length
            ? spineCfis[i]
            : EpubCfiBuilder.fromSpineIndex(spineIndex);
        spine.add(
          SpineSectionInfo(
            index: spineIndex,
            href: item.href,
            title: title,
            linear: linearAttr != 'no',
            cfi: cfi,
            size: entry?.size ?? 0,
          ),
        );
        hrefToSpineIndex[item.href] = spineIndex;
        hrefToSpineIndex[_safeDecodeUri(item.href)] = spineIndex;
      }

      // Extract metadata + cover image bytes.
      final coverData = _extractCover(
        entries: entries,
        packageEl: packageEl,
        manifest: manifest,
        manifestById: manifestById,
        manifestByHref: manifestByHref,
        guideRefs: guideRefs,
      );
      final metadata = _parseMetadata(
        packageEl,
        coverBytes: coverData?.$1,
        coverMediaType: coverData?.$2,
      );

      return EpubDocumentParser._(
        filePath: filePath,
        metadata: metadata,
        toc: toc,
        spine: spine,
        encryptedContentHrefs: encryptedContentHrefs,
        hrefToSpineIndex: hrefToSpineIndex,
      );
    });
  }

  @override
  Future<RawChapterSection> readSection(int spineIndex) async {
    if (spineIndex < 0 || spineIndex >= spine.length) {
      throw RangeError.range(spineIndex, 0, spine.length - 1, 'spineIndex');
    }
    final info = spine[spineIndex];
    if (_encryptedContentHrefs.contains(info.href)) {
      throw BookContentException(
        'Encrypted EPUB chapter is not supported: ${info.href}',
      );
    }
    return _withArchive(filePath, (entries) {
      final bytes = _readEntryBytes(entries, info.href);
      if (bytes == null) {
        throw BookContentException('Missing EPUB spine entry: ${info.href}');
      }
      final decoded = decodeXmlBytes(bytes);
      return RawChapterSection(
        spineIndex: info.index,
        href: info.href,
        title: info.title,
        markup: decoded.text,
        linear: info.linear,
        cfi: info.cfi,
        byteSize: bytes.length,
      );
    });
  }

  @override
  int? resolveHref(String href) {
    final normalized = _normalizeZipPath(_stripFragment(href));
    return _hrefToSpineIndex[normalized] ??
        _hrefToSpineIndex[_safeDecodeUri(normalized)];
  }

  @override
  Future<void> close() async {}

  /// Opens the archive temporarily for a batch operation (e.g. full-book
  /// streaming search) so the ZIP central directory is decoded only once while
  /// each chapter entry is still decompressed one at a time.
  Future<void> withBatchReader(
    void Function(RawChapterSection Function(int spineIndex) readOne) action,
  ) async {
    await _withArchive(filePath, (entries) {
      action((spineIndex) {
        final info = spine[spineIndex];
        if (_encryptedContentHrefs.contains(info.href)) {
          throw BookContentException(
            'Encrypted EPUB chapter is not supported: ${info.href}',
          );
        }
        final bytes = _readEntryBytes(entries, info.href);
        if (bytes == null) {
          return RawChapterSection(
            spineIndex: info.index,
            href: info.href,
            title: info.title,
            markup: '',
            linear: info.linear,
            cfi: info.cfi,
          );
        }
        final decoded = decodeXmlBytes(bytes);
        return RawChapterSection(
          spineIndex: info.index,
          href: info.href,
          title: info.title,
          markup: decoded.text,
          linear: info.linear,
          cfi: info.cfi,
          byteSize: bytes.length,
        );
      });
    });
  }

  static Future<T> _withArchive<T>(
    String filePath,
    T Function(Map<String, ArchiveFile> entries) action,
  ) async {
    final input = InputFileStream(filePath);
    try {
      final archive = ZipDecoder().decodeBuffer(input, verify: false);
      final entries = <String, ArchiveFile>{};
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final normalized = _normalizeZipPath(file.name);
        entries[normalized] = file;
        final decoded = _safeDecodeUri(normalized);
        if (decoded != normalized) {
          entries.putIfAbsent(decoded, () => file);
        }
      }
      return action(entries);
    } catch (e) {
      if (e is BookContentException) rethrow;
      throw BookContentException('Failed to read EPUB archive: $filePath', cause: e);
    } finally {
      input.closeSync();
    }
  }

  static Uint8List? _readEntryBytes(
    Map<String, ArchiveFile> entries,
    String rawPath,
  ) {
    final normalized = _normalizeZipPath(rawPath);
    final entry = entries[normalized] ?? entries[_safeDecodeUri(normalized)];
    if (entry == null) return null;
    final content = entry.content;
    if (content is Uint8List) return content;
    if (content is List<int>) return Uint8List.fromList(content);
    return null;
  }

  static Set<String> _parseEncryptedContentUris(
    Map<String, ArchiveFile> entries,
  ) {
    final bytes = _readEntryBytes(entries, 'META-INF/encryption.xml');
    if (bytes == null) return const {};
    try {
      final doc = XmlDoc.parseBytes(bytes);
      final uris = <String>{};
      for (final dataEl in doc.documentElement.descendantsByName(
        'EncryptedData',
        namespaceUri: _nsEnc,
        caseInsensitive: false,
      )) {
        final algo = dataEl
            .firstDescendantByName('EncryptionMethod', caseInsensitive: true)
            ?.getAttribute('Algorithm');
        if (algo != null && _fontObfuscationAlgorithms.contains(algo)) {
          continue;
        }
        final uri = dataEl
            .firstDescendantByName('CipherReference', caseInsensitive: true)
            ?.getAttribute('URI');
        if (uri != null && uri.isNotEmpty) {
          uris.add(_normalizeZipPath(uri));
        }
      }
      return uris;
    } catch (_) {
      return const {};
    }
  }

  static ParsedBookMetadata _parseMetadata(
    XmlEl packageEl, {
    Uint8List? coverBytes,
    String? coverMediaType,
  }) {
    final metaEl = packageEl.firstChildElementInsensitive('metadata');
    if (metaEl == null) {
      return ParsedBookMetadata(
        format: BookFormat.epub,
        title: 'Unknown',
        coverBytes: coverBytes,
        coverMediaType: coverMediaType,
      );
    }

    final children = metaEl.childElements.toList();
    final refinesById = <String, List<XmlEl>>{};
    for (final el in children) {
      final refines = el.getAttribute('refines');
      if (refines != null && refines.startsWith('#')) {
        final targetId = refines.substring(1);
        refinesById.putIfAbsent(targetId, () => []).add(el);
      }
    }

    String? findRefined(XmlEl el, String propertyName) {
      final id = el.id;
      if (id == null) return null;
      final list = refinesById[id];
      if (list == null) return null;
      for (final ref in list) {
        if (ref.getAttribute('property') == propertyName) {
          final text = normalizeWhitespace(ref.textContent);
          if (text.isNotEmpty) return text;
        }
      }
      return null;
    }

    List<XmlEl> dcElements(String localName) => children
        .where(
          (el) =>
              el.localName.toLowerCase() == localName &&
              (el.namespaceUri == _nsDc ||
                  el.prefix == 'dc' ||
                  el.namespaceUri == null),
        )
        .toList();

    final titles = dcElements('title');
    String title = 'Unknown';
    String? subtitle;
    String? sortAs;
    if (titles.isNotEmpty) {
      title = normalizeWhitespace(titles.first.textContent);
      sortAs = findRefined(titles.first, 'file-as');
      for (final t in titles) {
        if (findRefined(t, 'title-type') == 'subtitle') {
          subtitle = normalizeWhitespace(t.textContent);
          break;
        }
      }
    }
    if (title.isEmpty) title = 'Unknown';

    final authors = <String>[];
    final contributors = <String>[];
    final translators = <String>[];
    void addPerson(XmlEl el, String defaultBucket) {
      final name = normalizeWhitespace(el.textContent);
      if (name.isEmpty) return;
      final role = findRefined(el, 'role') ??
          el.getAttributeNs(_nsOpf, 'role') ??
          el.getAttribute('opf:role');
      final mapped = role == null ? defaultBucket : (_relatorRoles[role] ?? defaultBucket);
      switch (mapped) {
        case 'author':
          authors.add(name);
        case 'translator':
          translators.add(name);
        case 'contributor':
          contributors.add(name);
        default:
          contributors.add(name);
      }
    }

    for (final creator in dcElements('creator')) {
      addPerson(creator, 'author');
    }
    for (final contributor in dcElements('contributor')) {
      addPerson(contributor, 'contributor');
    }

    final uniqueIdAttr = packageEl.getAttribute('unique-identifier');
    String? identifier;
    final identifiers = dcElements('identifier');
    if (uniqueIdAttr != null) {
      for (final el in identifiers) {
        if (el.id == uniqueIdAttr) {
          identifier = normalizeWhitespace(el.textContent);
          break;
        }
      }
    }
    if ((identifier == null || identifier.isEmpty) && identifiers.isNotEmpty) {
      identifier = normalizeWhitespace(identifiers.first.textContent);
    }

    String? firstDc(String name) {
      final list = dcElements(name);
      if (list.isEmpty) return null;
      final text = normalizeWhitespace(list.first.textContent);
      return text.isEmpty ? null : text;
    }

    String? modified;
    for (final el in children) {
      if (el.localName == 'meta' &&
          el.getAttribute('property') == 'dcterms:modified') {
        final text = normalizeWhitespace(el.textContent);
        if (text.isNotEmpty) modified = text;
        break;
      }
    }

    final languages = dcElements('language')
        .map((e) => normalizeWhitespace(e.textContent))
        .where((s) => s.isNotEmpty)
        .toList();
    final subjects = dcElements('subject')
        .map((e) => normalizeWhitespace(e.textContent))
        .where((s) => s.isNotEmpty)
        .toList();

    return ParsedBookMetadata(
      format: BookFormat.epub,
      title: title,
      subtitle: subtitle,
      sortAs: sortAs,
      authors: authors,
      contributors: contributors,
      translators: translators,
      publisher: firstDc('publisher'),
      description: firstDc('description'),
      languages: languages,
      identifier: identifier?.isEmpty == true ? null : identifier,
      published: firstDc('date'),
      modified: modified,
      subjects: subjects,
      rights: firstDc('rights'),
      coverBytes: coverBytes,
      coverMediaType: coverMediaType,
    );
  }

  static (Uint8List, String)? _extractCover({
    required Map<String, ArchiveFile> entries,
    required XmlEl packageEl,
    required List<_ManifestItem> manifest,
    required Map<String, _ManifestItem> manifestById,
    required Map<String, _ManifestItem> manifestByHref,
    required List<_GuideRef> guideRefs,
  }) {
    _ManifestItem? findCoverCandidate() {
      // 1. EPUB3 cover-image property
      for (final item in manifest) {
        if (item.properties.contains('cover-image')) return item;
      }
      // 2. EPUB2 <meta name="cover" content="...">
      final metaEl = packageEl.firstChildElementInsensitive('metadata');
      if (metaEl != null) {
        for (final el in metaEl.childElements) {
          if (el.localName.toLowerCase() == 'meta' &&
              el.getAttribute('name') == 'cover') {
            final contentId = el.getAttribute('content');
            if (contentId != null && manifestById.containsKey(contentId)) {
              return manifestById[contentId];
            }
          }
        }
      }
      // 3. Guide cover reference
      for (final ref in guideRefs) {
        if (ref.types.contains('cover')) {
          final item = manifestByHref[_stripFragment(ref.href)];
          if (item != null) return item;
        }
      }
      // 4. Common cover IDs
      for (final item in manifest) {
        final id = item.id.toLowerCase();
        if (item.mediaType.startsWith('image/') &&
            (id == 'cover' || id == 'cover-image' || id == 'coverimage')) {
          return item;
        }
      }
      // 5. Common cover filenames
      for (final item in manifest) {
        final href = item.href.toLowerCase();
        if (item.mediaType.startsWith('image/') &&
            (href.contains('/cover.') ||
                href.contains('/cover_') ||
                href.endsWith('cover.jpg') ||
                href.endsWith('cover.png') ||
                href.endsWith('cover.jpeg') ||
                href.endsWith('cover.gif'))) {
          return item;
        }
      }
      // 6. Titlepage image
      for (final item in manifest) {
        if (item.mediaType.startsWith('image/') &&
            item.id.toLowerCase().contains('titlepage')) {
          return item;
        }
      }
      // 7. First image in manifest
      for (final item in manifest) {
        if (item.mediaType.startsWith('image/')) return item;
      }
      return null;
    }

    final candidate = findCoverCandidate();
    if (candidate != null && !candidate.mediaType.contains('html')) {
      final bytes = _readEntryBytes(entries, candidate.href);
      if (bytes != null && bytes.isNotEmpty) {
        final mime = candidate.mediaType.isNotEmpty
            ? candidate.mediaType
            : inferImageMediaType(bytes, fallbackPath: candidate.href);
        return (bytes, mime);
      }
    }

    // If cover candidate is an XHTML cover page, extract <img> or SVG <image>.
    if (candidate != null && candidate.mediaType.contains('html')) {
      final pageBytes = _readEntryBytes(entries, candidate.href);
      if (pageBytes != null) {
        final doc = XmlDoc.parseXhtmlOrHtml(decodeXmlBytes(pageBytes).text);
        final img = doc.documentElement
            .firstDescendantByName('img', caseInsensitive: true);
        final imgSrc = img?.getAttribute('src');
        if (imgSrc != null && imgSrc.isNotEmpty) {
          final imgHref = _resolveZipPath(imgSrc, candidate.href);
          final imgBytes = _readEntryBytes(entries, imgHref);
          if (imgBytes != null && imgBytes.isNotEmpty) {
            final imgItem = manifestByHref[imgHref];
            final mime = imgItem?.mediaType ??
                inferImageMediaType(imgBytes, fallbackPath: imgHref);
            return (imgBytes, mime);
          }
        }
        final svgImage = doc.documentElement
            .firstDescendantByName('image', caseInsensitive: true);
        final svgHref = svgImage?.getAttribute('href') ??
            svgImage?.getAttributeNs(_nsXlink, 'href') ??
            svgImage?.getAttribute('xlink:href');
        if (svgHref != null && svgHref.isNotEmpty) {
          final imgHref = _resolveZipPath(svgHref, candidate.href);
          final imgBytes = _readEntryBytes(entries, imgHref);
          if (imgBytes != null && imgBytes.isNotEmpty) {
            final imgItem = manifestByHref[imgHref];
            final mime = imgItem?.mediaType ??
                inferImageMediaType(imgBytes, fallbackPath: imgHref);
            return (imgBytes, mime);
          }
        }
      }
    }

    // Fallback well-known paths outside manifest (e.g. Apple Books).
    const fallbacks = [
      'iTunesArtwork',
      'cover.jpg',
      'cover.jpeg',
      'cover.png',
      'cover.gif',
    ];
    for (final fallback in fallbacks) {
      final bytes = _readEntryBytes(entries, fallback);
      if (bytes != null && bytes.isNotEmpty) {
        return (bytes, inferImageMediaType(bytes, fallbackPath: fallback));
      }
    }
    return null;
  }

  static List<TocItem> _parseNav(XmlDoc doc, String navPath) {
    final navElements = doc.documentElement
        .descendantsByName('nav', caseInsensitive: true);
    XmlEl? tocNav;
    for (final nav in navElements) {
      final typeAttr = nav.getAttributeNs(_nsEpub, 'type') ??
          nav.getAttribute('epub:type') ??
          '';
      if (typeAttr.split(RegExp(r'\s+')).contains('toc')) {
        tocNav = nav;
        break;
      }
    }
    tocNav ??= navElements.isNotEmpty ? navElements.first : null;
    if (tocNav == null) return const [];

    final ol = tocNav.firstChildElementInsensitive('ol');
    if (ol == null) return const [];

    var counter = 0;
    List<TocItem> parseOl(XmlEl olEl, int level) {
      final items = <TocItem>[];
      for (final li in olEl.childElementsByName('li', caseInsensitive: true)) {
        final linkOrSpan = li.firstChildElementInsensitive('a') ??
            li.firstChildElementInsensitive('span');
        final rawHref = linkOrSpan?.getAttribute('href');
        final label = normalizeWhitespace(linkOrSpan?.textContent).isNotEmpty
            ? normalizeWhitespace(linkOrSpan?.textContent)
            : (linkOrSpan?.getAttribute('title') ?? '');
        final resolvedHref = rawHref == null || rawHref.isEmpty
            ? ''
            : _resolveZipPathWithFragment(rawHref, navPath);
        final nestedOl = li.firstChildElementInsensitive('ol');
        final currentId = (counter++).toString();
        final subitems =
            nestedOl != null ? parseOl(nestedOl, level + 1) : const <TocItem>[];
        items.add(
          TocItem(
            id: currentId,
            href: resolvedHref,
            label: label,
            level: level,
            startPage: 0,
            startPercentage: 0,
            subitems: subitems,
          ),
        );
      }
      return items;
    }

    return parseOl(ol, 0);
  }

  static List<TocItem> _parseNcx(XmlDoc doc, String ncxPath) {
    final navMap = doc.documentElement.firstChildElementInsensitive('navMap');
    if (navMap == null) return const [];

    var counter = 0;
    List<TocItem> parsePoints(XmlEl parent, int level) {
      final items = <TocItem>[];
      for (final np
          in parent.childElementsByName('navPoint', caseInsensitive: true)) {
        final labelEl = np.firstChildElementInsensitive('navLabel');
        final contentEl = np.firstChildElementInsensitive('content');
        final label = normalizeWhitespace(labelEl?.textContent);
        final rawSrc = contentEl?.getAttribute('src');
        final href = rawSrc == null || rawSrc.isEmpty
            ? ''
            : _resolveZipPathWithFragment(rawSrc, ncxPath);
        final id = np.getAttribute('id') ?? (counter++).toString();
        final subitems = parsePoints(np, level + 1);
        items.add(
          TocItem(
            id: id,
            href: href,
            label: label,
            level: level,
            startPage: 0,
            startPercentage: 0,
            subitems: subitems,
          ),
        );
      }
      return items;
    }

    return parsePoints(navMap, 0);
  }

  static String _resolveZipPath(String rawHref, String basePath) {
    final stripped = _stripFragment(rawHref);
    final sanitized = stripped
        .replaceAll(RegExp(r'%2c', caseSensitive: false), ',')
        .replaceAll(RegExp(r'%3a', caseSensitive: false), ':');
    final queryIdx = sanitized.indexOf('?');
    final withoutQuery = queryIdx >= 0 ? sanitized.substring(0, queryIdx) : sanitized;
    final dir = p.posix.dirname(_normalizeZipPath(basePath));
    final joined = (dir == '.' || withoutQuery.startsWith('/'))
        ? withoutQuery
        : p.posix.join(dir, withoutQuery);
    return _normalizeZipPath(_safeDecodeUri(joined));
  }

  static String _resolveZipPathWithFragment(String rawHref, String basePath) {
    final hashIdx = rawHref.indexOf('#');
    if (hashIdx < 0) return _resolveZipPath(rawHref, basePath);
    final pathPart = rawHref.substring(0, hashIdx);
    final fragPart = rawHref.substring(hashIdx + 1);
    final resolvedPath =
        pathPart.isEmpty ? _normalizeZipPath(basePath) : _resolveZipPath(pathPart, basePath);
    return fragPart.isEmpty ? resolvedPath : '$resolvedPath#$fragPart';
  }

  static String _normalizeZipPath(String raw) {
    var normalized = raw.replaceAll('\\', '/').trim();
    while (normalized.startsWith('/')) {
      normalized = normalized.substring(1);
    }
    normalized = p.posix.normalize(normalized);
    if (normalized.startsWith('./')) {
      normalized = normalized.substring(2);
    }
    return normalized;
  }

  static String _stripFragment(String href) {
    final idx = href.indexOf('#');
    return idx >= 0 ? href.substring(0, idx) : href;
  }

  static String _safeDecodeUri(String value) {
    if (!value.contains('%')) return value;
    try {
      return Uri.decodeFull(value);
    } catch (_) {
      return value;
    }
  }
}
