import 'dart:io';

import 'package:anx_reader/page/settings_page/sync.dart';
import 'package:anx_reader/utils/get_path/backup_restore.dart';
import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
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
}
