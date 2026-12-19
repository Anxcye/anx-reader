import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/sync/webdav_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.path);

  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;
}

const _sentinel = '/anx/real-book.epub';
final _sentinelContent = utf8.encode('Unrelated book in fixture');

class _Fixture {
  late final Directory temp;
  late final HttpServer server;
  final directories = <String>{'/', '/anx'};
  final files = <String, List<int>>{_sentinel: _sentinelContent};
  final uploads = <String>[];
  final downloads = <String>[];
  final hiddenRequests = <String>[];
  final deletions = <String>[];
  var denyUpload = false;
  var corruptDownload = false;
  var rejectProbeCreation = false;
  var addUnexpectedChild = false;
  String? probePath;

  Future<void> start() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    temp = await Directory.systemTemp.createTemp('webdav-test-');
    final previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(temp.path);
    final previousHttpOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      await server.close(force: true);
      PathProviderPlatform.instance = previousPathProvider;
      HttpOverrides.global = previousHttpOverrides;
      await temp.delete(recursive: true);
    });
    server.listen(_respond);
  }

  Future<void> _respond(HttpRequest request) async {
    final path = request.uri.path.replaceFirst(RegExp(r'/$'), '');
    final body = await request.fold<List<int>>(
      <int>[],
      (bytes, chunk) => bytes..addAll(chunk),
    );
    final response = request.response;
    if (request.uri.pathSegments.any((part) => part.startsWith('.'))) {
      // PikPak returns an empty 204 for hidden paths, including MKCOL.
      hiddenRequests.add(path);
      response.statusCode = HttpStatus.noContent;
    } else {
      switch (request.method) {
        case 'OPTIONS':
          response.statusCode = HttpStatus.ok;
          break;
        case 'MKCOL':
          final isProbe = path.startsWith('/anx/connection-test-');
          if (isProbe && rejectProbeCreation) {
            probePath = path;
            directories.add(path);
            files['$path/test.txt'] = _sentinelContent;
            response.statusCode = HttpStatus.methodNotAllowed;
          } else if (directories.contains(path)) {
            response.statusCode = HttpStatus.methodNotAllowed;
          } else if (!directories
              .contains(path.substring(0, path.lastIndexOf('/')))) {
            response.statusCode = HttpStatus.conflict;
          } else {
            directories.add(path);
            if (isProbe) {
              probePath = path;
              if (addUnexpectedChild) {
                files['$path/other.txt'] = _sentinelContent;
              }
            }
            response.statusCode = HttpStatus.created;
          }
          break;
        case 'PUT':
          uploads.add(path);
          if (denyUpload) {
            response.statusCode = HttpStatus.forbidden;
          } else {
            files[path] = body;
            response.statusCode = HttpStatus.noContent;
          }
          break;
        case 'GET':
          final content = files[path];
          if (content == null) {
            response.statusCode = HttpStatus.notFound;
          } else {
            final returned =
                corruptDownload ? utf8.encode('Wrong text') : content;
            downloads.add(path);
            response.statusCode = HttpStatus.ok;
            response.contentLength = returned.length;
            response.add(returned);
          }
          break;
        case 'PROPFIND':
          if (!directories.contains(path)) {
            response.statusCode = HttpStatus.notFound;
          } else {
            response.statusCode = HttpStatus.multiStatus;
            response.headers.contentType = ContentType('application', 'xml');
            String davEntry(String name, {bool collection = false}) =>
                '<D:response><D:href>$name</D:href><D:propstat><D:prop>'
                '<D:resourcetype>${collection ? '<D:collection/>' : ''}</D:resourcetype>'
                '</D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response>';
            response.write('<D:multistatus xmlns:D="DAV:">'
                '${davEntry('$path/', collection: true)}'
                '${files.keys.where((f) => f.startsWith('$path/')).map((f) => davEntry(f)).join()}'
                '</D:multistatus>');
          }
          break;
        case 'DELETE':
          deletions.add(path);
          final directory = directories.remove(path);
          if (directory) {
            files.removeWhere((name, _) => name.startsWith('$path/'));
          }
          final removed = directory || files.remove(path) != null;
          response.statusCode =
              removed ? HttpStatus.noContent : HttpStatus.notFound;
          break;
        default:
          response.statusCode = HttpStatus.methodNotAllowed;
      }
    }
    await response.close();
  }

  WebdavClient client() => WebdavClient(
        url: 'http://${server.address.address}:${server.port}',
        username: 'test-user',
        password: 'test-password',
      );

  Future<void> expectClean() async {
    expect(hiddenRequests, isEmpty);
    expect(files, {_sentinel: _sentinelContent});
    expect(directories, {'/', '/anx'});
    expect(await temp.list().toList(), isEmpty);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Fixture fixture;
  setUp(() async {
    fixture = _Fixture();
    await fixture.start();
  });

  test('two concurrent tests work when the server ignores hidden paths',
      () async {
    await Future.wait([
      fixture.client().testFullCapabilities(),
      fixture.client().testFullCapabilities()
    ]);
    expect(fixture.uploads, hasLength(2));
    expect(fixture.uploads.toSet(), hasLength(2));
    expect(fixture.downloads, unorderedEquals(fixture.uploads));
    await fixture.expectClean();
  });

  test('failed upload cleans its own test directory', () async {
    fixture.denyUpload = true;
    await expectLater(
        fixture.client().testFullCapabilities(),
        throwsA(predicate(
            (e) => e.toString().contains('Failed to upload test file'))));
    await fixture.expectClean();
  });

  test('content mismatch is reported and the probe is removed', () async {
    fixture.corruptDownload = true;
    await expectLater(fixture.client().testFullCapabilities(),
        throwsA(predicate((e) => e.toString().contains('content mismatch'))));
    await fixture.expectClean();
  });

  test('a refused MKCOL never lets this run modify the existing directory',
      () async {
    fixture.rejectProbeCreation = true;
    await expectLater(
        fixture.client().testFullCapabilities(),
        throwsA(predicate(
            (e) => e.toString().contains('Failed to create test directory'))));
    expect(fixture.files['${fixture.probePath}/test.txt'], _sentinelContent);
    expect(fixture.files[_sentinel], _sentinelContent);
    expect(fixture.uploads, isEmpty);
    expect(fixture.deletions, isEmpty);
    expect(await fixture.temp.list().toList(), isEmpty);
  });

  test('cleanup does not recursively delete an unexpected child', () async {
    fixture.addUnexpectedChild = true;
    await fixture.client().testFullCapabilities();
    expect(fixture.files, {
      _sentinel: _sentinelContent,
      '${fixture.probePath}/other.txt': _sentinelContent,
    });
    expect(fixture.deletions, isNot(contains(fixture.probePath)));
    expect(await fixture.temp.list().toList(), isEmpty);
  });
}
