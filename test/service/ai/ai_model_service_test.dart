import 'package:anx_reader/service/ai/ai_model_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Future<List<String>> fetchWith(String url, MockClientHandler handler) {
  return http.runWithClient(
    () => fetchAiModels(url: url, apiKey: 'test-key'),
    () => MockClient(handler),
  );
}

void main() {
  const base = 'https://example.org/proxy/v1';
  for (final path in [
    '',
    '/',
    '///',
    '/chat/completions',
    '/chat/completions/',
    '/models'
  ]) {
    test('discovers models from $base$path', () async {
      final models = await fetchWith('$base$path', (request) async {
        expect(request.method, 'GET');
        expect(request.url.toString(), '$base/models');
        expect(request.headers['Authorization'], 'Bearer test-key');
        return http.Response('{"data":[{"id":"z"},{"id":"a"}]}', 200);
      });
      expect(models, ['a', 'z']);
    });
  }

  test('keeps the deployment prefix and query when replacing the endpoint',
      () async {
    final models = await fetchWith('$base/chat/completions?api-version=1',
        (request) async {
      expect(request.url.toString(), '$base/models?api-version=1');
      return http.Response('{"data":["a"]}', 200);
    });
    expect(models, ['a']);
  });

  test('blank credentials do not send a discovery request', () async {
    var requests = 0;
    final result = http.runWithClient(
      () => fetchAiModels(url: base, apiKey: '   '),
      () => MockClient((_) async {
        requests++;
        return http.Response('{"data":[]}', 200);
      }),
    );
    await expectLater(result, throwsArgumentError);
    expect(requests, 0);
  });

  test('a successful empty catalog remains distinct from an error', () async {
    final models =
        await fetchWith(base, (_) async => http.Response('{"data":[]}', 200));
    expect(models, isEmpty);
  });

  test('a gateway error takes precedence over a partial catalog', () async {
    final result = fetchWith(
      base,
      (_) async => http.Response(
          '{"error":{"message":"rejected test-key"},"data":[{"id":"partial"}]}',
          200),
    );
    await expectLater(
        result,
        throwsA(isA<FormatException>().having(
          (error) => error.toString(),
          'message',
          isNot(contains('test-key')),
        )));
  });

  test('malformed records do not become selectable model IDs', () async {
    final result = fetchWith(
        base, (_) async => http.Response('{"data":[{"name":"a"}]}', 200));
    await expectLater(result, throwsFormatException);
  });
}
