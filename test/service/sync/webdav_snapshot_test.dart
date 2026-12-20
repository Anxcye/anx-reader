import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/sync/webdav_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const path = 'anx/database7.db';
  const live = '/dav/$path';
  const previous = [1, 2, 3];
  const next = [4, 5, 6, 7];
  late WebdavClient client;
  late File snapshot;
  late String base;
  late Map<String, List<int>> files;
  late List<String> requests;
  late String tag;
  late String failure;
  String? condition;
  String? overwrite;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    files = {live: previous};
    requests = [];
    tag = '"v1"';
    failure = '';
    condition = overwrite = null;
    final dir = await Directory.systemTemp.createTemp('anx-snapshot-');
    addTearDown(() => dir.delete(recursive: true));
    snapshot = await File('${dir.path}/test.db').writeAsBytes(next);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    base = 'http://127.0.0.1:${server.port}/dav/';
    client = WebdavClient(url: base, username: '', password: '');
    server.listen((request) async {
      final key = request.uri.path;
      final response = request.response;
      requests.add('${request.method} $key');
      final body = await request
          .fold<List<int>>([], (bytes, chunk) => bytes..addAll(chunk));
      switch (request.method) {
        case 'PUT':
          final match = request.headers.value('if-match');
          if (match != null) {
            if (failure == 'bare-race' && key == live) tag = 'newer';
            if (match != tag && failure != 'bare-ignored') {
              response.statusCode = 412;
              break;
            }
            files[key] = body;
            response.statusCode = 204;
            break;
          }
          if (request.headers.value('if-none-match') != '*') {
            response.statusCode = 400;
            break;
          }
          if (failure == 'collision') {
            files[key] = previous;
            response.statusCode = 412;
            break;
          }
          files[key] = failure == 'short' ? [0] : body;
          if (failure == 'changed') tag = '"v2"';
          response.statusCode = failure == 'full' ? 507 : 201;
        case 'PROPFIND':
          if (failure == 'forbidden' || !files.containsKey(key)) {
            response.statusCode = failure == 'forbidden' ? 403 : 404;
            break;
          }
          response.statusCode = 207;
          response.headers.contentType = ContentType('application', 'xml');
          response.write('''<D:multistatus xmlns:D="DAV:"><D:response>
<D:href>$key</D:href><D:propstat><D:prop>
<D:getcontentlength>${files[key]!.length}</D:getcontentlength>
<D:getlastmodified>Sat, 12 Dec 2026 01:00:00 GMT</D:getlastmodified>
<D:getetag>$tag</D:getetag></D:prop>
<D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response></D:multistatus>''');
        case 'MOVE':
          overwrite = request.headers.value('overwrite');
          condition = request.headers.value('if');
          final dest = Uri.parse(request.headers.value('destination')!).path;
          if (failure == 'false-success') {
            files.remove(key);
            response.statusCode = 204;
          } else if (failure.startsWith('bare')) {
            response.statusCode = 409;
          } else if (failure == 'unsupported') {
            response.statusCode = 405;
          } else if (failure == 'conflict' ||
              (files.containsKey(dest) && overwrite == 'F')) {
            response.statusCode = 412;
          } else {
            files[dest] = files.remove(key)!;
            response.statusCode = 204;
          }
        case 'DELETE':
          files.remove(key);
          response.statusCode = 204;
        default:
          response.statusCode = 405;
      }
      await response.close();
    });
  });

  tearDown(() {
    expect(requests, isNot(contains('DELETE $live')));
    if (failure != 'bare' && failure != 'bare-race') {
      expect(requests, isNot(contains('PUT $live')));
    }
  });

  test('stages a complete snapshot and conditions MOVE on the destination',
      () async {
    final old = await client.readProps(path);
    await client.uploadDatabase(snapshot.path, path, expected: old);
    expect(files, {live: next});
    expect(condition, '<$base$path> (["v1"])');
    expect(overwrite, 'T');
    expect(requests.where((r) => r.startsWith('DELETE')), isEmpty);
  });

  test('first upload can only create a new database', () async {
    files.clear();
    await client.uploadDatabase(snapshot.path, path, expected: null);
    expect(overwrite, 'F');
    expect(files, {live: next});
    await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: null),
        throwsStateError);
    expect(files, {live: next});
  });

  for (final reason in [
    'full',
    'short',
    'changed',
    'forbidden',
    'conflict',
    'unsupported',
    'false-success',
  ]) {
    test('preserves the original and removes the staged file on $reason',
        () async {
      final old = await client.readProps(path);
      failure = reason;
      await expectLater(
          client.uploadDatabase(snapshot.path, path, expected: old),
          reason == 'forbidden'
              ? throwsA(isA<DioException>())
              : throwsStateError);
      expect(files, {live: previous});
      expect(requests.any((r) => r.startsWith('MOVE ')),
          ['conflict', 'unsupported', 'false-success'].contains(reason));
    });
  }

  test('a newer database between the direction decision and upload survives',
      () async {
    final seen = await client.readProps(path);
    tag = '"v2"';
    files[live] = [9, 8, 7];
    await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: seen),
        throwsStateError);
    expect(files, {
      live: [9, 8, 7]
    });
    expect(requests.where((r) => r.startsWith('MOVE ')), isEmpty);
  });

  test('does not delete a pending file owned by another upload', () async {
    failure = 'collision';
    await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: null),
        throwsStateError);
    expect(requests.where((r) => r.startsWith('DELETE')), isEmpty);
    expect(files, hasLength(2));
  });

  test('409 with a bare ETag uses a conditional PUT after probing the stage',
      () async {
    tag = 'before';
    failure = 'bare';
    final old = await client.readProps(path);
    await client.uploadDatabase(snapshot.path, path, expected: old);
    expect(requests.where((r) => r.startsWith('PUT ')), hasLength(3));
    expect(files, {live: next});
  });

  for (final reason in ['bare-ignored', 'bare-race', 'bare-no-tag']) {
    test('409 does not clobber the original on $reason', () async {
      tag = reason == 'bare-no-tag' ? '' : 'before';
      failure = reason;
      final old = await client.readProps(path);
      await expectLater(
          client.uploadDatabase(snapshot.path, path, expected: old),
          throwsStateError);
      expect(files, {live: previous});
    });
  }

  test('only a 404 is treated as a missing file', () async {
    files.clear();
    expect(await client.readProps(path), isNull);
    failure = 'forbidden';
    await expectLater(
        client.readProps(path),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'status', 403)));
  });

  test('rejects empty snapshots before sending a request', () async {
    await snapshot.writeAsBytes([]);
    await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: null),
        throwsStateError);
    expect(requests, isEmpty);
  });
}
