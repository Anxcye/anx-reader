import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/sync/webdav_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const path = 'anx/database7.db';
  const live = '/dav/$path';
  const parent = '/dav/anx';
  const sentinel = '$parent/keep.txt';
  const previous = [1, 2, 3];
  const next = [4, 5, 6, 7];
  late WebdavClient client;
  late File snapshot;
  late String base;
  late Map<String, List<int>> files;
  late Set<String> dirs;
  late Map<String, String> locks;
  late List<String> requests;
  late List<String?> liveConditions;
  late String tag;
  late String failure;
  late int lockId;
  late List<String?> liveIfMatch;
  late bool conditionalFallback;
  late bool bareEtag;
  late bool closeAfterCommit;
  late bool closeBeforeCommit;
  late bool readbackFlaky;
  late int livePutAttempts;
  late int liveGetFailures;
  late int stageSeq;
  late int liveSeq;
  late bool replaceAfterReadback;
  late bool propfindFlaky;
  late int livePropfindFailures;
  late Map<String, String> fileTags;
  String stageTag() => bareEtag ? 'stage' : '"stage"';
  String tagForFile(String key) => key == live
      ? tag
      : failure == 'etag-length-only'
          ? '"length-${files[key]?.length}"'
          : (fileTags[key] ?? stageTag());
  String nextStageTag() => bareEtag
      ? 'stage' + (++stageSeq).toString()
      : '"stage' + (++stageSeq).toString() + '"';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    files = {
      live: previous,
      sentinel: [99],
    };
    dirs = {parent};
    locks = {};
    requests = [];
    liveConditions = [];
    lockId = 0;
    tag = '"v1"';
    failure = '';
    liveIfMatch = [];
    conditionalFallback = false;
    bareEtag = false;
    closeAfterCommit = false;
    closeBeforeCommit = false;
    readbackFlaky = false;
    livePutAttempts = 0;
    liveGetFailures = 0;
    stageSeq = 0;
    liveSeq = 1;
    replaceAfterReadback = false;
    propfindFlaky = false;
    livePropfindFailures = 0;
    fileTags = {};
    final dir = await Directory.systemTemp.createTemp('anx-snapshot-');
    addTearDown(() => dir.delete(recursive: true));
    snapshot = await File('${dir.path}/test.db').writeAsBytes(next);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    base = 'http://127.0.0.1:${server.port}/dav';
    client = WebdavClient(url: '$base/', username: '', password: '');
    server.listen((request) async {
      final key = request.uri.path.replaceFirst(RegExp(r'/+$'), '');
      final response = request.response;
      requests.add('${request.method} $key');
      final body = await request.fold<List<int>>(
        [],
        (bytes, chunk) => bytes..addAll(chunk),
      );
      switch (request.method) {
        case 'MKCOL':
          if (failure == 'collection-collision') {
            dirs.add(key);
            files['$key/foreign'] = [88];
            response.statusCode = 405;
          } else {
            response.statusCode = dirs.add(key) ? 201 : 405;
          }
        case 'PUT':
          final ifMatch = request.headers.value('if-match');
          if (ifMatch != null) {
            if (key == live) {
              liveIfMatch.add(ifMatch);
              livePutAttempts++;
              if (ifMatch == tag && closeBeforeCommit && livePutAttempts == 1) {
                // The server drops the connection before committing anything.
                final socket = await response.detachSocket(writeHeaders: false);
                socket.destroy();
                return;
              }
              if (ifMatch == tag && closeAfterCommit) {
                // The server commits the snapshot but closes the connection
                // before the response arrives (observed with Jianguoyun).
                files[live] = body;
                tag = bareEtag
                    ? 'v' + (++liveSeq).toString()
                    : '"v' + (++liveSeq).toString() + '"';
                final socket = await response.detachSocket(writeHeaders: false);
                socket.destroy();
                return;
              }
            }
            final expectedTag = tagForFile(key);
            if (failure == 'if-match-ignored') {
              final existed = files.containsKey(key);
              files[key] = body;
              response.statusCode = existed ? 204 : 201;
            } else if (ifMatch != expectedTag &&
                !(failure == 'stale-etag-accepted' &&
                    key != live &&
                    ifMatch == stageTag())) {
              response.statusCode = 412;
            } else if (failure == 'conditional-race' && key == live) {
              files[live] = [9, 8, 7];
              response.statusCode = 412;
            } else {
              final existed = files.containsKey(key);
              files[key] = body;
              if (key == live && failure != 'etag-length-only') {
                tag = bareEtag
                    ? 'v' + (++liveSeq).toString()
                    : '"v' + (++liveSeq).toString() + '"';
              } else if (key != live && failure != 'etag-static') {
                fileTags[key] = nextStageTag();
              }
              response.statusCode = existed ? 204 : 201;
            }
          } else if (request.headers.value('if-none-match') != '*') {
            response.statusCode = 400;
          } else if (files.containsKey(key)) {
            response.statusCode = 412;
          } else if (key.endsWith('/snapshot.db') && failure == 'full') {
            files[key] = [0];
            response.statusCode = 507;
          } else {
            files[key] = key.endsWith('/snapshot.db') && failure == 'tampered'
                ? List<int>.filled(body.length, 0)
                : body;
            response.statusCode = 201;
          }
        case 'GET':
          if (readbackFlaky && key == live && liveGetFailures == 0) {
            liveGetFailures++;
            final socket = await response.detachSocket(writeHeaders: false);
            socket.destroy();
            return;
          }
          if (failure == 'keep-unexpected-child') {
            files['${key.substring(0, key.lastIndexOf('/'))}/foreign'] = [88];
          }
          final bytes = failure == 'keep-unexpected-child'
              ? [0, 0, 0, 0]
              : files[key];
          response.statusCode = bytes == null ? 404 : 200;
          if (bytes != null) response.add(bytes);
          if (replaceAfterReadback && key == live) {
            // Another writer replaces the database with different bytes of the
            // same length right after our verifying GET was served.
            replaceAfterReadback = false;
            files[live] = [8, 8, 8, 8];
            tag = '"other"';
          }
        case 'PROPFIND':
          if (propfindFlaky && key == live && livePropfindFailures == 0) {
            livePropfindFailures++;
            final socket = await response.detachSocket(writeHeaders: false);
            socket.destroy();
            return;
          }
          if (failure == 'forbidden' ||
              (!files.containsKey(key) && !dirs.contains(key))) {
            response.statusCode = failure == 'forbidden' ? 403 : 404;
            break;
          }
          response.statusCode = 207;
          response.headers.contentType = ContentType('application', 'xml');
          final depth = request.headers.value('depth');
          final paths = [
            key,
            if (dirs.contains(key) && depth == '1')
              ...files.keys.where(
                (p) =>
                    p.startsWith('$key/') &&
                    !p.substring(key.length + 1).contains('/'),
              ),
          ];
          response.write('<D:multistatus xmlns:D="DAV:">');
          for (final href in paths) {
            response.write(
              '<D:response><D:href>$href${dirs.contains(href) ? '/' : ''}'
              '</D:href><D:propstat><D:prop>'
              '<D:resourcetype>${dirs.contains(href) ? '<D:collection/>' : ''}</D:resourcetype>'
              '<D:getcontentlength>${files[href]?.length ?? 0}</D:getcontentlength>'
              '<D:getlastmodified>Sat, 12 Dec 2026 01:00:00 GMT</D:getlastmodified>'
              '<D:getetag>${tagForFile(href)}</D:getetag>'
              '</D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response>',
            );
          }
          response.write('</D:multistatus>');
        case 'LOCK':
          if (failure == 'busy-lock') {
            response.statusCode = 423;
          } else if (failure == 'jianguoyun-sim') {
            final token = '<opaquelocktoken:${++lockId}>';
            locks[key] = token;
            response.headers.set('lock-token', token);
            response.headers.set('timeout', 'Infinite');
            response.statusCode = 200;
          } else if (failure == 'no-lock' ||
              failure == 'etag-static' ||
              failure == 'etag-length-only' ||
              failure == 'stale-etag-accepted' ||
              failure == 'if-match-ignored' ||
              failure == 'conditional-race' ||
              (failure == 'no-parent-lock' && key == parent) ||
              request.headers.value('depth') != 'infinity') {
            response.statusCode = 405;
          } else {
            final token = '<opaquelocktoken:${++lockId}>';
            locks[key] = token;
            response.headers.set('lock-token', token);
            response.headers.set(
              'timeout',
              failure == 'unbounded-lock' ? 'Infinite' : 'Second-120',
            );
            response.statusCode = 200;
            if (key == parent && failure == 'newer-under-lock') {
              tag = '"v2"';
              files[live] = [9, 8, 7];
            }
          }
        case 'UNLOCK':
          response.statusCode =
              locks[key] == request.headers.value('lock-token') ? 204 : 412;
          if (response.statusCode == 204) locks.remove(key);
        case 'MOVE':
          final dest = Uri.parse(request.headers.value('destination')!).path;
          final overwrite = request.headers.value('overwrite');
          final condition = request.headers.value('if');
          if (dest == live) liveConditions.add(condition);
          final relevant = locks.entries
              .where(
                (entry) =>
                    dest.startsWith('${entry.key}/') ||
                    key.startsWith('${entry.key}/'),
              )
              .toList();
          final sourceUrl = '$base${key.substring(4)}';
          final targetUrl = '$base${dest.substring(4)}';
          if (failure == 'move-rejected' && dest == live) {
            response.statusCode = 507;
          } else if (failure == 'move-existing-conflict' &&
              files.containsKey(dest) &&
              overwrite == 'F') {
            response.statusCode = 409;
          } else if (failure == 'jianguoyun-sim' && files.containsKey(dest)) {
            response.statusCode = 409;
          } else if (failure == 'move-replace-unsupported' &&
              dest == live &&
              overwrite == 'T') {
            response.statusCode = 409;
          } else if (relevant.isNotEmpty &&
              failure != 'lock-ignored' &&
              !relevant.any(
                (entry) =>
                    condition ==
                    '<$sourceUrl> (${entry.value}) <$targetUrl> (${entry.value})',
              )) {
            response.statusCode = condition == null ? 423 : 412;
          } else if (relevant.isEmpty &&
              condition != null &&
              failure != 'stale-lock-ignored') {
            response.statusCode = 412;
          } else if (files.containsKey(dest) &&
              overwrite == 'F' &&
              failure != 'overwrite-ignored') {
            response.statusCode = 412;
          } else {
            final existed = files.containsKey(dest);
            final moved = files.remove(key);
            if (moved == null) {
              response.statusCode = 404;
            } else {
              files[dest] = moved;
              response.statusCode = existed ? 204 : 201;
            }
          }
        case 'DELETE':
          files.remove(key);
          dirs.remove(key);
          response.statusCode = 204;
        default:
          response.statusCode = 405;
      }
      await response.close();
    });
  });

  tearDown(() {
    expect(requests, isNot(contains('DELETE $live')));
    if (!conditionalFallback) expect(requests, isNot(contains('PUT $live')));
    expect(files[sentinel], [99]);
    expect(locks, isEmpty);
  });

  test(
    'publishes first snapshot via create-only MOVE; a repeat preserves it',
    () async {
      files.remove(live);
      await client.uploadDatabase(snapshot.path, path, expected: null);
      expect(files[live], next);
      expect(liveConditions, [null]);
      await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: null),
        throwsStateError,
      );
      expect(files, {
        live: next,
        sentinel: [99],
      });
      expect(dirs, {parent});
    },
  );

  test(
    'first upload continues when MOVE reports 409 for an existing probe',
    () async {
      files.remove(live);
      failure = 'move-existing-conflict';
      await client.uploadDatabase(snapshot.path, path, expected: null);
      expect(files, {
        live: next,
        sentinel: [99],
      });
      expect(liveConditions, [null]);
    },
  );

  test('existing snapshot uses parent lock token on both MOVE URLs', () async {
    final old = await client.readProps(path);
    await client.uploadDatabase(snapshot.path, path, expected: old);
    expect(files, {
      live: next,
      sentinel: [99],
    });
    expect(dirs, {parent});
    final condition = liveConditions.single;
    final token = RegExp(r'<opaquelocktoken:[0-9]+>')
        .firstMatch(condition ?? '');
    expect(token, isNotNull);
    expect(
      condition,
      allOf(
        contains('/snapshot.db> ('),
        contains('/$path> ('),
        contains(token!.group(0)!),
      ),
    );
    expect(token.group(0), isNot(contains('> (')));
    expect(requests, contains('UNLOCK $parent'));
  });

  for (final mode in [
    'full',
    'tampered',
    'overwrite-ignored',
    'lock-ignored',
    'stale-lock-ignored',
    'newer-under-lock',
    'move-rejected',
  ]) {
    test(
      'preserves existing bytes and cleans owned staging on $mode',
      () async {
        final old = await client.readProps(path);
        failure = mode;
        await expectLater(
          client.uploadDatabase(snapshot.path, path, expected: old),
          throwsStateError,
        );
        expect(files, {
          live: mode == 'newer-under-lock' ? [9, 8, 7] : previous,
          sentinel: [99],
        });
        expect(dirs, {parent});
        expect(liveConditions.length, mode == 'move-rejected' ? 1 : 0);
      },
    );
  }

  for (final mode in [
    'no-lock',
    'no-parent-lock',
    'unbounded-lock',
    'move-replace-unsupported',
  ]) {
    test('falls back to a conditional PUT when server reports $mode', () async {
      final old = await client.readProps(path);
      failure = mode;
      conditionalFallback = true;
      await client.uploadDatabase(snapshot.path, path, expected: old);
      expect(files, {
        live: next,
        sentinel: [99],
      });
      expect(dirs, {parent});
      expect(liveIfMatch, hasLength(1));
      expect(liveIfMatch.single, '"v1"');
      expect(requests, isNot(contains('DELETE $live')));
    });
  }

  test('weak ETag stops before any staging write', () async {
    tag = 'W/"v1"';
    final old = await client.readProps(path);
    await expectLater(
      client.uploadDatabase(snapshot.path, path, expected: old),
      throwsStateError,
    );
    expect(requests, ['PROPFIND $live']);
    expect(files[live], previous);
  });

  test('wildcard ETag is rejected instead of becoming If-Match: *', () async {
    tag = '*';
    final old = await client.readProps(path);
    await expectLater(
      client.uploadDatabase(snapshot.path, path, expected: old),
      throwsStateError,
    );
    expect(requests, ['PROPFIND $live']);
    expect(files[live], previous);
  });

  test('Jianguoyun-like server: bare ETag, unbounded lock, MOVE 409', () async {
    tag = 'v1';
    bareEtag = true;
    final old = await client.readProps(path);
    failure = 'jianguoyun-sim';
    conditionalFallback = true;
    await client.uploadDatabase(snapshot.path, path, expected: old);
    expect(files, {
      live: next,
      sentinel: [99],
    });
    expect(liveIfMatch, ['v1']);
    expect(requests, isNot(contains('DELETE $live')));
  });

  test(
    'bare ETag is sent verbatim in If-Match instead of quoting it',
    () async {
      tag = 'v1';
      bareEtag = true;
      final old = await client.readProps(path);
      failure = 'no-lock';
      conditionalFallback = true;
      await client.uploadDatabase(snapshot.path, path, expected: old);
      expect(files, {
        live: next,
        sentinel: [99],
      });
      expect(liveIfMatch, ['v1']);
      expect(requests, isNot(contains('DELETE $live')));
    },
  );

  for (final mode in ['if-match-ignored', 'conditional-race']) {
    test('conditional fallback never overwrites on $mode', () async {
      final old = await client.readProps(path);
      failure = mode;
      conditionalFallback = mode == 'conditional-race';
      await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: old),
        throwsStateError,
      );
      expect(files[live], mode == 'conditional-race' ? [9, 8, 7] : previous);
      expect(files[sentinel], [99]);
      expect(requests, isNot(contains('DELETE $live')));
    });
  }

  test(
    'treats a committed upload as success when the connection drops',
    () async {
      final old = await client.readProps(path);
      final originalTag = tag;
      failure = 'no-lock';
      conditionalFallback = true;
      closeAfterCommit = true;
      final result = await client.uploadDatabase(
        snapshot.path,
        path,
        expected: old,
      );
      expect(files[live], next);
      expect(result.size, next.length);
      expect(result.eTag, '"v2"');
      expect(liveIfMatch, [originalTag]);
      expect(files[sentinel], [99]);
    },
  );

  test(
    'retries a conditional PUT when the connection drops before commit',
    () async {
      final old = await client.readProps(path);
      failure = 'no-lock';
      conditionalFallback = true;
      closeBeforeCommit = true;
      await client.uploadDatabase(snapshot.path, path, expected: old);
      expect(files[live], next);
      expect(livePutAttempts, 2);
      expect(liveIfMatch, hasLength(2));
      expect(files[sentinel], [99]);
    },
  );

  test('readback verification tolerates a transient GET failure', () async {
    final old = await client.readProps(path);
    failure = 'no-lock';
    conditionalFallback = true;
    readbackFlaky = true;
    await client.uploadDatabase(snapshot.path, path, expected: old);
    expect(files[live], next);
    expect(liveGetFailures, 1);
    expect(files[sentinel], [99]);
  });

  test(
    'conditional replacement tolerates a PROPFIND dropped before the upload',
    () async {
      final old = await client.readProps(path);
      failure = 'no-lock';
      conditionalFallback = true;
      propfindFlaky = true;
      await client.uploadDatabase(snapshot.path, path, expected: old);
      expect(files[live], next);
      expect(livePropfindFailures, 1);
      expect(files[sentinel], [99]);
    },
  );

  test(
    'conditional fallback rejects a server whose ETag stays the same after a write',
    () async {
      final old = await client.readProps(path);
      failure = 'etag-static';
      conditionalFallback = true;
      await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: old),
        throwsStateError,
      );
      // The probe succeeded in writing the test file, but the server kept the
      // old validator. It must not be trusted with the live database.
      expect(files[live], previous);
      expect(livePutAttempts, 0);
      expect(files[sentinel], [99]);
    },
  );

  test(
    'conditional fallback rejects a validator that distinguishes length only',
    () async {
      // Equal-length database revisions share this validator. The probe must
      // detect that before it attempts to replace the live database.
      final original = [1, 2, 3, 0];
      files[live] = original;
      tag = '"length-4"';
      final old = await client.readProps(path);
      failure = 'etag-length-only';
      conditionalFallback = true;
      await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: old),
        throwsStateError,
      );
      expect(livePutAttempts, 0);
      expect(files, {
        live: original,
        sentinel: [99],
      });
    },
  );

  test(
    'conditional fallback rejects a server that accepts a real stale ETag',
    () async {
      final old = await client.readProps(path);
      failure = 'stale-etag-accepted';
      conditionalFallback = true;
      // A random invalid validator is rejected, but a previously issued
      // validator is accepted even after the representation has changed.
      await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: old),
        throwsStateError,
      );
      expect(livePutAttempts, 0);
      expect(files, {
        live: previous,
        sentinel: [99],
      });
    },
  );

  test(
    'a concurrent writer between verification GET and final PROPFIND is not reported as success',
    () async {
      final old = await client.readProps(path);
      failure = 'no-lock';
      conditionalFallback = true;
      replaceAfterReadback = true;
      await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: old),
        throwsStateError,
      );
      expect(files[live], [8, 8, 8, 8]);
      expect(files[sentinel], [99]);
    },
  );

  test(
    'successful upload returns the revision bound to the verified bytes',
    () async {
      final old = await client.readProps(path);
      failure = 'no-lock';
      conditionalFallback = true;
      final result = await client.uploadDatabase(
        snapshot.path,
        path,
        expected: old,
      );
      expect(files[live], next);
      final props = await client.readProps(path);
      expect(result.eTag, props!.eTag);
      expect(result.eTag, isNot(old!.eTag));
    },
  );

  test('unowned staging directory is not cleaned or modified', () async {
    failure = 'collection-collision';
    await expectLater(
      client.uploadDatabase(snapshot.path, path, expected: null),
      throwsStateError,
    );
    expect(
      requests.where((r) => r.startsWith('MKCOL ')).single,
      startsWith('MKCOL $parent/database-upload-'),
    );
    expect(
      requests.where(
        (r) => r.startsWith('DELETE ') && r.contains('/database-upload-'),
      ),
      isEmpty,
    );
    expect(
      files.entries.where((e) => e.key.endsWith('/foreign')).single.value,
      [88],
    );
  });

  test(
    'cleanup does not delete unexpected children in an owned collection',
    () async {
      final old = await client.readProps(path);
      failure = 'keep-unexpected-child';
      await expectLater(
        client.uploadDatabase(snapshot.path, path, expected: old),
        throwsStateError,
      );
      expect(files[live], previous);
      final stage = dirs.singleWhere((directory) => directory != parent);
      expect(files['$stage/foreign'], [88]);
      expect(files['$stage/snapshot.db'], isNull);
      expect(requests, isNot(contains('DELETE $stage')));
    },
  );

  test('only 404 is interpreted as missing', () async {
    files.remove(live);
    expect(await client.readProps(path), isNull);
    failure = 'forbidden';
    await expectLater(
      client.readProps(path),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          403,
        ),
      ),
    );
  });

  test('empty snapshot stops before any network request', () async {
    await snapshot.writeAsBytes([]);
    await expectLater(
      client.uploadDatabase(snapshot.path, path, expected: null),
      throwsStateError,
    );
    expect(requests, isEmpty);
  });
}
