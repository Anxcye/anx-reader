import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/dao/database.dart';
import 'package:anx_reader/dao/reading_time.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/utils/date/calendar_week.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test('weekly totals and books use the same seven civil dates', () async {
    final previous = documentPath;
    final provider = PathProviderPlatform.instance;
    final factory = databaseFactoryOrNull;
    final dir = await Directory.systemTemp.createTemp('anx-week-');
    addTearDown(() async {
      await DBHelper.close();
      documentPath = previous;
      PathProviderPlatform.instance = provider;
      invalidateDocumentsPathCache();
      databaseFactoryOrNull = factory;
      await dir.delete(recursive: true);
    });
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    PathProviderPlatform.instance = _TestPaths(dir.path);
    databaseFactoryOrNull = databaseFactoryFfiNoIsolate;
    await initBasePath(refresh: true);
    final db = await DBHelper().initDB();
    final id = await db.insert('tb_books', Book.mock().toMap());
    for (final (monday, selected) in [
      (DateTime(2026, 12, 28), DateTime(2027, 1, 1)),
      (DateTime(2024, 12, 30), DateTime(2024, 12, 31)),
      // Run under America/New_York to exercise both DST transitions.
      (DateTime(2026, 3, 2), DateTime(2026, 3, 8, 23, 30)),
      (DateTime(2026, 10, 26), DateTime(2026, 11, 1, 23, 30)),
    ]) {
      expect(weekStart(selected), monday);
      expect(calendarDay(monday, 7).weekday, DateTime.monday);
      for (int i = -1; i <= 7; i++) {
        final date = DateTime(monday.year, monday.month, monday.day + i);
        await db.insert(ReadingTimeDao.table, {
          'book_id': id,
          'date': date.toIso8601String(),
          'reading_time': i < 0 || i > 6 ? 100 : i + 1,
        });
      }
      expect(await readingTimeDao.selectReadingTimeOfWeek(selected),
          [1, 2, 3, 4, 5, 6, 7]);
      final books = await readingTimeDao.selectBookReadingTimeOfWeek(selected);
      expect(books.single.keys.single.id, id);
      expect(books.single.values.single, 28);
    }
  });
}
