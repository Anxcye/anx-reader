import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/utils/get_path/backup_restore.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

const _pendingKey = 'pendingStorageMigration';
const _dbFileName = 'app_database.db';
const _dataFolders = ['file', 'cover', 'font', 'bgimg'];
const _requiredTables = ['tb_books', 'tb_notes'];

/// The path switch is queued as a single record. The live reader continues
/// using the old path up until shutdown, including for any subsequent writes.
class StorageMigrationRequest {
  const StorageMigrationRequest._(this.source, this.destination, this.id);

  final String source;
  final String destination;
  final String id;
  String get libraryPath => p.join(destination, 'Anx Reader Library $id');

  static Future<StorageMigrationRequest> create(
    String source,
    String destination,
  ) async {
    final resolvedSource = await Directory(source).resolveSymbolicLinks();
    final resolvedDestination =
        await Directory(destination).resolveSymbolicLinks();
    if (p.equals(resolvedSource, resolvedDestination) ||
        p.isWithin(resolvedSource, resolvedDestination)) {
      throw const FileSystemException(
        'Destination overlaps the source library',
      );
    }
    return StorageMigrationRequest._(
      resolvedSource,
      resolvedDestination,
      const Uuid().v4(),
    );
  }

  String encode() => jsonEncode({
        'version': 1,
        'source': source,
        'destination': destination,
        'id': id,
      });

  static StorageMigrationRequest decode(String raw) {
    final value = jsonDecode(raw);
    if (value is! Map || value['version'] != 1) {
      throw const FormatException('Invalid storage migration request');
    }
    final source = value['source'];
    final destination = value['destination'];
    final id = value['id'];
    if (source is! String ||
        !p.isAbsolute(source) ||
        destination is! String ||
        !p.isAbsolute(destination) ||
        id is! String ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        ).hasMatch(id)) {
      throw const FormatException('Invalid storage migration paths');
    }
    return StorageMigrationRequest._(source, destination, id);
  }
}

bool get hasPendingStorageMigration => Prefs().prefs.containsKey(_pendingKey);

Future<void> queueStorageMigration(String source, String destination) async {
  if (hasPendingStorageMigration) return;
  if (await hasQueuedBackupRestore(storageContainerForLibraryPath(source))) {
    throw StateError('Restart Anx Reader to finish the queued backup import');
  }
  final request = await StorageMigrationRequest.create(source, destination);
  if (!await Prefs().prefs.setString(_pendingKey, request.encode())) {
    throw StateError('Could not record the storage migration');
  }
}

enum StorageMigrationStartup { none, switched, failed }

StorageMigrationStartup storageMigrationStartup = StorageMigrationStartup.none;

RandomAccessFile? _windowsStorageSessionLock;

/// An open Windows reader holds a shared lock. Migration needs exclusivity,
/// so other current reader instances cannot keep writing the old library.
Future<void> initialiseWindowsStorageSession() async {
  if (_windowsStorageSessionLock != null) return;
  RandomAccessFile? lock;
  try {
    final root = Directory(await getDefaultStoragePath());
    await root.create(recursive: true);
    lock = await File(p.join(root.path, '.anx-reader-storage.lock'))
        .open(mode: FileMode.append);
    if (hasPendingStorageMigration) {
      var exclusive = false;
      try {
        await lock.lock(FileLock.exclusive, 0, 1);
        exclusive = true;
      } on FileSystemException {
        // Another reader still needs the old location; leave the request
        // pending until all instances have closed.
      }
      if (exclusive) {
        try {
          await Prefs().prefs.reload();
          await completePendingStorageMigration();
        } finally {
          await lock.unlock(0, 1);
        }
      }
    }
    await lock.lock(FileLock.blockingShared, 0, 1);
    await Prefs().prefs.reload();
    invalidateDocumentsPathCache();
    _windowsStorageSessionLock = lock;
  } catch (e) {
    try {
      await lock?.close();
    } catch (closeError) {
      debugPrint('Could not close the Windows storage lock: $closeError');
    }
    if (hasPendingStorageMigration) {
      storageMigrationStartup = StorageMigrationStartup.failed;
    }
    debugPrint('Could not initialise Windows storage session: $e');
  }
}

/// Runs only at Windows startup, before the app opens its own library. Never
/// deletes the source. Failed destinations and removable disks are safe to retry.
Future<void> completePendingStorageMigration() async {
  final prefs = Prefs().prefs;
  final raw = prefs.getString(_pendingKey);
  if (raw == null) return;
  try {
    final request = StorageMigrationRequest.decode(raw);
    final container =
        Prefs().customStoragePath ?? await getDefaultStoragePath();
    final active = await activeBackupLibraryPath(container);
    if (!p.equals(active, request.libraryPath)) {
      if (!p.equals(
        await Directory(active).resolveSymbolicLinks(),
        request.source,
      )) {
        throw StateError(
          'The active storage location no longer matches the request',
        );
      }
      await migrateStorageAtStartup(
        request,
        switchPath: (path) async {
          try {
            if (!await prefs.setString('customStoragePath', path)) {
              throw StateError('Could not save the new storage path');
            }
          } catch (_) {
            // SharedPreferences may update its memory cache even when a write
            // fails; restore the active path from persistent storage.
            await prefs.reload();
            rethrow;
          }
        },
      );
    }
    invalidateDocumentsPathCache();
    storageMigrationStartup = StorageMigrationStartup.switched;
  } catch (e) {
    // AnxLog is not available before initialising the data path.
    debugPrint('Storage migration did not switch paths: $e');
    storageMigrationStartup = StorageMigrationStartup.failed;
  } finally {
    try {
      await prefs.remove(_pendingKey);
    } catch (e) {
      debugPrint('Could not clear storage migration request: $e');
    }
  }
}

