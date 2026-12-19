import 'dart:io' as io;

import 'package:anx_reader/models/remote_file.dart';
import 'package:anx_reader/service/sync/sync_client_base.dart';
import 'package:anx_reader/utils/get_path/get_temp_dir.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:webdav_client/webdav_client.dart';

class WebdavClient extends SyncClientBase {
  late Client _client;
  late Map<String, dynamic> _config;

  WebdavClient({
    required String url,
    required String username,
    required String password,
  }) {
    _config = {
      'url': url,
      'username': username,
      'password': password,
    };
    _initClient();
  }

  void _initClient() {
    _client = newClient(
      _config['url'],
      user: _config['username'],
      password: _config['password'],
      debug: false,
    )
      ..setHeaders({
        'accept-charset': 'utf-8',
        'Content-Type': 'application/octet-stream'
      })
      ..setConnectTimeout(8000);

    // Apply opt-in custom CA / self-signed trust to the WebDAV Dio client.
    // HttpOverrides covers most HttpClient usage; set adapter explicitly too.
    if (Prefs().trustUserCertificates) {
      _client.c.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = io.HttpClient();
          client.badCertificateCallback =
              (io.X509Certificate cert, String host, int port) => true;
          return client;
        },
      );
    }
  }

  @override
  Future<void> ping() async {
    int count = 0;
    while (count < 3) {
      try {
        await _client.ping();
        return;
      } catch (e) {
        AnxLog.warning('WebDAV ping failed, retrying... ($count)');
        count++;
        if (count >= 3) {
          AnxLog.severe('WebDAV ping failed after 3 attempts: $e');
          rethrow;
        }
      }
    }
  }

  @override
  Future<void> testFullCapabilities() async {
    // Some servers ignore hidden paths. A random name makes this a separate
    // visible probe even when multiple clients test at the same time.
    final testDir = 'anx/connection-test-${const Uuid().v4()}';
    final testFile = '$testDir/test.txt';
    io.Directory? localProbe;
    var ownsRemoteProbe = false;
    var uploadAttempted = false;

    try {
      AnxLog.info('WebDAV full test: Starting comprehensive test');
      localProbe = await (await getAnxTempDir()).createTemp('webdav-test-');
      final localTestFile = io.File('${localProbe.path}/upload.txt');
      final downloadTestFile = io.File('${localProbe.path}/download.txt');
      final testContent = 'Anx Reader WebDAV Test\n'
          'Test Time: ${DateTime.now()}\n'
          'Platform: ${AnxPlatform.type.name}\n'
          'Probe: $testDir\n';
      await localTestFile.writeAsString(testContent);

      try {
        await mkdirAll('anx');
        // The library's mkdirAll also treats 405 (already exists) as success.
        // Only a 201 response proves this call created the probe collection.
        final response = await _client.c.wdMkcol(_client, '/$testDir');
        if (response.statusCode != io.HttpStatus.created) {
          throw StateError('MKCOL returned ${response.statusCode}');
        }
        ownsRemoteProbe = true;
      } catch (e) {
        AnxLog.severe('WebDAV full test: Failed to create directory: $e');
        throw Exception('Failed to create test directory');
      }

      try {
        uploadAttempted = true;
        await uploadFile(localTestFile.path, testFile, replace: false);
      } catch (e) {
        AnxLog.severe('WebDAV full test: Failed to upload file: $e');
        throw Exception('Failed to upload test file');
      }

      final String downloadedContent;
      try {
        await downloadFile(testFile, downloadTestFile.path);
        downloadedContent = await downloadTestFile.readAsString();
      } catch (e) {
        AnxLog.severe('WebDAV full test: Failed to download file: $e');
        throw Exception('Failed to download test file');
      }
      if (downloadedContent != testContent) {
        AnxLog.severe(
            'WebDAV full test: Downloaded test content did not match');
        throw Exception('Test file content mismatch, data integrity issue');
      }

      AnxLog.info('WebDAV full test: All tests passed successfully');
    } finally {
      if (ownsRemoteProbe) {
        if (uploadAttempted) {
          try {
            await remove(testFile);
          } catch (e) {
            AnxLog.warning(
                'WebDAV full test: Could not clean up test file: $e');
          }
        }
        try {
          // WebDAV DELETE can be recursive. Never delete an unverified or
          // non-empty collection, even though this probe has a random name.
          if ((await readDir(testDir)).isEmpty) await remove(testDir);
        } catch (e) {
          AnxLog.warning(
              'WebDAV full test: Could not clean up test directory: $e');
        }
      }
      try {
        if (localProbe != null) await localProbe.delete(recursive: true);
      } catch (e) {
        AnxLog.warning('WebDAV full test: Could not clean up local files: $e');
      }
    }
  }

  @override
  Future<void> mkdirAll(String path) async {
    await _client.mkdirAll(path);
  }

  @override
  Future<bool> isExist(String path) async {
    return (await readProps(path)) != null;
  }

  @override
  Future<List<RemoteFile>> readDir(String path) async {
    return (await _client.readDir(path))
        .map((file) => file.toRemoteFile())
        .toList();
  }

  @override
  Future<RemoteFile?> readProps(String path) async {
    try {
      return (await _client.readProps(path)).toRemoteFile();
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<void> remove(String path) async {
    await _client.remove(path);
  }

  @override
  Future<void> uploadFile(
    String localPath,
    String remotePath, {
    bool replace = true,
    void Function(int sent, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (replace) {
      try {
        await remove(_safeEncodePath(remotePath));
      } catch (e) {
        AnxLog.severe('Failed to remove file\n$e');
      }
    }

    await _client.writeFromFile(
      localPath,
      _safeEncodePath(remotePath),
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<RemoteFile> uploadDatabase(
    String localPath,
    String remotePath, {
    required RemoteFile? expected,
    void Function(int sent, int total)? onProgress,
  }) async {
    final client = _client;
    final file = io.File(localPath);
    final length = await file.length();
    if (length == 0) throw StateError('Empty database snapshot');

    final path = _safeEncodePath(remotePath);
    final temp = '$path.pending-${const Uuid().v4()}';
    final root = client.uri.replaceFirst(RegExp(r'/+$'), '');
    final target = Uri.parse('$root/$path').replace(userInfo: '').toString();

    Future<int?> put(String destination, Stream<List<int>> bytes, int size,
        {String? ifMatch, bool probe = false}) async {
      final response = await client.c.req<void>(
        client,
        'PUT',
        destination,
        data: bytes,
        onSendProgress: probe ? null : onProgress,
        optionsHandler: (options) {
          options.headers!['content-length'] = size;
          if (ifMatch == null) {
            options.headers!['if-none-match'] = '*';
          } else {
            options.headers!['if-match'] = ifMatch;
          }
        },
      );
      return response.statusCode;
    }

    var staged = false;
    try {
      final status = await put(temp, file.openRead(), length);
      if (![200, 201, 204].contains(status)) {
        // A full server can leave a partial file. A 412 belongs to someone else.
        staged = status == 507;
        throw StateError('WebDAV snapshot PUT failed (HTTP $status)');
      }
      staged = true;
      if ((await client.readProps(temp)).size != length) {
        throw StateError('Incomplete WebDAV database snapshot');
      }

      // Fail closed on PROPFIND errors. Overwrite: F protects first uploads.
      final tag = expected?.eTag;
      if (expected != null) {
        final current = await client.readProps(path);
        if (current.eTag != tag ||
            current.size != expected.size ||
            current.mTime != expected.mTime ||
            (current.mTime == null && (tag == null || tag.isEmpty))) {
          throw StateError('Remote database changed during upload');
        }
      }

      final move = await client.c.req<void>(
        client,
        'MOVE',
        temp,
        optionsHandler: (options) {
          options.headers!['destination'] = target;
          options.headers!['overwrite'] = expected == null ? 'F' : 'T';
          // A plain If-Match on MOVE would apply to the temporary source.
          if (tag != null && RegExp(r'^"[\x21\x23-\x7e]*"$').hasMatch(tag)) {
            options.headers!['if'] = '<$target> ([$tag])';
          }
        },
      );
      if (move.statusCode == 409 &&
          tag != null &&
          RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(tag)) {
        // Some servers reject MOVE over an existing file and expose bare
        // ETags. Test their If-Match behavior on our disposable file only.
        final stale = 'stale-${const Uuid().v4()}';
        final probe =
            await put(temp, Stream.value([0]), 1, ifMatch: stale, probe: true);
        if (probe != 412) {
          throw StateError('WebDAV server did not enforce If-Match');
        }
        final replacement =
            await put(path, file.openRead(), length, ifMatch: tag);
        if (replacement != 200 && replacement != 204) {
          throw StateError('WebDAV conditional PUT failed (HTTP $replacement)');
        }
      } else if (move.statusCode == 201 || move.statusCode == 204) {
        staged = false;
      } else {
        throw StateError(
            'WebDAV database MOVE failed (HTTP ${move.statusCode})');
      }

      final result = await client.readProps(path);
      if (result.size != length) {
        throw StateError('Incomplete WebDAV database replacement');
      }
      return result.toRemoteFile();
    } finally {
      if (staged) {
        try {
          await client.remove(temp);
        } catch (_) {
          AnxLog.warning('Failed to clean up a staged WebDAV snapshot');
        }
      }
    }
  }

  @override
  Future<void> downloadFile(
    String remotePath,
    String localPath, {
    void Function(int received, int total)? onProgress,
  }) async {
    await _client.read2File(
      _safeEncodePath(remotePath),
      localPath,
      onProgress: onProgress,
    );
  }

  @override
  Future<List<RemoteFile>> safeReadDir(String path) async {
    try {
      return await readDir(path);
    } catch (e) {
      if (e is DioException && e.response?.statusCode == 404) {
        await mkdirAll(path);
        return [];
      }
      rethrow;
    }
  }

  @override
  String get protocolName => 'WebDAV';

  @override
  Map<String, dynamic> get config => Map.from(_config);

  @override
  void updateConfig(Map<String, dynamic> newConfig) {
    _config.addAll(newConfig);
    _initClient();
  }

  @override
  bool get isConfigured {
    return _config.containsKey('url') &&
        _config.containsKey('username') &&
        _config.containsKey('password') &&
        _config['url']?.isNotEmpty == true &&
        _config['username']?.isNotEmpty == true &&
        _config['password']?.isNotEmpty == true;
  }

  String _safeEncodePath(String path) {
    return Uri.encodeComponent(path).replaceAll('%2F', '/');
  }
}
