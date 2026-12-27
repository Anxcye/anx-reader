import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/page/settings_page/sync.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/utils/get_path/backup_restore.dart';
import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('the export runs in a background isolate and import accepts the ZIP',
      () async {
    final temp = await Directory.systemTemp.createTemp('anx export ');
    addTearDown(() => temp.delete(recursive: true));
    final library = p.join(temp.path, 'library');
    final databases = p.join(library, 'databases');
    for (final folder in [...backupAssetFolders, 'databases']) {
      await Directory(p.join(library, folder)).create(recursive: true);
    }
    await File(p.join(library, 'file', 'book.epub')).writeAsString('book');
    final font = File(p.join(library, 'font', 'family', 'regular.ttf'));
    await font.create(recursive: true);

    final db = await databaseFactoryFfi.openDatabase(
      p.join(databases, backupDatabaseName),
      options: OpenDatabaseOptions(singleInstance: false),
    );
    for (final table in [
      'tb_books',
      'tb_notes',
      'tb_groups',
      'tb_reading_time'
    ]) {
      await db.execute('CREATE TABLE $table (name TEXT)');
    }
    await db.execute('PRAGMA user_version = 7');
    await db.close();

    final prefs = File(p.join(temp.path, backupPreferencesName));
    await prefs.writeAsString('{}');

    // Like the app: no plugins or preferences are available in the isolate.
    final zip = File(await compute(createZipFile, {
      'tempDirPath': temp.path,
      'documentsPath': library,
      'databasesDirPath': databases,
      'prefsBackupFilePath': prefs.path,
    }));

    final input = InputFileStream(zip.path);
    final names = ZipDirectory.read(input)
        .fileHeaders
        .map((header) => header.filename)
        .toList();
    await input.close();
    expect(
        names,
        containsAll([
          'file/book.epub',
          'font/family/regular.ttf',
          'databases/$backupDatabaseName',
          backupPreferencesName,
        ]));
    expect(names.toSet().length, names.length, reason: 'no entry twice');

    final restore = BackupRestore(
      container: p.join(temp.path, 'restored'),
      factory: databaseFactoryFfi,
      databaseVersion: 7,
    );
    await restore.queue(zip);
    expect((await restore.activateQueued()).activated, isTrue);
  });
  test(
      'isolated exports clean their own preferences and ZIP on save/cancel/failure/retry',
      () async {
    final fixture = await _Fixture.create();
    addTearDown(() => fixture.root.delete(recursive: true));

    Future<String?> export(Future<String?> Function(File) save) =>
        exportBackupToDestination(
          tempDir: fixture.cache,
          documentsPath: fixture.library.path,
          databasesDirPath: fixture.db.path,
          preferences: {'synthetic': true},
          ohos: false,
          save: save,
        );

    var saveCalls = 0;
    final destination = File(p.join(fixture.root.path, 'saved.zip'));
    expect(
        await export((zip) async {
          saveCalls++;
          expect(zip.existsSync(), isTrue);
          expect(
              File(p.join(zip.parent.path, backupPreferencesName)).existsSync(),
              isTrue);
          await zip.copy(destination.path);
          return destination.path;
        }),
        destination.path);
    expect(saveCalls, 1);
    expect(await fixture.cache.list().toList(), isEmpty);
    final original = await destination.readAsBytes();
    expect(
        await export((zip) async {
          saveCalls++;
          return null; // User canceled the system picker.
        }),
        isNull);
    expect(await fixture.cache.list().toList(), isEmpty);
    await expectLater(export((zip) async {
      saveCalls++;
      throw const FileSystemException('synthetic destination failure');
    }), throwsA(isA<FileSystemException>()));
    expect(await fixture.cache.list().toList(), isEmpty);
    expect(await destination.readAsBytes(), original);

    // A missing database is an error, not an incomplete archive. The saver
    // must not run, and the next attempt must be able to succeed.
    final dbFile = File(p.join(fixture.db.path, backupDatabaseName));
    await dbFile.delete();
    await expectLater(export((zip) async {
      saveCalls++;
      return 'unexpected';
    }), throwsA(isA<FileSystemException>()));
    expect(saveCalls, 3);
    expect(await fixture.cache.list().toList(), isEmpty);
    await dbFile.writeAsString('retry-db');
    expect(
        await export((zip) async {
          saveCalls++;
          return null;
        }),
        isNull);
    expect(saveCalls, 4);
    expect(await fixture.cache.list().toList(), isEmpty);
    expect(
        await File(p.join(fixture.library.path, 'file', 'book.epub'))
            .readAsString(),
        'synthetic-book');
    expect(await dbFile.readAsString(), 'retry-db');
  });

  test('concurrent exports use independent ZIP and preferences staging',
      () async {
    final fixture = await _Fixture.create();
    addTearDown(() => fixture.root.delete(recursive: true));
    final paths = <String>{};
    final bothReady = Completer<void>();
    Future<String?> export(String marker) => exportBackupToDestination(
          tempDir: fixture.cache,
          documentsPath: fixture.library.path,
          databasesDirPath: fixture.db.path,
          preferences: {'marker': marker},
          ohos: false,
          save: (file) async {
            paths.add(file.path);
            if (paths.length == 2) bothReady.complete();
            await bothReady.future.timeout(const Duration(seconds: 10));
            final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
            final prefs = archive.findFile(backupPreferencesName)!;
            expect(jsonDecode(utf8.decode(prefs.content)), {'marker': marker});
            return marker;
          },
        );
    expect(await Future.wait([export('a'), export('b')]), ['a', 'b']);
    expect(paths, hasLength(2));
    expect(await fixture.cache.list().toList(), isEmpty);
  });

  test('OHOS database gets its canonical ZIP path and no unrelated files',
      () async {
    final fixture = await _Fixture.create();
    addTearDown(() => fixture.root.delete(recursive: true));
    final systemDb =
        await Directory(p.join(fixture.root.path, 'system-db')).create();
    await File(p.join(systemDb.path, backupDatabaseName)).writeAsString('db');
    await File(p.join(systemDb.path, 'unrelated.db'))
        .writeAsString('unrelated');
    await exportBackupToDestination(
      tempDir: fixture.cache,
      documentsPath: fixture.library.path,
      databasesDirPath: systemDb.path,
      preferences: {},
      ohos: true,
      save: (file) async {
        final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
        final names = archive.files.map((file) => file.name).toList();
        expect(names.where((name) => name == 'databases/$backupDatabaseName'),
            hasLength(1));
        expect(names.any((name) => name.contains('unrelated.db')), isFalse);
        expect(names, containsAll(['file/book.epub', backupPreferencesName]));
        return null;
      },
    );
    expect(await fixture.cache.list().toList(), isEmpty);
  });
  testWidgets('actual Settings Export closes loading and permits retry/cancel',
      (tester) async {
    final fixture = await tester.runAsync(_Fixture.create);
    expect(fixture, isNotNull);
    final f = fixture!;
    final previousPath = PathProviderPlatform.instance;
    final downloads = Directory(p.join(f.root.path, 'downloads'))..createSync();
    final picker = _ExportPicker(downloads);
    PathProviderPlatform.instance = _ExportPaths(f, downloads);
    FilePicker.platform = picker;
    SharedPreferences.setMockInitialValues({'synthetic': 'backup'});
    invalidateDocumentsPathCache();
    addTearDown(() {
      PathProviderPlatform.instance = previousPath;
      invalidateDocumentsPathCache();
      f.root.deleteSync(recursive: true);
    });
    await tester.runAsync(() async => Prefs().initPrefs());
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
      navigatorKey: navigatorKey,
      locale: const Locale('en'),
      supportedLocales: L10n.supportedLocales,
      localizationsDelegates: L10n.localizationsDelegates,
      builder: (context, child) => ReaderComponentTheme(
        motion: false,
        child: AnxToast.wrap(context, child!),
      ),
      home: const Scaffold(body: SyncSetting()),
    )));
    await tester.pumpAndSettle();
    final l10n = L10n.of(navigatorKey.currentContext!);
    final button = find.text(l10n.exportAndImportExport);
    await tester.ensureVisible(button);
    final database = File(p.join(f.db.path, backupDatabaseName));

    Future<void> waitUntil(bool Function() condition) async {
      for (var spin = 0; spin < 220; spin++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pump();
        if (condition()) return;
      }
      fail('Export did not reach expected UI state');
    }

    database.deleteSync();
    await tester.runAsync(() => tester.tap(button));
    await waitUntil(() => find
        .textContaining('Backup database is missing')
        .evaluate()
        .isNotEmpty);
    expect(find.byType(ReaderDialog), findsNothing);
    expect(f.cache.listSync(), isEmpty);
    expect(downloads.listSync(), isEmpty);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    database.writeAsStringSync('synthetic-db');
    await tester.runAsync(() => tester.tap(button));
    await waitUntil(() =>
        downloads
            .listSync()
            .whereType<File>()
            .any((file) => file.path.endsWith('.zip')) &&
        f.cache.listSync().isEmpty);
    expect(find.byType(ReaderDialog), findsNothing);
    final saved = downloads.listSync().whereType<File>().single;
    expect(p.basename(saved.path), startsWith('AnxReader-Backup-'));
    final archive = ZipDecoder().decodeBytes(saved.readAsBytesSync());
    expect(archive.findFile('databases/$backupDatabaseName'), isNotNull);
    expect(archive.findFile(backupPreferencesName), isNotNull);
    expect(database.readAsStringSync(), 'synthetic-db');
    expect(find.text(l10n.exportTo(saved.path)), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // On macOS the actual saveFileToDownload path uses the mocked picker.
    // Windows/Linux export directly; the helper test covers cancellation there.
    if (Platform.isMacOS) {
      picker.cancel = true;
      await tester.runAsync(() => tester.tap(button));
      await waitUntil(() => picker.calls == 2 && f.cache.listSync().isEmpty);
      expect(find.byType(ReaderDialog), findsNothing);
      expect(downloads.listSync(), hasLength(1));
      expect(find.text(l10n.commonCanceled), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}

class _Fixture {
  _Fixture(this.root, this.library, this.db, this.cache);
  final Directory root, library, db, cache;

  static Future<_Fixture> create() async {
    final root = await Directory.systemTemp.createTemp('anx export fixture ');
    final library =
        await Directory(p.join(root.path, 'custom library')).create();
    final db = await Directory(p.join(library.path, 'databases')).create();
    final cache = await Directory(p.join(root.path, 'cache')).create();
    for (final folder in backupAssetFolders) {
      await Directory(p.join(library.path, folder)).create();
    }
    await File(p.join(library.path, 'file', 'book.epub'))
        .writeAsString('synthetic-book');
    await File(p.join(db.path, backupDatabaseName))
        .writeAsString('synthetic-db');
    return _Fixture(root, library, db, cache);
  }
}

class _ExportPaths extends PathProviderPlatform {
  _ExportPaths(this.fixture, this.downloads);
  final _Fixture fixture;
  final Directory downloads;
  @override
  Future<String> getApplicationDocumentsPath() async => fixture.library.path;
  @override
  Future<String> getApplicationSupportPath() async => fixture.library.path;
  @override
  Future<String> getTemporaryPath() async => fixture.cache.path;
  @override
  Future<String?> getDownloadsPath() async => downloads.path;
}

class _ExportPicker extends FilePicker {
  _ExportPicker(this.downloads);
  final Directory downloads;
  int calls = 0;
  bool cancel = false;
  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    calls++;
    expect(fileName, isNotNull);
    return cancel ? null : p.join(downloads.path, fileName!);
  }
}
