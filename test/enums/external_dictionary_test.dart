import 'package:anx_reader/enums/external_dictionary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every Eudic family scheme builds a lookup URL', () {
    expect(
      ExternalDictionary.eudic.buildLookupUri('hello world'),
      Uri.parse('eudic://dict/hello%20world'),
    );
    expect(
      ExternalDictionary.eudic.buildLookupUri('hello world', peek: true),
      Uri.parse('eudic://peek/hello%20world'),
    );
    expect(
      ExternalDictionary.eudicFr.buildLookupUri('bonjour'),
      Uri.parse('eudic-fr://dict/bonjour'),
    );
    expect(
      ExternalDictionary.eudicDe.buildLookupUri('hallo'),
      Uri.parse('eudic-de://dict/hallo'),
    );
    expect(
      ExternalDictionary.eudicEs.buildLookupUri('hola'),
      Uri.parse('eudic-es://dict/hola'),
    );
  });

  test('disabled dictionary does not build a URL', () {
    expect(ExternalDictionary.none.isEnabled, isFalse);
    expect(ExternalDictionary.none.buildLookupUri('test'), isNull);
    expect(ExternalDictionary.eudic.isEnabled, isTrue);
  });

  test(
      'lookup preserves unicode and special characters within one path segment',
      () {
    const text = '  中/文?abc#%2F é  ';
    final uri = ExternalDictionary.eudicFr.buildLookupUri(text)!;
    expect(uri.scheme, 'eudic-fr');
    expect(uri.host, 'dict');
    expect(uri.pathSegments, [text.trim()]);
    expect(uri.hasQuery, isFalse);
    expect(uri.hasFragment, isFalse);
    expect(ExternalDictionary.eudic.buildLookupUri('  '), isNull);
    expect(ExternalDictionary.eudic.buildLookupUri('..'), isNull);
    expect(ExternalDictionary.eudic.buildLookupUri('.'), isNull);
  });

  test('unknown stored names fall back to disabled', () {
    expect(ExternalDictionary.fromName(null), ExternalDictionary.none);
    expect(ExternalDictionary.fromName('futureDictionary'),
        ExternalDictionary.none);
    expect(ExternalDictionary.fromName('eudic'), ExternalDictionary.eudic);
  });
}
