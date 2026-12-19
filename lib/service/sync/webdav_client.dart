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
    RemoteFile? file;
    try {
      file = (await _client.readProps(path)).toRemoteFile();
    } catch (e) {
      return null;
    }
    return file;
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
