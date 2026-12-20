import 'dart:async';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/database.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;

  @override
  Future<String> getApplicationDocumentsPath() async => path;

  @override
  Future<String> getApplicationSupportPath() async => path;
}

class _ControlledDatabase extends Fake implements Database {
  final firstClose = Completer<void>();
  var closeCount = 0;

  @override
  bool isOpen = true;

  @override
  Future<void> close() async {
    if (++closeCount == 1) await firstClose.future;
    isOpen = false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  Future<Database> open() =>
      databaseFactoryFfiNoIsolate.openDatabase(inMemoryDatabasePath);

  test(
    'concurrent startup opens once, close waits, then a new request reopens',
    () async {
      final ready = Completer<void>();
      var count = 0;
      final connection = DatabaseConnection(() async {
        count++;
        await ready.future;
        return open();
      });
      addTearDown(connection.close);
      final all = List.generate(12, (_) => connection.get());
      expect(all.toSet(), hasLength(1));
      final closing = connection.close();
      expect(connection.close(), same(closing));
      final next = connection.get();
      expect(count, 1);
      ready.complete();
      final first = await all.first;
      await closing;
      expect(first.isOpen, isFalse);
      expect((await next).isOpen, isTrue);
      expect(connection.get(), completion(same(await next)));
      expect(count, 2);
    },
  );

  test('a synchronous reentrant open sees the published future', () async {
    late DatabaseConnection connection;
    Future<Database>? nested;
    var opens = 0;
    connection = DatabaseConnection(() {
      if (++opens == 1) nested = connection.get();
      return open();
    });
    addTearDown(connection.close);
    final first = connection.get();
    expect(nested, same(first));
    expect((await first).isOpen, isTrue);
    expect(opens, 1);
  });

  test('failed close retains its live handle until retry succeeds', () async {
    final db = _ControlledDatabase();
    final replacement = _ControlledDatabase()..firstClose.complete();
    var opens = 0;
    final connection = DatabaseConnection(
      () async => ++opens == 1 ? db : replacement,
    );
    addTearDown(connection.close);
    expect(await connection.get(), same(db));

    final closing = connection.close();
    final pending = connection.get();
    final failedClose = expectLater(closing, throwsStateError);
    final failedPending = expectLater(pending, throwsStateError);
    expect(opens, 1);
    db.firstClose.completeError(StateError('fixture'));
    await failedClose;
    await failedPending;
    expect(await connection.get(), same(db));
    expect(opens, 1);

    await connection.close();
    expect(db.isOpen, isFalse);
    expect(await connection.get(), same(replacement));
    expect(opens, 2);
  });

  test('a close racing a failed startup open allows queued retry', () async {
    final first = Completer<Database>();
    var opens = 0;
    final connection = DatabaseConnection(
      () => ++opens == 1 ? first.future : open(),
    );
    addTearDown(connection.close);
    final failure = expectLater(connection.get(), throwsStateError);
    final closing = connection.close();
    final retry = connection.get();
    first.completeError(StateError('fixture'));
    await failure;
    await closing;
    expect((await retry).isOpen, isTrue);
    expect(opens, 2);
  });

  test('a failed open can be retried', () async {
    var count = 0;
    final db = DatabaseConnection(() {
      if (count++ == 0) throw StateError('fixture');
      return open();
    });
    addTearDown(db.close);
    await expectLater(db.get(), throwsStateError);
    expect((await db.get()).isOpen, isTrue);
    expect(count, 2);
  });

  test(
    'fresh v7 schema is complete before use and existing files are untouched',
    () async {
      final previous = documentPath;
      final previousProvider = PathProviderPlatform.instance;
      final previousFactory = databaseFactoryOrNull;
      final dir = await Directory.systemTemp.createTemp('anx-new-db-');
      addTearDown(() async {
        await DBHelper.close();
        documentPath = previous;
        PathProviderPlatform.instance = previousProvider;
        invalidateDocumentsPathCache();
        databaseFactoryOrNull = previousFactory;
        await dir.delete(recursive: true);
      });
      SharedPreferences.setMockInitialValues({});
      await Prefs().initPrefs();
      PathProviderPlatform.instance = _TestPaths(dir.path);
      if (Platform.isMacOS) databaseFactoryOrNull = databaseFactoryFfiNoIsolate;
      await initBasePath(refresh: true);
      final file = await File(
        p.join(getFileDir().path, 'sample with spaces.epub'),
      ).writeAsString('fixture');

      final opening = DBHelper().initDB();
      expect(DBHelper().database, same(opening));
      final db = await opening;
      expect(await db.getVersion(), currentDbVersion);
      expect(await db.rawQuery('PRAGMA quick_check'), [
        {'quick_check': 'ok'},
      ]);
      expect((await db.query('tb_groups')).single['id'], 0);
      expect(
        await db.query('tb_books', columns: ['group_id', 'rating', 'file_md5']),
        isEmpty,
      );
      expect(await db.query('tb_notes', columns: ['reader_note']), isEmpty);
      await DBHelper.close();
      expect(db.isOpen, isFalse);
      final reopened = await DBHelper().database;
      expect(await reopened.getVersion(), currentDbVersion);
      expect(await file.readAsString(), 'fixture');
    },
  );
}