/// Copies and verifies in an app-owned staging directory, then publishes it via
/// a same-parent rename before persisting the path. A published but inactive
/// library is never assumed current after an interrupted preference write.
@visibleForTesting
Future<void> migrateStorageAtStartup(
  StorageMigrationRequest request, {
  required Future<void> Function(String path) switchPath,
  Future<void> Function(String stagingPath)? beforeVerification,
}) async {
  final source = Directory(request.source);
  final destination = Directory(request.destination);
  if (!p.equals(await source.resolveSymbolicLinks(), request.source) ||
      !p.equals(
        await destination.resolveSymbolicLinks(),
        request.destination,
      ) ||
      p.equals(request.source, request.destination) ||
      p.isWithin(request.source, request.destination)) {
    throw const FileSystemException('Storage migration paths changed');
  }

  final finalPath = request.libraryPath;
  if (await FileSystemEntity.type(finalPath, followLinks: false) !=
      FileSystemEntityType.notFound) {
    throw const FileSystemException(
      'A previous copy still exists; source is unchanged',
    );
  }
  final staging = await destination.createTemp('.anx-migration-');
  var published = false;
  try {
    sqfliteFfiInit();
    final sourceDatabase = p.join(source.path, 'databases', _dbFileName);
    if (!p.isWithin(
      source.path,
      await File(sourceDatabase).resolveSymbolicLinks(),
    )) {
      throw const FileSystemException('Database is outside the source library');
    }
    final newDatabase = p.join(staging.path, 'databases', _dbFileName);
    await Directory(p.dirname(newDatabase)).create();
    final sourceDb = await databaseFactoryFfi.openDatabase(
      sourceDatabase,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      final originalVersion = await _dataVersion(sourceDb);
      for (final name in _dataFolders) {
        final path = p.join(source.path, name);
        final kind = await FileSystemEntity.type(path, followLinks: false);
        if (kind == FileSystemEntityType.notFound) continue;
        if (kind != FileSystemEntityType.directory) {
          throw FileSystemException('Unexpected source library entry', path);
        }
        await _copyLibraryDirectory(
          Directory(path),
          Directory(p.join(staging.path, name)),
        );
      }
      final log = File(p.join(source.path, 'anx_reader.log'));
      final logType = await FileSystemEntity.type(log.path, followLinks: false);
      if (logType == FileSystemEntityType.file) {
        await _copyLibraryFile(
          log,
          File(p.join(staging.path, 'anx_reader.log')),
        );
      }

      // SQLite creates one consistent snapshot, including committed WAL data.
      // Separate copies of .db/-wal/-shm do not provide this guarantee.
      final escaped = newDatabase.replaceAll("'", "''");
      await sourceDb.execute("VACUUM INTO '$escaped'");
      await beforeVerification?.call(staging.path);
      await _validateDatabase(newDatabase);
      if (await _dataVersion(sourceDb) != originalVersion) {
        throw StateError('The source database changed during migration');
      }
      await staging.rename(finalPath);
      published = true;
      await switchPath(finalPath);
    } finally {
      await sourceDb.close();
    }
  } finally {
    if (!published) {
      try {
        if (await staging.exists()) await staging.delete(recursive: true);
      } catch (e) {
        debugPrint('Could not clean the migration staging directory: $e');
      }
    }
  }
}

Future<int> _dataVersion(Database db) async =>
    (await db.rawQuery('PRAGMA data_version')).single.values.single as int;

Future<void> _validateDatabase(String path) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );
  try {
    final check = await db.rawQuery('PRAGMA quick_check');
    if (check.length != 1 || check.single.values.single != 'ok') {
      throw StateError('The copied library failed SQLite verification');
    }
    final tables = (await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ))
        .map((row) => row['name']);
    if (!_requiredTables.every(tables.contains)) {
      throw StateError('The copied database is not an Anx Reader library');
    }
  } finally {
    await db.close();
  }
}

Future<void> _copyLibraryDirectory(
  Directory source,
  Directory destination,
) async {
  await destination.create();
  await for (final entry in source.list(followLinks: false)) {
    final target = p.join(destination.path, p.basename(entry.path));
    if (entry is Directory) {
      await _copyLibraryDirectory(entry, Directory(target));
    } else if (entry is File) {
      await _copyLibraryFile(entry, File(target));
    } else {
      throw FileSystemException(
        'Cannot migrate a linked library entry',
        entry.path,
      );
    }
  }
}

Future<void> _copyLibraryFile(File source, File destination) async {
  final before = await source.stat();
  await source.copy(destination.path);
  final after = await source.stat();
  if (before.modified != after.modified ||
      before.size != after.size ||
      await destination.length() != before.size) {
    throw FileSystemException(
      'Library file changed while copying',
      source.path,
    );
  }
}

Future<bool> isDirectoryEmpty(String path) async {
  final dir = Directory(path);
  return !await dir.exists() || await dir.list().isEmpty;
}

Future<String> getDefaultStoragePath() async =>
    (await getApplicationSupportDirectory()).path;
