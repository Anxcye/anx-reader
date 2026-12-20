import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/constants/note_annotations.dart';
import 'package:anx_reader/dao/book_note.dart';
import 'package:anx_reader/dao/database.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/providers/book_notes.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getApplicationSupportPath() async => root;
  @override
  Future<String?> getTemporaryPath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('new and formerly used presets keep saved notes visible and filterable',
      () async {
    final root = await Directory.systemTemp.createTemp('anx-palette-notes-');
    final oldPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPaths(root.path);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    SharedPreferences.setMockInitialValues({});
    invalidateDocumentsPathCache();
    final container = ProviderContainer();
    addTearDown(() async {
      container.dispose();
      await DBHelper.close();
      databaseFactory = null;
      PathProviderPlatform.instance = oldPaths;
      invalidateDocumentsPathCache();
      await root.delete(recursive: true);
    });

    await Prefs().initPrefs();
    await initBasePath(refresh: true);
    await DBHelper().initDB();
    final book = Book.mock();
    final type = notesType.first.type;
    final oldColor = notesColors.first;
    const newColor = '123456';
    BookNote note(String cfi, String color) => BookNote(
          bookId: book.id,
          content: cfi,
          cfi: cfi,
          chapter: 'Synthetic',
          type: type,
          color: color,
          createTime: DateTime.utc(2026),
          updateTime: DateTime.utc(2026),
        );
    await bookNoteDao.save(note('original-marker', oldColor));

    final provider = bookNotesControllerProvider(book);
    final sub = container.listen(provider, (previous, next) {});
    addTearDown(sub.close);
    final initial = await container.read(provider.future);
    expect(initial.visibleNotes.single.cfi, 'original-marker');
    final controller = container.read(provider.notifier);
    controller.toggleTypeColor(type, oldColor);
    expect(container.read(provider).requireValue.visibleNotes, isEmpty);

    expect(Prefs().addAnnotationColor('#123456'), isTrue);
    expect(container.read(provider).requireValue.availableColors,
        contains(newColor));
    final colored = note('custom-marker', newColor);
    colored.id = await bookNoteDao.save(colored);
    await controller.refresh();
    expect(container.read(provider).requireValue.visibleNotes.single.cfi,
        'custom-marker');

    // Removing a preset never alters an existing note's stored color.
    expect(Prefs().removeAnnotationColor(newColor), isTrue);
    await controller.refresh();
    expect(container.read(provider).requireValue.availableColors,
        contains(newColor));
    expect((await bookNoteDao.selectBookNoteById(colored.id!)).color, newColor);
    expect(container.read(provider).requireValue.visibleNotes.single.cfi,
        'custom-marker');

    controller.toggleTypeColor(type, newColor);
    await controller.refresh();
    expect(container.read(provider).requireValue.visibleNotes, isEmpty);
    controller.resetFilters();
    expect(
      container.read(provider).requireValue.visibleNotes.map((n) => n.cfi),
      unorderedEquals(['original-marker', 'custom-marker']),
    );
  });

  test('preset normalization, persistence, last-color guard and default reset',
      () async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    final prefs = Prefs();
    expect(prefs.annotationColors, notesColors);
    expect(prefs.addAnnotationColor('#a1b2c3'), isTrue);
    expect(prefs.addAnnotationColor('A1B2C3'), isFalse);
    expect(prefs.addAnnotationColor('not-a-color'), isFalse);
    prefs.annotationColor = '#a1b2c3';
    await prefs.prefs.reload();
    expect(prefs.annotationColor, 'A1B2C3');
    expect(prefs.annotationColors, contains('A1B2C3'));
    prefs.annotationColors = ['112233', '#112233', 'bad'];
    expect(prefs.annotationColors, ['112233']);
    expect(prefs.annotationColor, '112233');
    expect(prefs.removeAnnotationColor('112233'), isFalse);
    prefs.resetAnnotationColors();
    expect(prefs.annotationColors, notesColors);
  });
}
