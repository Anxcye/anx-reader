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
