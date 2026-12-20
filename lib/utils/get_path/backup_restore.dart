import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

const backupPreferencesName = 'anx_shared_prefs.json';
const backupDatabaseName = 'app_database.db';
const backupAssetFolders = ['file', 'cover', 'font', 'bgimg'];
const _rootName = '.anx-backup-restores';
const _ready = 'ready-v1';
const _failed = 'failed-v1';
const _preferencesDone = 'preferences-applied-v1';
final _activationName = RegExp(r'^active-([0-9]+)$');

Directory _restoreRoot(String container) =>
    Directory(p.join(container, _rootName));

String storageContainerForLibraryPath(String current) {
  final parent = p.dirname(current);
  if (p.basename(parent) == _rootName &&
      p.basename(current).startsWith('library-')) {
    return p.dirname(parent);
  }
  return current;
}

Future<bool> hasQueuedBackupRestore(String container) async =>
    (await _scan(_restoreRoot(container))).pending.isNotEmpty;

/// Each generation's marker is added at a fresh name in one rename. The
/// previous generation (or original library) is neither overwritten nor deleted.
Future<String> activeBackupLibraryPath(String container) async {
  final state = await _scan(_restoreRoot(container));
  return state.active?.path ?? container;
}

Future<({Directory? active, int serial, List<Directory> pending})> _scan(
    Directory root) async {
  Directory? active;
  var serial = 0;
  final pending = <Directory>[];
  final rootType = await FileSystemEntity.type(root.path, followLinks: false);
  if (rootType == FileSystemEntityType.notFound) {
    return (active: active, serial: serial, pending: pending);
  }
  if (rootType != FileSystemEntityType.directory) {
    throw const FileSystemException('Invalid backup restore directory');
  }
  await for (final entry in root.list(followLinks: false)) {
    if (entry is! Directory || !p.basename(entry.path).startsWith('library-')) {
      continue;
    }
    var hasActivation = false;
    await for (final marker in entry.list(followLinks: false)) {
      if (marker is! File) continue;
      final match = _activationName.firstMatch(p.basename(marker.path));
      if (match == null) continue;
      hasActivation = true;
      final candidate = int.parse(match.group(1)!);
      if (candidate > serial) {
        serial = candidate;
        active = entry;
      }
    }
    if (!hasActivation &&
        await File(p.join(entry.path, _ready)).exists() &&
        !await File(p.join(entry.path, _failed)).exists()) {
      pending.add(entry);
    }
  }
  return (active: active, serial: serial, pending: pending);
}

