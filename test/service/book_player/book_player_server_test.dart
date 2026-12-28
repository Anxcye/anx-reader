import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/book_player/book_player_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = Server();
  late Directory dir;
  late File book;
  late HttpClient client;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    dir = await Directory.systemTemp.createTemp('anx-book');
    book = File('${dir.path}/图书 #1%.epub');
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      client = HttpClient()..findProxy = (_) => 'DIRECT';
    } finally {
      HttpOverrides.global = overrides;
    }
    await server.start();
  });
  tearDownAll(() async {
    client.close(force: true);
    await server.stop();
    await dir.delete(recursive: true);
  });

  Future<HttpClientResponse> get({String? range, String? match}) async {
    final url = Uri.parse(
        'http://127.0.0.1:${server.port}/book/${Uri.encodeComponent(book.path)}');
    final request = await client.getUrl(url);
    if (range != null) request.headers.set('Range', range);
    if (match != null) request.headers.set('If-Match', match);
    return request.close();
  }

  setUp(() async {
    await book.writeAsBytes(List.generate(10, (i) => i));
  });

  test(
      'serves full files, ignores unsupported ranges and reports missing books',
      () async {
    for (final range in [null, 'bytes=0-1,3-4', 'invalid']) {
      final response = await get(range: range);
      expect(response.statusCode, 200);
      expect(response.contentLength, 10);
      expect(await response.expand((b) => b).toList(),
          List.generate(10, (i) => i));
    }
    await book.delete();
    final missing = await get();
    expect(missing.statusCode, 404);
    await missing.drain<void>();
  });

  test(
      'reads exact, truncated, open and suffix ranges with inclusive HTTP ends',
      () async {
    for (final (range, start, end) in [
      ('0-0', 0, 0),
      ('4-7', 4, 7),
      ('7-50', 7, 9),
      ('9-', 9, 9),
      ('-3', 7, 9),
      ('-20', 0, 9),
    ]) {
      final response = await get(range: 'bytes=$range');
      expect(response.statusCode, 206);
      expect(response.headers.value('content-range'), 'bytes $start-$end/10');
      expect(response.contentLength, end - start + 1);
      expect(await response.expand((b) => b).toList(),
          [for (int i = start; i <= end; i++) i]);
    }
  });

  test('rejects unsatisfiable ranges including on an empty file', () async {
    for (final range in ['10-', '-0', '7-3']) {
      final response = await get(range: 'bytes=$range');
      expect(response.statusCode, 416);
      expect(response.headers.value('content-range'), 'bytes */10');
      await response.drain<void>();
    }
    await book.writeAsBytes([]);
    final empty = await get(range: 'bytes=0-9');
    expect(empty.statusCode, 416);
    expect(empty.headers.value('content-range'), 'bytes */0');
    await empty.drain<void>();
  });

  test('rejects outdated archive offsets after replacement', () async {
    final response = await get(range: 'bytes=0-1');
    final etag = response.headers.value('etag')!;
    await response.drain<void>();
    final next = await get(range: 'bytes=2-4', match: etag);
    expect(next.statusCode, 206);
    await next.drain<void>();
    await book.writeAsBytes([4, 5, 6]);
    final stale = await get(range: 'bytes=2-4', match: etag);
    expect(stale.statusCode, 412);
    await stale.drain<void>();
  });
}
