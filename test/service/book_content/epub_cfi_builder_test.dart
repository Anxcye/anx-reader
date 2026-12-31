import 'package:anx_reader/service/book_content/epub_cfi_builder.dart';
import 'package:anx_reader/service/book_content/xml_dom.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EpubCfiBuilder (aligned with foliate-js/src/epubcfi.js)', () {
    test('fromSpineIndex matches CFI.fake.fromIndex', () {
      expect(EpubCfiBuilder.fromSpineIndex(0), 'epubcfi(/6/2)');
      expect(EpubCfiBuilder.fromSpineIndex(1), 'epubcfi(/6/4)');
      expect(EpubCfiBuilder.fromSpineIndex(4), 'epubcfi(/6/10)');
    });

    test('escapeCfi escapes all EPUB CFI special characters', () {
      expect(
        EpubCfiBuilder.escapeCfi('a^b[c]d(e)f,g;h=i'),
        'a^^b^[c^]d^(e^)f^,g^;h^=i',
      );
    });

    test('joinIndir mirrors foliate-js joinIndir', () {
      expect(
        EpubCfiBuilder.joinIndir(['epubcfi(/6/4)', 'epubcfi(/4/2/1:0)']),
        'epubcfi(/6/4!/4/2/1:0)',
      );
      expect(
        EpubCfiBuilder.joinIndir(['/6/2[ch1]', '/4/2,/1:0,/1:5']),
        'epubcfi(/6/2[ch1]!/4/2,/1:0,/1:5)',
      );
    });

    test('indexChildNodes inserts virtual slots and merges contiguous text', () {
      final empty = XmlEl(name: 'div', localName: 'div');
      expect(
        EpubCfiBuilder.indexChildNodes(empty),
        [CfiVirtualPosition.before, CfiVirtualPosition.after],
      );

      final twoElements = XmlEl(name: 'body', localName: 'body');
      final p1 = XmlEl(name: 'p', localName: 'p');
      final p2 = XmlEl(name: 'p', localName: 'p');
      twoElements.appendChild(XmlComment('ignored comment'));
      twoElements.appendChild(p1);
      twoElements.appendChild(p2);
      final indexed = EpubCfiBuilder.indexChildNodes(twoElements);
      expect(indexed, [
        CfiVirtualPosition.before,
        CfiVirtualPosition.first,
        p1,
        null,
        p2,
        CfiVirtualPosition.last,
        CfiVirtualPosition.after,
      ]);

      final mixed = XmlEl(name: 'p', localName: 'p');
      final t1 = XmlText('Hello ');
      final c1 = XmlCdata('world');
      final em = XmlEl(name: 'em', localName: 'em');
      mixed.appendChild(t1);
      mixed.appendChild(c1);
      mixed.appendChild(em);
      final mixedIndexed = EpubCfiBuilder.indexChildNodes(mixed);
      expect(mixedIndexed.length, 5);
      expect(mixedIndexed[0], CfiVirtualPosition.before);
      expect(mixedIndexed[1], [t1, c1]);
      expect(mixedIndexed[2], em);
      expect(mixedIndexed[3], CfiVirtualPosition.last);
      expect(mixedIndexed[4], CfiVirtualPosition.after);
    });

    test('fromElements generates golden OPF spine CFIs with ID assertions', () {
      final opf = XmlDoc.parse('''
<package xmlns="http://www.idpf.org/2007/opf" version="3.0">
  <metadata/>
  <manifest/>
  <spine>
    <itemref id="item-a" idref="a"/>
    <itemref idref="b"/>
    <itemref id="item-c" idref="c"/>
  </spine>
</package>''');
      final itemrefs = opf.documentElement.descendantsByName('itemref');
      expect(
        EpubCfiBuilder.fromElements(itemrefs, root: opf.documentElement),
        [
          'epubcfi(/6/2[item-a])',
          'epubcfi(/6/4)',
          'epubcfi(/6/6[item-c])',
        ],
      );
    });

    test('golden text, inline, footnote, and cross-paragraph range CFIs', () {
      final doc = XmlDoc.parse(
        '<html><head/><body>'
        '<p>Hello world</p>'
        '<p>Hello <em>world</em>!</p>'
        '<p><a href="#fn1">[1]</a>Hello.</p>'
        '<p id="p-4">First.</p>'
        '<p>Second.</p>'
        '</body></html>',
      );
      final root = doc.documentElement;
      final ps = doc.body!.childElementsByName('p');

      // 1. Simple text range: <p>Hello world</p> [0..5]
      final p0Text = ps[0].children.first;
      expect(
        EpubCfiBuilder.buildRangeFromNodes(
          CfiEndpoint(node: p0Text, offset: 0),
          CfiEndpoint(node: p0Text, offset: 5),
          spineIndex: 0,
          root: root,
        ),
        'epubcfi(/6/2!/4/2,/1:0,/1:5)',
      );

      // 2. Collapsed point CFI
      expect(
        EpubCfiBuilder.buildRangeFromNodes(
          CfiEndpoint(node: p0Text, offset: 0),
          CfiEndpoint(node: p0Text, offset: 0),
          spineIndex: 0,
          root: root,
        ),
        'epubcfi(/6/2!/4/2/1:0)',
      );

      // 3. Spanning inline <em>: "Hello " (index 1) to "!" (index 3)
      final p1Start = ps[1].children[0];
      final p1EmText = (ps[1].children[1] as XmlEl).children[0];
      final p1End = ps[1].children[2];
      expect(
        EpubCfiBuilder.buildRangeFromNodes(
          CfiEndpoint(node: p1Start, offset: 0),
          CfiEndpoint(node: p1End, offset: 1),
          spineIndex: 0,
          root: root,
        ),
        'epubcfi(/6/2!/4/4,/1:0,/3:1)',
      );
      expect(
        EpubCfiBuilder.buildRangeFromNodes(
          CfiEndpoint(node: p1Start, offset: 0),
          CfiEndpoint(node: p1EmText, offset: 5),
          spineIndex: 0,
          root: root,
        ),
        'epubcfi(/6/2!/4/4,/1:0,/2/1:5)',
      );

      // 4. Text after footnote <a> is step /3 (<a> occupies /2)
      final p2TextAfterAnchor = ps[2].children[1];
      expect(
        EpubCfiBuilder.buildRangeFromNodes(
          CfiEndpoint(node: p2TextAfterAnchor, offset: 0),
          CfiEndpoint(node: p2TextAfterAnchor, offset: 6),
          spineIndex: 0,
          root: root,
        ),
        'epubcfi(/6/2!/4/6,/3:0,/3:6)',
      );

      // 5. Element with ID assertion
      final p3Text = ps[3].children.first;
      expect(
        EpubCfiBuilder.buildRangeFromNodes(
          CfiEndpoint(node: p3Text, offset: 0),
          CfiEndpoint(node: p3Text, offset: 6),
          spineIndex: 0,
          root: root,
        ),
        'epubcfi(/6/2!/4/8[p-4],/1:0,/1:6)',
      );

      // 6. Cross-paragraph range
      final p4Text = ps[4].children.first;
      expect(
        EpubCfiBuilder.buildRangeFromNodes(
          CfiEndpoint(node: p3Text, offset: 0),
          CfiEndpoint(node: p4Text, offset: 7),
          spineIndex: 0,
          root: root,
        ),
        'epubcfi(/6/2!/4,/8[p-4]/1:0,/10/1:7)',
      );
    });

    test('parse, serialize, collapse, and compare match epubcfi.js semantics',
        () {
      const complex = 'epubcfi(/6/4[ch^,1]!/4/2,/1:0[pre,post;s=b],/1:12)';
      final parsed = EpubCfiBuilder.parse(complex);
      expect(parsed.isRange, isTrue);
      expect(EpubCfiBuilder.serialize(parsed), complex);
      expect(
        EpubCfiBuilder.collapse(complex),
        'epubcfi(/6/4[ch^,1]!/4/2/1:0[pre,post;s=b])',
      );
      expect(
        EpubCfiBuilder.collapse(complex, toEnd: true),
        'epubcfi(/6/4[ch^,1]!/4/2/1:12)',
      );

      expect(
        EpubCfiBuilder.compare(
          'epubcfi(/6/2!/4/2/1:5)',
          'epubcfi(/6/2!/4/2/1:10)',
        ),
        -1,
      );
      expect(
        EpubCfiBuilder.compare(
          'epubcfi(/6/4!/4/2/1:0)',
          'epubcfi(/6/2!/4/99/1:99)',
        ),
        1,
      );
      expect(
        EpubCfiBuilder.compare(
          'epubcfi(/6/2!/4/2,/1:0,/1:5)',
          'epubcfi(/6/2!/4/2,/1:0,/1:8)',
        ),
        -1,
      );
      expect(
        EpubCfiBuilder.compare(
          'epubcfi(/6/2!/4/2/1:5)',
          'epubcfi(/6/2!/4/2/1:5)',
        ),
        0,
      );
    });

    test('resolveNode round-trips point CFI including merged text chunks', () {
      final root = XmlEl(name: 'html', localName: 'html');
      final body = XmlEl(name: 'body', localName: 'body');
      final p = XmlEl(name: 'p', localName: 'p');
      final t1 = XmlText('Hello ');
      final t2 = XmlText('world!');
      p.appendChild(t1);
      p.appendChild(t2);
      body.appendChild(p);
      root.appendChild(body);

      final cfi = EpubCfiBuilder.buildFromNode(
        t2,
        offset: 3,
        root: root,
      );
      expect(cfi, 'epubcfi(/2/2/1:9)');

      final parsed = EpubCfiBuilder.parse(cfi);
      final resolved = EpubCfiBuilder.resolveNode(root, parsed.segments!.first);
      expect(identical(resolved.node, t2), isTrue);
      expect(resolved.offset, 3);
    });
  });
}
