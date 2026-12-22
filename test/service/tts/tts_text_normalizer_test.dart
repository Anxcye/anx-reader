import 'package:anx_reader/service/tts/tts_text_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TtsTextNormalizer', () {
    test('strips URLs and footnote markers while keeping natural prose', () {
      final normalizer = TtsTextNormalizer(
        skipUrls: true,
        skipFootnotes: true,
      );
      final cleaned = normalizer.normalize(
        '这一观点[1]参考了https://example.com/paper.pdf 的研究①，很有启发（注2）。',
      );
      expect(cleaned, '这一观点参考了 的研究，很有启发。');
    });

    test('skips decorative dividers and pure punctuation lines', () {
      final normalizer = TtsTextNormalizer();
      expect(normalizer.normalize('***'), '');
      expect(normalizer.normalize('——————'), '');
      expect(normalizer.normalize('   \n\t  '), '');
    });

    test('applies literal and regex pronunciation rules safely', () {
      final normalizer = TtsTextNormalizer(
        rules: const [
          TtsPronunciationRule(
            id: '1',
            pattern: '重来',
            replacement: '虫来',
          ),
          TtsPronunciationRule(
            id: '2',
            pattern: r'第(\d+)节',
            replacement: '第 1 节',
            isRegex: true,
          ),
          // Malformed regex must be ignored gracefully
          TtsPronunciationRule(
            id: '3',
            pattern: '[unclosed',
            replacement: 'x',
            isRegex: true,
          ),
          TtsPronunciationRule(
            id: '4',
            pattern: '忽略词',
            replacement: '不该生效',
            enabled: false,
          ),
        ],
      );

      final result = normalizer.normalize('第3节：请重来一遍，忽略词保留。');
      expect(result, '第 1 节：请虫来一遍，忽略词保留。');
    });

    test('round-trips pronunciation rules JSON encoding', () {
      const rules = [
        TtsPronunciationRule(
          id: 'a',
          pattern: '长老',
          replacement: '掌老',
        ),
        TtsPronunciationRule(
          id: 'b',
          pattern: r'\d+px',
          replacement: '',
          isRegex: true,
          enabled: false,
        ),
      ];
      final encoded = TtsPronunciationRule.encodeList(rules);
      final decoded = TtsPronunciationRule.decodeList(encoded);
      expect(decoded.length, 2);
      expect(decoded[0].pattern, '长老');
      expect(decoded[1].isRegex, isTrue);
      expect(decoded[1].enabled, isFalse);
    });
  });
}
