import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/utils/get_path/storage_migration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory sandbox;
  late Directory source;
  late Directory target;
  late String srcDb;
  late Database writer;

  Future<List<String?>> notes(String database) async {
    final db = await databaseFactoryFfi.openDatabase(database,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
    try {
      return (await db.query('tb_notes', orderBy: 'id'))
          .map((row) => row['body'] as String?)
          .toList();
    } finally {
      await db.close();
    }
  }

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('anx-migration-test-');
    source = await Directory(p.join(sandbox.path, 'source')).create();
    target = await Directory(p.join(sandbox.path, "target d'Essai")).create();
    srcDb = p.join(source.path, 'databases', 'app_database.db');
    await Directory(p.dirname(srcDb)).create();
    writer = await databaseFactoryFfi.openDatabase(srcDb,
        options: OpenDatabaseOptions(singleInstance: false));
    await writer.rawQuery('PRAGMA journal_mode=WAL');
    await writer.rawQuery('PRAGMA wal_autocheckpoint=0');
    await writer
        .execute('CREATE TABLE tb_books(id INTEGER PRIMARY KEY, title TEXT)');
    await writer
        .execute('CREATE TABLE tb_notes(id INTEGER PRIMARY KEY, body TEXT)');
    await writer.insert('tb_books', {'title': 'Synthetic EPUB'});
    await writer.insert('tb_notes', {'body': 'Initial note'});
    final books = await Directory(p.join(source.path, 'file')).create();
    await File(p.join(books.path, 'sample.epub')).writeAsString('fixture book');
    SharedPreferences.setMockInitialValues({'customStoragePath': source.path});
    await Prefs().initPrefs();
  });

  tearDown(() async {
    if (writer.isOpen) await writer.close();
    await sandbox.delete(recursive: true);
  });

  test(
      'settings only queue; startup keeps latest committed WAL and original library',
      () async {
    await queueStorageMigration(source.path, target.path);
    expect(hasPendingStorageMigration, isTrue);
    expect(Prefs().customStoragePath, source.path);
    expect(await target.list().isEmpty, isTrue);
    await writer
        .insert('tb_notes', {'body': 'Note added after clicking migrate'});
    expect(await File('$srcDb-wal').length(), greaterThan(0));

    await completePendingStorageMigration();

    final newPath = Prefs().customStoragePath!;
    expect(storageMigrationStartup, StorageMigrationStartup.switched);
    expect(hasPendingStorageMigration, isFalse);
    expect(p.isWithin(await target.resolveSymbolicLinks(), newPath), isTrue);
    expect(await notes(p.join(newPath, 'databases', 'app_database.db')),
        ['Initial note', 'Note added after clicking migrate']);
    expect(await notes(srcDb),
        ['Initial note', 'Note added after clicking migrate']);
    expect(await File(p.join(newPath, 'file', 'sample.epub')).readAsString(),
        'fixture book');
    expect(
        await File(p.join(source.path, 'file', 'sample.epub')).readAsString(),
        'fixture book');
  });

  test(
      'copy interrupted before verification leaves both old path and user files',
      () async {
    final request =
        await StorageMigrationRequest.create(source.path, target.path);
    final sentinel = File(p.join(target.path, 'untouched.txt'));
    await sentinel.writeAsString('user data');
    var switched = false;
    await expectLater(
        migrateStorageAtStartup(
          request,
          beforeVerification: (_) async =>
              throw StateError('simulated interruption'),
          switchPath: (_) async => switched = true,
        ),
        throwsStateError);
    expect(switched, isFalse);
    expect(await sentinel.readAsString(), 'user data');
    expect(await target.list().length, 1);
    expect(await notes(srcDb), ['Initial note']);
  });

  test('a damaged snapshot never replaces the original library', () async {
    final request =
        await StorageMigrationRequest.create(source.path, target.path);
    var switched = false;
    await expectLater(
        migrateStorageAtStartup(
          request,
          beforeVerification: (stage) async {
            await File(p.join(stage, 'databases', 'app_database.db'))
                .writeAsString('This is deliberately not a database');
          },
          switchPath: (_) async => switched = true,
        ),
        throwsA(anything));
    expect(switched, isFalse);
    expect(await target.list().isEmpty, isTrue);
    expect(await notes(srcDb), ['Initial note']);
  });

  test('writer changing source during copy prevents switching', () async {
    final request =
        await StorageMigrationRequest.create(source.path, target.path);
    var switched = false;
    await expectLater(
        migrateStorageAtStartup(
          request,
          beforeVerification: (_) async {
            await writer.insert('tb_notes', {'body': 'Concurrent newer note'});
          },
          switchPath: (_) async => switched = true,
        ),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', contains('changed'))));
    expect(switched, isFalse);
    expect(await target.list().isEmpty, isTrue);
    expect(await notes(srcDb), ['Initial note', 'Concurrent newer note']);
  });

  test(
      'failed path commit does not delete either library or overwrite on retry',
      () async {
    final request =
        await StorageMigrationRequest.create(source.path, target.path);
    await expectLater(
        migrateStorageAtStartup(
          request,
          switchPath: (_) async =>
              throw StateError('simulated failed preference write'),
        ),
        throwsStateError);
    expect(Prefs().customStoragePath, source.path);
    expect(await notes(srcDb), ['Initial note']);
    final publishedDb =
        p.join(request.libraryPath, 'databases', 'app_database.db');
    expect(await notes(publishedDb), ['Initial note']);
    var switched = false;
    await expectLater(
        migrateStorageAtStartup(request,
            switchPath: (_) async => switched = true),
        throwsA(isA<FileSystemException>()));
    expect(switched, isFalse);
    expect(await notes(publishedDb), ['Initial note']);
  });

  test('a missing disk at startup leaves the original active', () async {
    await queueStorageMigration(source.path, target.path);
    await target.delete();
    await completePendingStorageMigration();
    expect(storageMigrationStartup, StorageMigrationStartup.failed);
    expect(hasPendingStorageMigration, isFalse);
    expect(Prefs().customStoragePath, source.path);
    expect(await notes(srcDb), ['Initial note']);
  });

  test('same and nested target paths are rejected', () async {
    final nested = await Directory(p.join(source.path, 'internal')).create();
    await expectLater(queueStorageMigration(source.path, source.path),
        throwsA(isA<FileSystemException>()));
    await expectLater(queueStorageMigration(source.path, nested.path),
        throwsA(isA<FileSystemException>()));
    expect(hasPendingStorageMigration, isFalse);
  });
}