Future<T> _withLock<T>(Directory root, Future<T> Function() body) async {
  await root.create(recursive: true);
  if (await FileSystemEntity.type(root.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    throw const FileSystemException('Invalid backup restore directory');
  }
  final lock =
      await File(p.join(root.path, 'restore.lock')).open(mode: FileMode.append);
  try {
    await lock.lock(FileLock.blockingExclusive, 0, 1);
    return await body();
  } finally {
    await lock.close();
  }
}

Future<void> _publishMarker(Directory dir, String name) async {
  final stage = await dir.createTemp('.marker-');
  try {
    final file = File(p.join(stage.path, 'marker'));
    await file.writeAsString('1\n', flush: true);
    await file.rename(p.join(dir.path, name));
  } finally {
    try {
      await stage.delete();
    } on FileSystemException {
      // A leftover empty marker directory does not affect startup selection.
    }
  }
}

class BackupRestore {
  BackupRestore({
    required this.container,
    required this.factory,
    required this.databaseVersion,
    this.upgradeDatabase,
  });

  final String container;
  final DatabaseFactory factory;
  final int databaseVersion;
  final Future<void> Function(Database, int, int, String)? upgradeDatabase;
  static final _preparing = <String>{};

  /// Called by Settings → Sync → Import Data. Work is confined to a new
  /// generation; the currently open database doesn't need to be closed.
  Future<void> queue(File zip) async {
    if (!_preparing.add(container)) {
      throw StateError('Another backup is being prepared');
    }
    try {
      final root = _restoreRoot(container);
      await _withLock(root, () async {
        if ((await _scan(root)).pending.isNotEmpty) {
          throw StateError('Restart Anx Reader to finish the queued import');
        }
        final stage = await root.createTemp('library-');
        var ready = false;
        try {
          await compute(
              _extractBackup, (zip: zip.path, destination: stage.path));
          await _upgradeStagedDatabase(stage);
          await _validate(stage, normalize: true);
          await _readPreferences(stage);
          await _publishMarker(stage, _ready);
          ready = true;
        } finally {
          if (!ready) {
            try {
              await stage.delete(recursive: true);
            } on FileSystemException {
              // A generation without its ready marker is never activated.
            }
          }
        }
      });
    } finally {
      _preparing.remove(container);
    }
  }

  /// Called on launch before any DAO resolves the library. All candidate data
  /// is validated before the marker becomes visible. A failed import leaves
  /// the old database and assets usable exactly where they were.
  Future<({bool activated, bool failed, Map<String, dynamic>? preferences})>
      activateQueued({
    Future<void> Function(Map<String, dynamic>)? applyPreferences,
  }) async {
    final root = _restoreRoot(container);
    if (!await root.exists()) {
      return (activated: false, failed: false, preferences: null);
    }
    return _withLock(root, () async {
      final state = await _scan(root);
      if (state.pending.isEmpty) {
        final active = state.active;
        final previous = active == null ||
                await File(p.join(active.path, _preferencesDone)).exists()
            ? null
            : await _readPreferences(active);
        final failed = active != null &&
            !await _applyPreferences(active, previous, applyPreferences);
        return (activated: false, failed: failed, preferences: previous);
      }
      if (state.pending.length != 1) {
        throw StateError('Multiple pending backup imports');
      }
      final candidate = state.pending.single;
      Map<String, dynamic>? preferences;
      try {
        await _validate(candidate, normalize: false);
        preferences = await _readPreferences(candidate);
      } catch (e) {
        await _publishMarker(candidate, _failed);
        debugPrint('Cannot activate the pending backup: ${e.runtimeType}');
        return (activated: false, failed: true, preferences: null);
      }
      // If committing the marker is interrupted, the candidate remains
      // pending and the next startup retries; the earlier receipt still wins.
      await _publishMarker(candidate, 'active-${state.serial + 1}');
      final failed =
          !await _applyPreferences(candidate, preferences, applyPreferences);
      return (activated: true, failed: failed, preferences: preferences);
    });
  }

  Future<bool> _applyPreferences(
      Directory library,
      Map<String, dynamic>? preferences,
      Future<void> Function(Map<String, dynamic>)? apply) async {
    if (preferences == null || apply == null) return true;
    try {
      await apply(preferences);
      await _publishMarker(library, _preferencesDone);
      return true;
    } catch (e) {
      // The database and books are already together. Retry restoring only
      // preferences next time without replacing either library.
      debugPrint('Could not restore backup settings: ${e.runtimeType}');
      return false;
    }
  }

  Future<void> _upgradeStagedDatabase(Directory dir) async {
    final upgrade = upgradeDatabase;
    if (upgrade == null) return;
    final path = p.join(dir.path, 'databases', backupDatabaseName);
    final file = File(path);
    if (!await file.exists() || await file.length() == 0) {
      throw const FormatException('This ZIP does not contain a database');
    }
    final inspect = await factory.openDatabase(path,
        options: OpenDatabaseOptions(singleInstance: false));
    late final int version;
    try {
      version = (await inspect.rawQuery('PRAGMA user_version'))
          .single
          .values
          .single as int;
    } finally {
      await inspect.close();
    }
    if (version == databaseVersion) return;
    if (version < 1 || version > databaseVersion) {
      throw FormatException('Unsupported backup database version $version');
    }
    final db = await factory.openDatabase(path,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: databaseVersion,
          onUpgrade: (db, from, to) => upgrade(db, from, to, dir.path),
        ));
    await db.close();
    if (version < 4) {
      // The original v3 migration clears an obsolete reader style. Update
      // only the archived preferences, not the currently running reader.
      final preferences = await _readPreferences(dir);
      if (preferences != null && preferences.containsKey('readStyle')) {
        preferences.remove('readStyle');
        await File(p.join(dir.path, backupPreferencesName))
            .writeAsString(jsonEncode(preferences), flush: true);
      }
    }
  }

  Future<void> _validate(Directory dir, {required bool normalize}) async {
    final file = File(p.join(dir.path, 'databases', backupDatabaseName));
    if (!await file.exists() || await file.length() == 0) {
      throw const FormatException('This ZIP does not contain a database');
    }
    final db = await factory.openDatabase(file.path,
        options:
            OpenDatabaseOptions(singleInstance: false, readOnly: !normalize));
    try {
      final check = await db.rawQuery('PRAGMA quick_check');
      if (check.length != 1 || check.single.values.single != 'ok') {
        throw const FormatException(
            'The backup database failed SQLite verification');
      }
      final schemaVersion =
          (await db.rawQuery('PRAGMA user_version')).single.values.single;
      if (schemaVersion != databaseVersion) {
        throw FormatException(
            'Backup database version $schemaVersion does not match $databaseVersion. '
            'Restore using a compatible Anx Reader version, then upgrade and export again.');
      }
      final tables = (await db
              .rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
          .map((row) => row['name'])
          .toSet();
      if (!tables.containsAll(
          ['tb_books', 'tb_notes', 'tb_groups', 'tb_reading_time'])) {
        throw const FormatException(
            'This database is not an Anx Reader library');
      }
      if (normalize) {
        // Older exports sometimes included a WAL file. Let SQLite replay it
        // within this generation and flush it before publishing the marker.
        final checkpoint = await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
        if (checkpoint.isNotEmpty && checkpoint.single['busy'] != 0) {
          throw const FormatException(
              'Could not checkpoint the backup database');
        }
      }
    } finally {
      await db.close();
    }
  }

  Future<Map<String, dynamic>?> _readPreferences(Directory dir) async {
    final file = File(p.join(dir.path, backupPreferencesName));
    if (!await file.exists()) return null;
    final preferences = jsonDecode(await file.readAsString());
    if (preferences is! Map<String, dynamic>) {
      throw const FormatException('This ZIP contains invalid settings');
    }
    return preferences;
  }
}

Future<void> _extractBackup(({String zip, String destination}) input) async {
  final source = InputFileStream(input.zip);
  Archive? archive;
  try {
    archive = ZipDecoder().decodeBuffer(source);
    final directories = [...backupAssetFolders, 'databases'];
    for (final name in directories) {
      Directory(p.join(input.destination, name)).createSync();
    }
    final names = <String>{};
    for (final entry in archive) {
      final name = entry.name.replaceFirst(RegExp(r'/+$'), '');
      final components = name.split('/');
      if (components.isEmpty ||
          components.any((part) =>
              part.isEmpty ||
              part == '.' ||
              part == '..' ||
              part.contains(':') ||
              part.contains('\\') ||
              part.contains('\u0000')) ||
          entry.isSymbolicLink) {
        throw const FormatException('Invalid backup ZIP filename');
      }
      final category = components.first;
      if (!directories.contains(category) && name != backupPreferencesName) {
        continue; // Ignore unrelated legacy metadata.
      }
      if (category == 'databases' &&
          entry.isFile &&
          name != 'databases/$backupDatabaseName' &&
          name != 'databases/$backupDatabaseName-wal') {
        continue; // SHM is transient; SQLite will rebuild it if necessary.
      }
      final full = p.joinAll([input.destination, ...components]);
      if (!p.isWithin(input.destination, full) ||
          !names.add(name.toLowerCase())) {
        throw const FormatException('Ambiguous backup ZIP filename');
      }
      if (!entry.isFile) {
        Directory(full).createSync(recursive: true);
      } else {
        File(full).parent.createSync(recursive: true);
        final out = OutputFileStream(full);
        try {
          entry.writeContent(out);
        } finally {
          out.closeSync();
        }
        if (File(full).lengthSync() != entry.size) {
          throw const FormatException('Incomplete backup ZIP file');
        }
        final expectedCrc = entry.crc32;
        if (expectedCrc != null) {
          var crc = 0;
          final read = File(full).openSync();
          try {
            while (true) {
              final bytes = read.readSync(128 * 1024);
              if (bytes.isEmpty) break;
              crc = getCrc32(bytes, crc);
            }
          } finally {
            read.closeSync();
          }
          if (crc != expectedCrc) {
            throw const FormatException(
                'A backup ZIP file failed its checksum');
          }
        }
      }
    }
  } finally {
    archive?.clearSync();
    await source.close();
  }
}
