import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/database.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/page/settings_page/sync.dart';
import 'package:anx_reader/utils/get_path/backup_restore.dart';
import 'package:anx_reader/utils/get_path/backup_restore_app.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.root);
  final String root;
  @override
  Future<String> getApplicationDocumentsPath() async => root;
  @override
  Future<String> getApplicationSupportPath() async => root;
}

class _Picker extends FilePicker {
  _Picker(this.zip);
  final File zip;
  int calls = 0;
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle, String? initialDirectory, FileType type = FileType.any,
    List<String>? allowedExtensions, Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true, int compressionQuality = 30,
    bool allowMultiple = false, bool withData = false,
    bool withReadStream = false, bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    calls++;
    expect(type, FileType.custom);
    expect(allowedExtensions, ['zip']);
    return FilePickerResult([
      PlatformFile(name: 'synthetic.zip', path: zip.path, size: zip.lengthSync()),
    ]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Import Settings queues synthetic ZIP; startup activates it',
      (tester) async {
    final temp = Directory.systemTemp.createTempSync('anx-entry-test-');
    final library = Directory(p.join(temp.path, 'library'))..createSync();
    final previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(library.path);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    SharedPreferences.setMockInitialValues({'fixture-only': 'old'});
    invalidateDocumentsPathCache();
    addTearDown(() {
      PathProviderPlatform.instance = previousPaths;
      databaseFactory = null;
      invalidateDocumentsPathCache();
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    final zip = File(p.join(temp.path, 'fixture.zip'));
    final dbName = p.join('databases', backupDatabaseName);
    Future<void> makeDb(String filename, String label) async {
      File(filename).parent.createSync(recursive: true);
      final db = await databaseFactory.openDatabase(filename);
      try {
        for (final table in ['tb_books', 'tb_notes', 'tb_groups', 'tb_reading_time']) {
          await db.execute('CREATE TABLE $table (name TEXT)');
        }
        await db.insert('tb_books', {'name': label});
        await db.execute('PRAGMA user_version = 7');
      } finally {
        await db.close();
      }
    }
    await tester.runAsync(() async {
      await Prefs().initPrefs();
      await makeDb(p.join(library.path, dbName), 'old');
      final activeDb = await DBHelper().initDB();
      expect((await activeDb.query('tb_books')).single['name'], 'old');
      final fixture = p.join(temp.path, 'source', dbName);
      await makeDb(fixture, 'new');
      final backup = Archive();
      void put(String name, List<int> bytes) =>
          backup.addFile(ArchiveFile(name, bytes.length, bytes));
      put('databases/$backupDatabaseName', File(fixture).readAsBytesSync());
      put('file/sentinel', utf8.encode('new'));
      put(backupPreferencesName, utf8.encode(jsonEncode({
        'fixture-only': {'type': 'string', 'value': 'new'}
      })));
      zip.writeAsBytesSync(ZipEncoder().encode(backup)!);
    });

    final picker = _Picker(zip);
    FilePicker.platform = picker;
    tester.view.physicalSize = const Size(1000, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(child: MaterialApp(
      navigatorKey: navigatorKey,
      locale: const Locale('en'),
      supportedLocales: L10n.supportedLocales,
      localizationsDelegates: L10n.localizationsDelegates,
      navigatorObservers: [FlutterSmartDialog.observer],
      builder: FlutterSmartDialog.init(),
      home: Builder(builder: (context) {
        AnxToast.init(context);
        return const Scaffold(body: SyncSetting());
      }),
    )));
    await tester.pumpAndSettle();
    final l10n = L10n.of(navigatorKey.currentContext!);
    final button = find.text(l10n.exportAndImportImport);
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.runAsync(() async {
      await tester.tap(button);
      for (var spin = 0; spin < 200; spin++) {
        if (await hasQueuedBackupRestore(library.path)) break;
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      expect(picker.calls, 1);
      expect(await hasQueuedBackupRestore(library.path), isTrue);
      expect(await activeBackupLibraryPath(library.path), library.path);
    });
    await tester.pump();
    expect(find.text(l10n.importQueuedRestartApp), findsOneWidget);
    await tester.runAsync(() async {
      final beforeActivation = await DBHelper().database;
      expect((await beforeActivation.query('tb_books')).single['name'], 'old');
      await DBHelper.close();
      await activateQueuedBackup();
      expect(startupBackupRestoreFailed, isFalse);
      expect(await hasQueuedBackupRestore(library.path), isFalse);
      final active = await getAnxDocumentsPath();
      expect(active, isNot(library.path));
      expect(File(p.join(active, 'file', 'sentinel')).readAsStringSync(), 'new');
      final activatedDb = await DBHelper().initDB();
      try {
        expect((await activatedDb.query('tb_books')).single['name'], 'new');
      } finally {
        await DBHelper.close();
      }
      expect(File(p.join(library.path, dbName)).existsSync(), isTrue);
      expect((await SharedPreferences.getInstance()).getString('fixture-only'), 'new');
    });
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
