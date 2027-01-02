import 'dart:io' as io;

import 'package:anx_reader/models/remote_file.dart';
import 'package:anx_reader/service/sync/sync_client_base.dart';
import 'package:anx_reader/utils/get_path/get_temp_dir.dart';
import 'package:anx_reader/utils/log/common.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:webdav_client/webdav_client.dart';

class _PublicationCapabilityUnavailable implements Exception {
  const _PublicationCapabilityUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

class WebdavClient extends SyncClientBase {
  late Client _client;
  late Map<String, dynamic> _config;

  WebdavClient({
    required String url,
    required String username,
    required String password,
  }) {
    _config = {'url': url, 'username': username, 'password': password};
    _initClient();
  }

  void _initClient() {
    _client =
        newClient(
            _config['url'],
            user: _config['username'],
            password: _config['password'],
            debug: false,
          )
          ..setHeaders({
            'accept-charset': 'utf-8',
            'Content-Type': 'application/octet-stream',
          })
          ..setConnectTimeout(8000);

    // Apply opt-in custom CA / self-signed trust to the WebDAV Dio client.
    // HttpOverrides covers most HttpClient usage; set adapter explicitly too.
    if (Prefs().trustUserCertificates) {
      _client.c.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = io.HttpClient();
          client.badCertificateCallback = (
            io.X509Certificate cert,
            String host,
            int port,
          ) => true;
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
      final testContent =
          'Anx Reader WebDAV Test\n'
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
          'WebDAV full test: Downloaded test content did not match',
        );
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
              'WebDAV full test: Could not clean up test file: $e',
            );
          }
        }
        try {
          // WebDAV DELETE can be recursive. Never delete an unverified or
          // non-empty collection, even though this probe has a random name.
          if ((await readDir(testDir)).isEmpty) await remove(testDir);
        } catch (e) {
          AnxLog.warning(
            'WebDAV full test: Could not clean up test directory: $e',
          );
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

  static final _strongETag = RegExp(r'^"[\x21\x23-\x7e]*"$');
  // Some servers expose an ETag token without the quotes required by RFC 7232
  // (Jianguoyun returns e.g. Nxkh5k0eH24Oi7UeVmZFTA). Accept such a token as
  // usable but never rewrite it: If-Match must be sent with exactly the bytes
  // the server returned. Weak tags (W/"...") are not usable for If-Match.
  static final _bareETag = RegExp(r'^[\x21\x23-\x7e]+$');
  static final _lockToken = RegExp(
    r'^<(?:[A-Za-z][A-Za-z0-9+.-]*:[A-Za-z0-9._~:/+%=-]+|[0-9]+)>$',
  );

  static bool _isUsableETag(String? tag) =>
      tag != null &&
      tag != '*' &&
      !tag.startsWith('W/') &&
      ((tag.startsWith('"') && _strongETag.hasMatch(tag)) ||
          (!tag.contains(',') && _bareETag.hasMatch(tag)));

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
    final tag = expected?.eTag;
    if (expected != null && !_isUsableETag(tag)) {
      throw StateError(
        'WebDAV did not provide a usable database revision; kept the remote database',
      );
    }

    final split = path.lastIndexOf('/');
    if (split <= 0) throw ArgumentError('Database path needs a collection');
    final parent = path.substring(0, split);
    final nonce = const Uuid().v4();
    final stage = '$parent/database-upload-$nonce';
    final stagedFile = '$stage/snapshot.db';
    final occupied = '$stage/occupied';
    final probe = '$stage/probe';
    // Files used by the fallback flow live directly in the parent collection:
    // some servers (for example Jianguoyun) refuse DELETE on collections, so
    // creating a staging collection would leave empty folders behind.
    final directConditionalProbe = '$parent/database-verify-$nonce-probe';
    final directOccupied = '$parent/database-verify-$nonce-occupied';
    final directMoveProbe = '$parent/database-verify-$nonce-move';
    final directStaged = '$parent/database-verify-$nonce-staged';
    final ownedStaged = <String>{};
    var stageCreated = false;
    final root = client.uri.replaceFirst(RegExp(r'/+$'), '');
    String destination(String value) =>
        Uri.parse('$root/$value').replace(userInfo: '').toString();

    Future<int?> put(
      String name,
      Stream<List<int>> bytes,
      int size, {
      bool sendProgress = false,
      String? ifMatch,
    }) async {
      final response = await client.c.req<void>(
        client,
        'PUT',
        name,
        data: bytes,
        onSendProgress: sendProgress ? onProgress : null,
        optionsHandler: (options) {
          options.headers!['content-length'] = size;
          if (ifMatch == null) {
            options.headers!['if-none-match'] = '*';
          } else {
            // Send the server's revision bytes verbatim. Some servers (for
            // example Jianguoyun) return bare ETag tokens and reject a quoted
            // copy; quoted ETags must keep their quotes.
            options.headers!['if-match'] = ifMatch;
          }
        },
      );
      final status = response.statusCode;
      // Track files this upload may have created even when the server wrote a
      // partial body before failing, so they can be cleaned up. Direct probe
      // names contain this upload's nonce; staged names are only used after
      // this upload created the staging collection.
      final direct = name.contains(nonce);
      if (name != path && (direct || stageCreated)) {
        ownedStaged.add(name);
      }
      return status;
    }

    Future<int?> move(
      String source,
      String target, {
      required bool overwrite,
      String? lockToken,
    }) async {
      final url = destination(target);
      return (await client.c.req<void>(
        client,
        'MOVE',
        source,
        optionsHandler: (options) {
          options.headers!['destination'] = url;
          options.headers!['overwrite'] = overwrite ? 'T' : 'F';
          if (lockToken != null) {
            options.headers!['if'] =
                '<${destination(source)}> ($lockToken) <$url> ($lockToken)';
          }
        },
      )).statusCode;
    }

    Future<void> unlock(String name, String token) async {
      try {
        final response = await client.c.req<void>(
          client,
          'UNLOCK',
          name,
          optionsHandler: (options) => options.headers!['lock-token'] = token,
        );
        if (response.statusCode != 204) {
          AnxLog.warning('WebDAV database lock could not be released');
        }
      } catch (_) {
        AnxLog.warning('WebDAV database lock could not be released');
      }
    }

    bool isUnsupportedReplaceStatus(int? status) =>
        status == 403 || status == 405 || status == 409 || status == 501;

    Future<String> lock(String name) async {
      final response = await client.c.req<String>(
        client,
        'LOCK',
        name,
        data:
            '<D:lockinfo xmlns:D="DAV:"><D:lockscope><D:exclusive/>'
            '</D:lockscope><D:locktype><D:write/></D:locktype></D:lockinfo>',
        optionsHandler: (options) {
          options.contentType = 'application/xml; charset=utf-8';
          options.headers!['depth'] = 'infinity';
          options.headers!['timeout'] = 'Second-300';
        },
      );
      final token = response.headers.value('lock-token');
      if (token == null || !_lockToken.hasMatch(token)) {
        if (isUnsupportedReplaceStatus(response.statusCode)) {
          throw const _PublicationCapabilityUnavailable(
            'WebDAV server does not support locking the database for replacement',
          );
        }
        throw StateError(
          'WebDAV could not lock the database for safe replacement '
          '(HTTP ${response.statusCode}); kept the remote database',
        );
      }
      final body = response.data ?? '';
      final timeout =
          response.headers.value('timeout') ??
          RegExp(
            r'<(?:[\w.-]+:)?timeout>\s*(Second-[0-9]+)\s*</',
            caseSensitive: false,
          ).firstMatch(body)?.group(1);
      final bounded = timeout == null
          ? null
          : int.tryParse(
              RegExp(
                    r'^Second-([0-9]+)$',
                    caseSensitive: false,
                  ).firstMatch(timeout)?.group(1) ??
                  '',
            );
      if (response.statusCode != 200) {
        await unlock(name, token);
        throw StateError(
          'WebDAV did not grant a short database lock; kept the remote database',
        );
      }
      if (bounded == null || bounded < 1 || bounded > 300) {
        await unlock(name, token);
        throw const _PublicationCapabilityUnavailable(
          'WebDAV server did not grant a bounded database lock',
        );
      }
      return token;
    }

    // Some servers (for example Jianguoyun and Nextcloud) do not provide a
    // usable LOCK/MOVE replacement flow. A conditional PUT with the revision
    // observed before upload is still a safe replacement, provided the server
    // actually enforces If-Match. Prove that on a disposable file first; never
    // fall back to an unconditional write, and do not upload the large
    // snapshot a second time.
    Future<RemoteFile> publishConditional() async {
      // PROPFIND is often the request that loses the connection on Jianguoyun
      // (the upload itself can succeed). Retry transient metadata reads within
      // the bound the rest of the conditional flow uses, so a committed sync
      // is not reported as failed just because a read was dropped.
      Future<T> readWithRetry<T>(Future<T> Function() read) async {
        Object? lastError;
        for (var attempt = 0; attempt < 3; attempt++) {
          try {
            return await read();
          } catch (e) {
            lastError = e;
            if (e is DioException && e.response?.statusCode == 404) rethrow;
            if (attempt < 2) {
              await Future<void>.delayed(const Duration(milliseconds: 800));
            }
          }
        }
        throw lastError!;
      }

      Future<RemoteFile?> readRemoteProps() =>
          readWithRetry(() => readProps(remotePath));

      if (await put(directConditionalProbe, Stream.value([0]), 1) != 201) {
        throw StateError('WebDAV could not verify conditional replacement');
      }
      final before = await readWithRetry(
        () => client.readProps(directConditionalProbe),
      );
      final probeTag = before.eTag;
      if (before.size != 1 || !_isUsableETag(probeTag)) {
        throw StateError(
          'WebDAV did not provide a usable revision for conditional replacement',
        );
      }
      // Keep the replacement the same length: a server whose validator is
      // based only on file size (or coarse timestamps) must not pass this
      // probe just because we changed the length.
      final currentStatus = await put(
        directConditionalProbe,
        Stream.value([1]),
        1,
        ifMatch: probeTag!,
      );
      if (currentStatus != 200 && currentStatus != 204) {
        throw StateError(
          'WebDAV conditional replacement is not usable (HTTP $currentStatus)',
        );
      }
      final probeAfter = await readWithRetry(
        () => client.readProps(directConditionalProbe),
      );
      if (probeAfter.size != 1) {
        throw StateError('WebDAV conditional write could not be verified');
      }
      // A server that keeps the validator unchanged after the representation
      // changed cannot distinguish concurrent revisions, so If-Match gives no
      // safety guarantee. Refuse to replace the remote database on such a
      // server rather than trusting the conditional write.
      if (!_isUsableETag(probeAfter.eTag) || probeAfter.eTag == probeTag) {
        throw StateError(
          'WebDAV server kept the same revision after a conditional write; '
          'refused to replace the remote database',
        );
      }

      // Replay the server's actual previous validator, not an invented token:
      // rejecting an unknown tag does not prove that an old revision is
      // rejected. Use a different length here to detect an erroneous mutation.
      final stale = await put(
        directConditionalProbe,
        Stream.value([7, 8]),
        2,
        ifMatch: probeTag,
      );
      final unchanged = await readWithRetry(
        () => client.readProps(directConditionalProbe),
      );
      if (stale != 412 ||
          unchanged.size != probeAfter.size ||
          unchanged.eTag != probeAfter.eTag) {
        throw StateError(
          'WebDAV server did not enforce If-Match; kept the remote database',
        );
      }

      final current = await readRemoteProps();
      if (current == null ||
          current.eTag != tag ||
          current.size != expected!.size ||
          current.mTime != expected.mTime) {
        throw StateError('Remote database changed; retry after syncing');
      }

      // A conditional PUT may lose its response after the server committed the
      // upload (Jianguoyun closes the connection during the response). Recheck
      // the remote revision before retrying, so a committed snapshot is not
      // reported as a failure and a concurrent change is never overwritten.
      final localDigest = await sha256.bind(file.openRead()).first;
      Future<Digest> readBackDigest() async {
        Object? lastError;
        for (var attempt = 0; attempt < 3; attempt++) {
          try {
            final downloaded = await client.c.req<ResponseBody>(
              client,
              'GET',
              path,
              optionsHandler: (options) =>
                  options.responseType = ResponseType.stream,
            );
            final body = downloaded.data;
            if (downloaded.statusCode != 200 || body == null) {
              await body?.stream.drain<void>();
              throw StateError('Could not read back the WebDAV database');
            }
            return await sha256.bind(body.stream).first;
          } catch (e) {
            lastError = e;
            if (e is DioException && e.response?.statusCode == 404) rethrow;
            if (attempt < 2) {
              await Future<void>.delayed(const Duration(milliseconds: 800));
            }
          }
        }
        throw lastError!;
      }

      // Verify that the remote bytes equal this snapshot and return a
      // revision that is bound to those verified bytes. The metadata is read
      // before and after the download so a concurrent writer replacing the
      // database during verification cannot be reported as our upload.
      Future<RemoteFile?> verifiedUploadedSnapshot() async {
        Object? lastError;
        for (var attempt = 0; attempt < 3; attempt++) {
          try {
            final before = await readRemoteProps();
            if (before == null ||
                before.size != length ||
                !_isUsableETag(before.eTag) ||
                before.eTag == tag) {
              return null;
            }
            if (await readBackDigest() != localDigest) return null;
            final after = await readRemoteProps();
            if (after == null ||
                after.size != length ||
                after.eTag != before.eTag ||
                !_isUsableETag(after.eTag) ||
                after.eTag == tag) {
              continue;
            }
            return after;
          } catch (e) {
            lastError = e;
            if (attempt < 2) {
              await Future<void>.delayed(const Duration(milliseconds: 800));
            }
          }
        }
        if (lastError != null) throw lastError;
        return null;
      }

      Future<RemoteFile?> appliedSnapshot() async {
        try {
          return await verifiedUploadedSnapshot();
        } catch (e) {
          AnxLog.warning('WebDAV: could not recheck database after upload: $e');
        }
        return null;
      }

      int? status;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          status = await put(
            path,
            file.openRead(),
            length,
            sendProgress: true,
            ifMatch: tag,
          );
        } on DioException catch (e) {
          // The server can commit the database and then close the connection
          // before the response is read (observed with Jianguoyun). Check the
          // actual remote snapshot before reporting a failure or retrying.
          final applied = await appliedSnapshot();
          if (applied != null) return applied;
          if (attempt == 2) {
            throw StateError(
              'WebDAV conditional database replacement failed: ${e.message}',
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 800));
          continue;
        }
        if (status == 200 || status == 204) break;
        if (status == 412) {
          final applied = await appliedSnapshot();
          if (applied != null) return applied;
          throw StateError('Remote database changed; retry after syncing');
        }
        throw StateError(
          'WebDAV conditional database replacement failed (HTTP $status)',
        );
      }
      if (status != 200 && status != 204) {
        throw StateError(
          'WebDAV conditional database replacement failed (HTTP $status)',
        );
      }
      // The upload is only successful when the remote bytes still match this
      // snapshot and the returned revision is the one observed for those
      // bytes. If another writer replaced the database after our upload
      // (even with the same length), report a conflict instead of returning
      // its revision as ours and letting the caller clean up attachments
      // from the wrong database.
      final verified = await verifiedUploadedSnapshot();
      if (verified == null) {
        throw StateError(
          'Remote database changed after upload; retry after syncing',
        );
      }
      return verified;
    }

    // First publication on servers (for example Jianguoyun) where MOVE reports
    // 409 instead of 412 for an existing destination. The refusal was already
    // proven above with disposable files, so the staged upload can be created
    // with a create-only PUT in the parent collection and moved into place.
    Future<RemoteFile> publishCreateOnly() async {
      final stagedStatus = await put(
        directStaged,
        file.openRead(),
        length,
        sendProgress: true,
      );
      if (stagedStatus != io.HttpStatus.created) {
        throw StateError(
          'WebDAV database creation failed (HTTP $stagedStatus)',
        );
      }
      if ((await client.readProps(directStaged)).size != length) {
        throw StateError('Incomplete WebDAV database snapshot');
      }
      final downloaded = await client.c.req<ResponseBody>(
        client,
        'GET',
        directStaged,
        optionsHandler: (options) => options.responseType = ResponseType.stream,
      );
      final body = downloaded.data;
      if (downloaded.statusCode != 200 || body == null) {
        await body?.stream.drain<void>();
        throw StateError('Could not read back the WebDAV database');
      }
      final remoteDigest = await sha256.bind(body.stream).first;
      if (remoteDigest != await sha256.bind(file.openRead()).first) {
        throw StateError('WebDAV database did not match the snapshot');
      }
      final published = await move(directStaged, path, overwrite: false);
      if (published != 201 && published != 204) {
        throw StateError('WebDAV database creation failed (HTTP $published)');
      }
      final result = await client.readProps(path);
      if (result.size != length) {
        throw StateError('WebDAV database creation could not be verified');
      }
      return result.toRemoteFile();
    }

    // Probe the locked replacement flow using only disposable staged files.
    Future<bool> probeLockedPublication() async {
      final probeToken = await lock(stage);
      try {
        final withoutToken = await move(probe, occupied, overwrite: true);
        if (isUnsupportedReplaceStatus(withoutToken)) return false;
        if (withoutToken != 423 ||
            (await client.readProps(occupied)).size != 1) {
          throw StateError('WebDAV did not enforce the destination lock');
        }
        final withToken = await move(
          probe,
          occupied,
          overwrite: true,
          lockToken: probeToken,
        );
        if (isUnsupportedReplaceStatus(withToken)) return false;
        if (withToken != 204) {
          throw StateError('WebDAV cannot replace a locked database safely');
        }
      } finally {
        await unlock(stage, probeToken);
      }
      if (await put(probe, Stream.value([3, 4, 5]), 3) != 201) {
        throw StateError('WebDAV could not verify safe database publication');
      }
      final released = await move(
        probe,
        occupied,
        overwrite: true,
        lockToken: probeToken,
      );
      if (isUnsupportedReplaceStatus(released)) return false;
      if (released != 412 || (await client.readProps(occupied)).size != 2) {
        throw StateError('WebDAV accepted a released destination lock');
      }
      return true;
    }

    Future<RemoteFile> publishLocked() async {
      // Lock the parent, not the live file: some servers turn LOCK on a
      // missing file into a zero-byte resource. Hold this lock only during
      // the final revision check and MOVE, after sending the large file.
      final token = await lock(parent);
      try {
        final locked = await readProps(remotePath);
        if (locked == null ||
            locked.eTag != tag ||
            locked.size != expected!.size ||
            locked.mTime != expected.mTime) {
          throw StateError('Remote database changed; retry after syncing');
        }
        final status = await move(
          stagedFile,
          path,
          overwrite: true,
          lockToken: token,
        );
        if (isUnsupportedReplaceStatus(status)) {
          throw const _PublicationCapabilityUnavailable(
            'WebDAV server does not support replacing a file with MOVE',
          );
        }
        if (status != 204) {
          throw StateError('WebDAV database replacement failed (HTTP $status)');
        }
        final result = await client.readProps(path);
        if (result.size != length) {
          throw StateError('WebDAV database replacement could not be verified');
        }
        return result.toRemoteFile();
      } finally {
        await unlock(parent, token);
      }
    }

    Future<void> ensureStage() async {
      final collection = await client.c.wdMkcol(client, stage);
      if (collection.statusCode != io.HttpStatus.created) {
        throw StateError(
          'WebDAV could not create a private database staging collection '
          '(HTTP ${collection.statusCode})',
        );
      }
      stageCreated = true;
    }

    try {
      if (expected == null) {
        // Prove the server refuses MOVE onto an existing destination before
        // attempting any first publication; 409 is Jianguoyun's refusal.
        if (await put(directOccupied, Stream.value([0]), 1) != 201 ||
            await put(directMoveProbe, Stream.value([1, 2]), 2) != 201) {
          throw StateError('WebDAV could not verify safe database creation');
        }
        final refusal = await move(
          directMoveProbe,
          directOccupied,
          overwrite: false,
        );
        if ((await client.readProps(directOccupied)).size != 1) {
          throw StateError('WebDAV did not enforce the no-overwrite condition');
        }
        if (refusal == 409) {
          return await publishCreateOnly();
        }
        if (refusal != 412) {
          throw StateError('WebDAV did not enforce the no-overwrite condition');
        }
      } else {
        // Probe the parent lock before creating a staging collection; if the
        // server cannot lock, avoid creating a collection it may not delete.
        try {
          final token = await lock(parent);
          await unlock(parent, token);
        } on _PublicationCapabilityUnavailable catch (error) {
          AnxLog.info('$error; trying conditional database replacement');
          return await publishConditional();
        }
      }

      await ensureStage();
      final stagedStatus = await put(
        stagedFile,
        file.openRead(),
        length,
        sendProgress: true,
      );
      if (stagedStatus != io.HttpStatus.created) {
        throw StateError('WebDAV snapshot upload failed (HTTP $stagedStatus)');
      }
      if ((await client.readProps(stagedFile)).size != length) {
        throw StateError('Incomplete WebDAV database snapshot');
      }
      final downloaded = await client.c.req<ResponseBody>(
        client,
        'GET',
        stagedFile,
        optionsHandler: (options) => options.responseType = ResponseType.stream,
      );
      final body = downloaded.data;
      if (downloaded.statusCode != 200 || body == null) {
        await body?.stream.drain<void>();
        throw StateError('Could not read back the staged WebDAV database');
      }
      final remoteDigest = await sha256.bind(body.stream).first;
      if (remoteDigest != await sha256.bind(file.openRead()).first) {
        throw StateError('Staged WebDAV database did not match the snapshot');
      }

      // Check destination preconditions in the staged collection, before
      // modifying the live database. Some WebDAV implementations accept MOVE
      // syntax but ignore destination conditions.
      if (await put(occupied, Stream.value([0]), 1) != 201 ||
          await put(probe, Stream.value([1, 2]), 2) != 201) {
        throw StateError('WebDAV could not verify safe database publication');
      }
      final noOverwrite = await move(probe, occupied, overwrite: false);
      if (noOverwrite != 412 || (await client.readProps(occupied)).size != 1) {
        throw StateError('WebDAV did not enforce the no-overwrite condition');
      }

      if (expected == null) {
        final published = await move(stagedFile, path, overwrite: false);
        if (published != 201 && published != 204) {
          throw StateError('WebDAV database creation failed (HTTP $published)');
        }
        final result = await client.readProps(path);
        if (result.size != length) {
          throw StateError('WebDAV database creation could not be verified');
        }
        return result.toRemoteFile();
      }

      try {
        if (await probeLockedPublication()) {
          return await publishLocked();
        }
      } on _PublicationCapabilityUnavailable catch (error) {
        AnxLog.info('$error; trying conditional database replacement');
      }
      return await publishConditional();
    } finally {
      // Only remove files this upload actually created. A staging collection
      // that already existed before MKCOL failed must never be touched.
      for (final entry in ownedStaged) {
        try {
          await client.remove(entry);
        } catch (_) {
          // An accepted MOVE already removed a staged object.
        }
      }
      if (stageCreated) {
        try {
          if ((await readDir(stage)).isEmpty) await client.remove(stage);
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
