import 'package:anx_reader/service/book_content/epub_cfi_builder.dart';
import 'package:anx_reader/service/book_content/models.dart';
import 'package:anx_reader/service/book_content/sentence_segmenter.dart';
import 'package:anx_reader/service/book_content/xml_dom.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SentenceSegmenter', () {
    const segmenter = SentenceSegmenter();

    test('segments mixed CJK and English with closing quotes', () {
      const html = '''<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
  <head><title>Ch 1</title></head>
  <body>
    <p>你好世界。He said, "Good morning!" 他笑着说：“真不错！”然后转身离开了。</p>
  </body>
</html>''';

      final units = segmenter.segmentMarkup(
        html,
        spineIndex: 0,
        chapterTitle: 'Chapter 1',
      );
      expect(
        units.map((u) => u.text).toList(),
        [
          '你好世界。',
          'He said, "Good morning!"',
          '他笑着说：“真不错！”',
          '然后转身离开了。',
        ],
      );
      expect(units.first.spineIndex, 0);
      expect(units.first.chapterTitle, 'Chapter 1');
      expect(units.map((u) => u.sentenceIndex).toList(), [0, 1, 2, 3]);
      for (var i = 1; i < units.length; i++) {
        expect(units[i].charOffset, greaterThan(units[i - 1].charOffset));
      }
      for (final unit in units) {
        expect(EpubCfiBuilder.isCfi(unit.cfi!), isTrue);
        expect(unit.contextHash, hasLength(16));
      }
    });

    test('handles abbreviations, initials, decimals, and ellipsis', () {
      const html = '''<html><body>
<p>Mr. Smith met Dr. J. K. Rowling at 3.14 p.m. yesterday. Wait... really? Yes, e.g. cats and dogs.</p>
<p>Mrs. Jones earned her Ph.D. degree in the U.S. last year.</p>
</body></html>''';

      final units = segmenter.segmentMarkup(
        html,
        spineIndex: 1,
        chapterTitle: 'Abbreviations',
      );
      expect(
        units.map((u) => u.text).toList(),
        [
          'Mr. Smith met Dr. J. K. Rowling at 3.14 p.m. yesterday.',
          'Wait... really?',
          'Yes, e.g. cats and dogs.',
          'Mrs. Jones earned her Ph.D. degree in the U.S. last year.',
        ],
      );
    });

    test('skips footnote anchors while keeping external links and valid CFIs',
        () {
      const html = '''<?xml version="1.0" encoding="utf-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
  <head/>
  <body>
    <p><a href="#fn1">[1]</a>Alpha<a epub:type="noteref" href="notes.xhtml#n2">2</a> beta<a role="doc-noteref" href="kindle:pos:fid:0001:off:0000">*</a>. Visit <a href="https://example.com">our site</a>!</p>
  </body>
</html>''';

      final units = segmenter.segmentMarkup(
        html,
        spineIndex: 2,
        chapterTitle: 'Footnotes',
      );
      expect(
        units.map((u) => u.text).toList(),
        [
          'Alpha beta.',
          'Visit our site!',
        ],
      );
      // The first text node after <a href="#fn1"> is step /3 (<a> occupies /2).
      expect(units.first.cfi, startsWith('epubcfi(/6/6!/4/2,/3:0,'));
    });

    test('returns empty list for empty, whitespace, or script-only chapters',
        () {
      expect(segmenter.segmentMarkup('', spineIndex: 0, chapterTitle: ''), isEmpty);
      expect(
        segmenter.segmentMarkup(
          '<html><head><title>Hidden</title><style>p{}</style></head>'
          '<body>   <script>var x = "hello.";</script>  </body></html>',
          spineIndex: 0,
          chapterTitle: 'Empty',
        ),
        isEmpty,
      );
    });

    test('splits ultra-long paragraphs gracefully without dropping text', () {
      const shortSegmenter = SentenceSegmenter(maxSegmentLength: 80);
      final longClause =
          'This is a very long sentence with many clauses, separated by commas, '
          'that continues well beyond the configured threshold; and keeps going '
          'until finally reaching the end of the paragraph.';
      final cjkNoPunct = '甲' * 190;
      final html = '<html><body><p>$longClause</p><p>$cjkNoPunct</p></body></html>';

      final units = shortSegmenter.segmentMarkup(
        html,
        spineIndex: 0,
        chapterTitle: 'Long',
      );
      expect(units.length, greaterThanOrEqualTo(5));
      for (final unit in units) {
        expect(unit.text.length, lessThanOrEqualTo(80));
        expect(unit.cfi, isNotNull);
      }
      final joinedCjk = units
          .where((u) => u.text.startsWith('甲'))
          .map((u) => u.text)
          .join();
      expect(joinedCjk.length, 190);
    });

    test('contextHash is deterministic and ignores case/whitespace/outer punct',
        () {
      final h1 = TtsSentenceUnit.computeContextHash('  "Hello,   World!" ');
      final h2 = TtsSentenceUnit.computeContextHash('hello, world');
      expect(h1, h2);
      expect(h1, hasLength(16));
    });

    test('preserves CJK closing brackets after terminators', () {
      const html = '<html><body><p>他说：「你来了。」『太好了！』结束。</p></body></html>';
      final units = segmenter.segmentMarkup(
        html,
        spineIndex: 0,
        chapterTitle: 'Quotes',
      );
      expect(
        units.map((u) => u.text).toList(),
        [
          '他说：「你来了。」',
          '『太好了！』',
          '结束。',
        ],
      );
    });

    test('plain text extraction separates blocks and skips scripts/styles', () {
      final doc = XmlDoc.parseXhtmlOrHtml(
        '<html><head><title>T</title><style>.x{}</style></head>'
        '<body><h1>Title</h1><p>Para 1.<br/>Line 2.</p><script>x()</script><p>Para 2.</p></body></html>',
      );
      expect(
        SentenceSegmenter.extractPlainText(doc),
        'Title\nPara 1.\nLine 2.\nPara 2.',
      );
    });

    test(
        'CRLF and CR XHTML produce identical CFI offsets that resolve cleanly against an LF DOM (Chromium parity)',
        () {
      const lfXhtml = '<?xml version="1.0" encoding="utf-8"?>\n'
          '<html xmlns="http://www.w3.org/1999/xhtml">\n'
          '  <head><title>CRLF Test</title></head>\n'
          '  <body>\n'
          '    <p>One.\nTwo.\nThree.</p>\n'
          '    <p>First line\nsecond line. Fourth.</p>\n'
          '  </body>\n'
          '</html>\n';
      final crlfXhtml = lfXhtml.replaceAll('\n', '\r\n');
      final crXhtml = lfXhtml.replaceAll('\n', '\r');

      final lfUnits = segmenter.segmentMarkup(
        lfXhtml,
        spineIndex: 0,
        chapterTitle: 'CRLF Test',
      );
      final crlfUnits = segmenter.segmentMarkup(
        crlfXhtml,
        spineIndex: 0,
        chapterTitle: 'CRLF Test',
      );
      final crUnits = segmenter.segmentMarkup(
        crXhtml,
        spineIndex: 0,
        chapterTitle: 'CRLF Test',
      );

      expect(
        lfUnits.map((u) => u.text).toList(),
        ['One.', 'Two.', 'Three.', 'First line', 'second line.', 'Fourth.'],
      );
      expect(crlfUnits, lfUnits);
      expect(crUnits, lfUnits);

      // HTML5 fallback parser (preferHtml: true) must also agree across CRLF/LF.
      final html5CrlfUnits = segmenter.segmentMarkup(
        crlfXhtml,
        spineIndex: 0,
        chapterTitle: 'CRLF Test',
        preferHtml: true,
      );
      expect(html5CrlfUnits, lfUnits);

      // Verify every CFI produced from CRLF XHTML resolves on an LF-normalized
      // DOM (matching Chromium's XML/HTML parser) to the exact sentence text
      // without off-by-one drift ("wo.\n") or out-of-range end offsets.
      final chromiumLikeDom = XmlDoc.parse(lfXhtml);
      for (final unit in crlfUnits) {
        final startCfi = EpubCfiBuilder.parse(EpubCfiBuilder.collapse(unit.cfi!));
        final endCfi = EpubCfiBuilder.parse(
          EpubCfiBuilder.collapse(unit.cfi!, toEnd: true),
        );
        final startResolved = EpubCfiBuilder.resolveNode(
          chromiumLikeDom.documentElement,
          startCfi.segments!.last,
        );
        final endResolved = EpubCfiBuilder.resolveNode(
          chromiumLikeDom.documentElement,
          endCfi.segments!.last,
        );
        expect(startResolved.node, isA<XmlText>());
        expect(endResolved.node, isA<XmlText>());
        expect(identical(startResolved.node, endResolved.node), isTrue);

        final nodeText = (startResolved.node as XmlText).value;
        final startOff = startResolved.offset!;
        final endOff = endResolved.offset!;
        expect(startOff, greaterThanOrEqualTo(0));
        expect(endOff, lessThanOrEqualTo(nodeText.length));
        expect(nodeText.substring(startOff, endOff), unit.text);
      }

      // Per XML 1.0 §2.11, explicit numeric character references like &#13;
      // are decoded after EOL normalization and therefore preserved.
      final charRefDoc = XmlDoc.parse('<root>A\r\n&#13;B</root>');
      expect(charRefDoc.documentElement.textContent, 'A\n\rB');

      // CRLF mixed with XML comments, entities, inline elements, and emoji
      // surrogate pairs resolves identically against an LF-normalized DOM.
      const complexLf = '<?xml version="1.0" encoding="utf-8"?>\n'
          '<html xmlns="http://www.w3.org/1999/xhtml"><head/><body>\n'
          '  <p>A &amp; B.\n<!-- split\ncomment -->&#x1F600; Two.\n<em>Three.</em></p>\n'
          '</body></html>';
      final complexCrlf = complexLf.replaceAll('\n', '\r\n');
      final complexLfUnits = segmenter.segmentMarkup(
        complexLf,
        spineIndex: 0,
        chapterTitle: 'Complex',
      );
      final complexCrlfUnits = segmenter.segmentMarkup(
        complexCrlf,
        spineIndex: 0,
        chapterTitle: 'Complex',
      );
      expect(complexCrlfUnits, complexLfUnits);
      expect(
        complexCrlfUnits.map((u) => u.text).toList(),
        ['A & B.', '😀 Two.', 'Three.'],
      );
      final complexDom = XmlDoc.parse(complexLf);
      String extractRangeText(XmlEl root, ResolvedCfiNode start, ResolvedCfiNode end) {
        final buf = StringBuffer();
        var inside = false;
        void walk(XmlNode node) {
          if (node is XmlText || node is XmlCdata) {
            final text = node.textContent;
            if (identical(node, start.node) && identical(node, end.node)) {
              buf.write(text.substring(start.offset!, end.offset!));
              return;
            }
            if (identical(node, start.node)) {
              inside = true;
              buf.write(text.substring(start.offset!));
            } else if (identical(node, end.node)) {
              buf.write(text.substring(0, end.offset!));
              inside = false;
            } else if (inside) {
              buf.write(text);
            }
          } else if (node is XmlEl) {
            for (final child in node.children) {
              walk(child);
            }
          }
        }

        walk(root);
        return buf.toString();
      }

      for (final unit in complexCrlfUnits) {
        final s = EpubCfiBuilder.resolveNode(
          complexDom.documentElement,
          EpubCfiBuilder.parse(EpubCfiBuilder.collapse(unit.cfi!)).segments!.last,
        );
        final e = EpubCfiBuilder.resolveNode(
          complexDom.documentElement,
          EpubCfiBuilder.parse(EpubCfiBuilder.collapse(unit.cfi!, toEnd: true))
              .segments!
              .last,
        );
        expect(s.node, isA<XmlText>());
        expect(e.node, isA<XmlText>());
        expect(extractRangeText(complexDom.documentElement, s, e), unit.text);
      }
    });
  });
}
