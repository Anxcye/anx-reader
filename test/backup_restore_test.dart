import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/dao/database.dart';
import 'package:anx_reader/utils/get_path/backup_restore.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory temp;
  late String container;
  const version = 7;
  const tables = ['tb_books', 'tb_notes', 'tb_groups', 'tb_reading_time'];
  String dbPath(String library) =>
      p.join(library, 'databases', backupDatabaseName);
  BackupRestore service() => BackupRestore(
        container: container,
        factory: databaseFactoryFfi,
        databaseVersion: version,
      );

  Future<Database> fixture(
    String path,
    String label, {
    int schema = version,
  }) async {
    await File(path).parent.create(recursive: true);
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    for (final table in tables) {
      await db.execute('CREATE TABLE $table (name TEXT)');
    }
    await db.insert('tb_books', {'name': label});
    await db.execute('PRAGMA user_version = $schema');
    return db;
  }

  Future<File> archiveFor(
    String label, {
    bool missing = false,
    bool invalid = false,
    bool wal = false,
    int schema = version,
    Object? prefs,
  }) async {
    final dir = await temp.createTemp('fixture-');
    final zip = Archive();
    void add(String file, List<int> bytes) =>
        zip.addFile(ArchiveFile(file, bytes.length, bytes));
    for (final folder in ['file', 'cover']) {
      add('$folder/sentinel', utf8.encode('$folder:$label'));
    }
    if (!missing) {
      final path = dbPath(dir.path);
      final entry = 'databases/$backupDatabaseName';
      if (invalid) {
        add(entry, utf8.encode('not sqlite'));
      } else {
        final db = await fixture(path, label, schema: schema);
        try {
          if (wal) {
            await db.rawQuery('PRAGMA journal_mode = WAL');
            await db.rawQuery('PRAGMA wal_autocheckpoint = 0');
            await db.insert('tb_books', {'name': 'committed-wal'});
            add(entry, await File(path).readAsBytes());
            add('$entry-wal', await File('$path-wal').readAsBytes());
          }
        } finally {
          await db.close();
        }
        if (!wal) add(entry, await File(path).readAsBytes());
      }
    }
    if (prefs != null)
      add(backupPreferencesName, utf8.encode(jsonEncode(prefs)));
    return File(p.join(dir.path, 'fixture.zip'))
        .writeAsBytes(ZipEncoder().encode(zip)!);
  }

  Future<void> checkLibrary(
    String path,
    String label, {
    bool hasWalRow = false,
  }) async {
    final db = await databaseFactoryFfi.openDatabase(
      dbPath(path),
      options: OpenDatabaseOptions(singleInstance: false, readOnly: true),
    );
    try {
      final books = await db.query('tb_books', orderBy: 'rowid');
      expect(books.map((row) => row['name']), [
        label,
        if (hasWalRow) 'committed-wal',
      ]);
    } finally {
      await db.close();
    }
    for (final folder in ['file', 'cover']) {
      expect(
        await File(p.join(path, folder, 'sentinel')).readAsString(),
        '$folder:$label',
      );
    }
  }

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('anx-restore-test-');
    container = p.join(temp.path, 'original');
    await (await fixture(dbPath(container), 'old')).close();
    for (final folder in ['file', 'cover']) {
      final file = File(p.join(container, folder, 'sentinel'));
      await file.parent.create(recursive: true);
      await file.writeAsString('$folder:old');
    }
  });

  tearDown(() async => temp.delete(recursive: true));

  test(
    'queue preserves current library; launch activates valid WAL and prefs',
    () async {
      final originalBytes = await File(dbPath(container)).readAsBytes();
      final zip = await archiveFor('first', wal: true, prefs: {'locale': 'fa'});
      await service().queue(zip);
      expect(await activeBackupLibraryPath(container), container);
      await checkLibrary(container, 'old');
      expect(await File(dbPath(container)).readAsBytes(), originalBytes);
      await expectLater(service().queue(zip), throwsStateError);

      final result = await service().activateQueued();
      expect(result.activated, isTrue);
      expect(result.failed, isFalse);
      expect(result.preferences, {'locale': 'fa'});
      final first = await activeBackupLibraryPath(container);
      expect(first, isNot(container));
      await checkLibrary(first, 'first', hasWalRow: true);

      await service().queue(await archiveFor('second'));
      expect(await activeBackupLibraryPath(container), first);
      expect(await service().activateQueued(), (
        activated: true,
        failed: false,
        preferences: null,
      ));
      final second = await activeBackupLibraryPath(container);
      expect(second, isNot(first));
      await checkLibrary(second, 'second');
      await checkLibrary(first, 'first', hasWalRow: true);
      await checkLibrary(container, 'old');
      expect(await File(dbPath(container)).readAsBytes(), originalBytes);
    },
  );

  test(
    'corrupted queued database does not displace active library or retry',
    () async {
      await service().queue(await archiveFor('first'));
      expect((await service().activateQueued()).activated, isTrue);
      final first = await activeBackupLibraryPath(container);
      await service().queue(await archiveFor('damaged'));
      final candidates = Directory(p.join(container, '.anx-backup-restores'))
          .listSync()
          .whereType<Directory>()
          .where(
            (dir) =>
                dir.path != first &&
                File(p.join(dir.path, 'ready-v1')).existsSync(),
          );
      await File(dbPath(candidates.single.path)).writeAsString('corrupt');
      expect(await service().activateQueued(), (
        activated: false,
        failed: true,
        preferences: null,
      ));
      expect(await activeBackupLibraryPath(container), first);
      await checkLibrary(first, 'first');
      expect(await service().activateQueued(), (
        activated: false,
        failed: false,
        preferences: null,
      ));
    },
  );

  test(
    'missing, invalid, older database and malformed prefs never queue',
    () async {
      for (final file in [
        await archiveFor('missing', missing: true),
        await archiveFor('invalid', invalid: true),
        await archiveFor('older', schema: version - 1),
        await archiveFor('no prefs map', prefs: []),
      ]) {
        await expectLater(service().queue(file), throwsA(isA<Exception>()));
        expect(await activeBackupLibraryPath(container), container);
        expect((await service().activateQueued()).activated, isFalse);
        await checkLibrary(container, 'old');
      }
    },
  );
  test('upgrades a v2 ZIP in staging and moves only its archived assets',
      () async {
    final source = await temp.createTemp('legacy');
    final dbFile = File(dbPath(source.path));
    await dbFile.parent.create(recursive: true);
    final db = await databaseFactoryFfi.openDatabase(dbFile.path);
    try {
      await db.execute(createBookSQL);
      await db.execute(createNoteSQL);
      await db.execute(createThemeSQL);
      await db.execute(createStyleSQL);
      await db.execute(createReadingTimeSQL);
      await db.execute('ALTER TABLE tb_books ADD COLUMN rating REAL');
      await db.insert('tb_books', {
        'title': 'old-format EPUB',
        'file_path': 'file/Old Book',
        'cover_path': 'cover/Old Book',
      });
      await db.insert('tb_notes', {'book_id': 1, 'content': 'older note'});
      await db.execute('PRAGMA user_version = 2');
    } finally {
      await db.close();
    }
    final zip = Archive();
    void add(String name, List<int> bytes) =>
        zip.addFile(ArchiveFile(name, bytes.length, bytes));
    add('databases/$backupDatabaseName', await dbFile.readAsBytes());
    add('file/Old Book', utf8.encode('archived EPUB bytes'));
    add('cover/Old Book', utf8.encode('archived cover bytes'));
    final archivedPreferences = jsonEncode({
      'readStyle': {'type': 'string', 'value': 'v2-only style'},
      'language': {'type': 'string', 'value': 'en'},
    });
    add(backupPreferencesName, utf8.encode(archivedPreferences));
    final input = await File(p.join(source.path, 'legacy.zip'))
        .writeAsBytes(ZipEncoder().encode(zip)!);
    final restore = BackupRestore(
      container: container,
      factory: databaseFactoryFfi,
      databaseVersion: currentDbVersion,
      upgradeDatabase: (db, from, to, root) =>
          DBHelper().onUpgradeDatabase(db, from, to, stagedBackupRoot: root),
    );
    await restore.queue(input);
    expect(await activeBackupLibraryPath(container), container);
    await checkLibrary(container, 'old');
    final result = await restore.activateQueued();
    expect(result.activated, isTrue);
    expect(result.preferences!.keys, ['language']);
    final active = await activeBackupLibraryPath(container);
    final restored = await databaseFactoryFfi.openDatabase(dbPath(active),
        options: OpenDatabaseOptions(readOnly: true));
    try {
      expect(await restored.getVersion(), currentDbVersion);
      final row = (await restored.query('tb_books')).single;
      expect(row['file_path'], 'file/Old_Book.epub');
      expect(row['cover_path'], 'cover/Old_Book.png');
      expect(
          await File(p.join(active, row['file_path']! as String))
              .readAsString(),
          'archived EPUB bytes');
      expect(
          await File(p.join(active, row['cover_path']! as String))
              .readAsString(),
          'archived cover bytes');
      expect(
          (await restored.query('tb_notes')).single['content'], 'older note');
    } finally {
      await restored.close();
    }
    final retry = await restore.activateQueued(applyPreferences: (_) async {
      throw StateError('simulated settings write interruption');
    });
    expect(retry.failed, isTrue);
    final retryApplied = await restore.activateQueued(
      applyPreferences: (prefs) async => expect(prefs.keys, ['language']),
    );
    expect(retryApplied.failed, isFalse);
    expect((await restore.activateQueued()).preferences, isNull);
    await checkLibrary(container, 'old');
  });
}
