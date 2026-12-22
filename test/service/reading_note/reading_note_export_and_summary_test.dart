import 'dart:io';

import 'package:anx_reader/dao/book.dart';
import 'package:anx_reader/dao/book_note.dart';
import 'package:anx_reader/dao/database.dart';
import 'package:anx_reader/dao/reading_note.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/service/notes/export_notes.dart';
import 'package:anx_reader/service/reading_note/reading_note_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory tempDir;
  late Database database;
  late ReadingNoteDao noteDao;
  late BookNoteDao annotationDao;
  late ReadingNoteRepository repository;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('anx_notes_redesign_');
    database = await databaseFactoryFfi.openDatabase(
      p.join(tempDir.path, 'notes.db'),
    );
    await database.execute('''
      CREATE TABLE tb_books (
        id INTEGER PRIMARY KEY, title TEXT, cover_path TEXT, file_path TEXT,
        last_read_position TEXT, reading_percentage REAL, author TEXT,
        is_deleted INTEGER, description TEXT, rating REAL, group_id INTEGER,
        file_md5 TEXT, create_time TEXT, update_time TEXT
      )
    ''');
    await database.execute('''
      CREATE TABLE tb_notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT, book_id INTEGER,
        content TEXT, cfi TEXT, chapter TEXT, type TEXT, color TEXT,
        reader_note TEXT, create_time TEXT, update_time TEXT
      )
    ''');
    for (final statement in createReadingNotesWorkspaceSQL
        .split(';')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)) {
      await database.execute(statement);
    }
    for (final statement in createReadingNoteAiOrganizerSQL
        .split(';')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)) {
      await database.execute(statement);
    }

    Future<void> insertBook(int id, String title, String author) =>
        database.insert('tb_books', {
          'id': id,
          'title': title,
          'cover_path': '',
          'file_path': 'book_$id.epub',
          'last_read_position': '',
          'reading_percentage': 0.3,
          'author': author,
          'is_deleted': 0,
          'rating': 0.0,
          'group_id': 0,
          'create_time': DateTime(2026).toIso8601String(),
          'update_time': DateTime(2026).toIso8601String(),
        });

    await insertBook(1, '聪明的投资者', '本杰明·格雷厄姆');
    await insertBook(2, '原则', '瑞·达利欧');
    await insertBook(3, '无笔记的书', '测试作者');

    Future<Database> provider() async => database;
    noteDao = ReadingNoteDao(databaseProvider: provider);
    annotationDao = BookNoteDao(databaseProvider: provider);
    repository = ReadingNoteRepository(
      dao: noteDao,
      annotationDao: annotationDao,
      books: BookDao(databaseProvider: provider),
    );
  });

  tearDown(() async {
    await database.close();
    await tempDir.delete(recursive: true);
  });

  var cfiSeq = 0;

  Future<BookNote> addAnnotation({
    required int bookId,
    required String content,
    required String chapter,
    String? readerNote,
    required DateTime time,
  }) async {
    cfiSeq++;
    final note = BookNote(
      bookId: bookId,
      content: content,
      cfi: 'epubcfi(/6/$bookId/$cfiSeq)',
      chapter: chapter,
      type: 'highlight',
      color: 'f5c242',
      readerNote: readerNote,
      createTime: time,
      updateTime: time,
    );
    note.id = await annotationDao.save(note);
    return note;
  }

  test('export filenames remove separators, control characters and empty names',
      () {
    expect(notesExportBaseName('Book/Part\\Chapter:One?'),
        'Book Part Chapter One');
    expect(notesExportBaseName('  title\nwith\tcontrols.  '),
        'title with controls');
    expect(notesExportBaseName(' /\\:*?"<>|... '), 'notes');
    expect(notesExportBaseName('读书笔记'), '读书笔记');
  });

  test('legacy CSV handles missing creation time and preserves update time',
      () async {
    final book =
        await BookDao(databaseProvider: () async => database).selectBookById(1);
    final updated = DateTime(2026, 3, 1);
    final note = BookNote(
      bookId: 1,
      content: 'Legacy note',
      cfi: '',
      chapter: 'Chapter 1',
      type: 'highlight',
      color: '',
      updateTime: updated,
    );
    final csv = formatBookNotesCsv(book, [note]);
    expect(csv, contains('Legacy note'));
    expect(csv,
        contains('${updated.toIso8601String()},${updated.toIso8601String()}'));
  });

  test('merged export coalesces non-adjacent chapters in first-seen order',
      () async {
    final book =
        await BookDao(databaseProvider: () async => database).selectBookById(1);
    ReadingNoteListItem item(String chapter, String text) =>
        ReadingNoteListItem(
          book: book,
          legacyAnnotation: BookNote(
            bookId: 1,
            content: text,
            cfi: '',
            chapter: chapter,
            type: 'highlight',
            color: '',
            updateTime: DateTime(2026),
          ),
        );
    final items = [item('A', 'first'), item('B', 'second'), item('A', 'third')];
    final merged = formatReadingNotesMarkdown(book, items);
    expect(RegExp(r'^## A$', multiLine: true).allMatches(merged), hasLength(1));
    expect(merged.indexOf('third'), lessThan(merged.indexOf('## B')));
    final separate =
        formatReadingNotesMarkdown(book, items, mergeChapterHeadings: false);
    expect(
        RegExp(r'^## A$', multiLine: true).allMatches(separate), hasLength(2));
  });

  test('bookSummaries excludes books without notes and aggregates counts',
      () async {
    await addAnnotation(
      bookId: 1,
      content: '安全边际是价值投资的核心',
      chapter: '第20章 安全边际',
      readerNote: '必须留足安全边际',
      time: DateTime(2026, 1, 10, 10),
    );
    final a2 = await addAnnotation(
      bookId: 1,
      content: '市场先生每天都在报价',
      chapter: '第8章 投资者与市场波动',
      time: DateTime(2026, 1, 11, 12),
    );
    await repository.capture(
      annotation: a2,
      kind: ReadingNoteCaptureKind.keyPoint,
    );
    await addAnnotation(
      bookId: 2,
      content: '痛苦加反思等于进步',
      chapter: '生活原则',
      time: DateTime(2026, 1, 9, 8),
    );

    final summaries = await repository.bookSummaries();
    expect(summaries.map((s) => s.book.id), [1, 2]);
    expect(summaries.first.totalCount, 2);
    expect(summaries.first.thoughtCount, 1);
    expect(summaries.first.favoriteCount, 1);
    expect(summaries.last.totalCount, 1);

    final byAuthor = await repository.bookSummaries(search: '达利欧');
    expect(byAuthor, hasLength(1));
    expect(byAuthor.single.book.title, '原则');
  });

  test('trashItem hides mapped legacy note from main list and inbox cleanly',
      () async {
    final a1 = await addAnnotation(
      bookId: 1,
      content: '防御型投资者的组合策略',
      chapter: '第4章',
      time: DateTime(2026, 2, 1),
    );
    final items = await repository.list(const ReadingNoteQuery(bookId: 1));
    expect(items, hasLength(1));

    await repository.toggleFavorite(items.single);
    final favorited = await repository.list(
      const ReadingNoteQuery(favoritesOnly: true),
    );
    expect(favorited, hasLength(1));
    expect(favorited.single.document!.note.isFavorite, isTrue);

    // Active mapped note must not leak into inbox
    final inboxBefore = await repository.list(
      const ReadingNoteQuery(status: ReadingNoteStatus.inbox),
    );
    expect(inboxBefore, isEmpty);

    // Trashing mapped note must suppress underlying legacy annotation from list
    await repository.trashItem(favorited.single);
    final afterTrash = await repository.list(const ReadingNoteQuery(bookId: 1));
    expect(afterTrash, isEmpty);

    final trashed = await repository.list(
      const ReadingNoteQuery(status: ReadingNoteStatus.trashed),
    );
    expect(trashed, hasLength(1));
    expect(trashed.single.quote, a1.content);
  });

  test('export formatters output markdown, plain text and CSV accurately', () {
    final book = Book(
      id: 1,
      title: '聪明的投资者',
      coverPath: '',
      filePath: 'book.epub',
      lastReadPosition: '',
      readingPercentage: 0.4,
      author: '本杰明·格雷厄姆',
      isDeleted: false,
      rating: 5,
      groupId: 0,
      createTime: DateTime(2026),
      updateTime: DateTime(2026),
    );
    final now = DateTime(2026, 3, 1, 9, 30).millisecondsSinceEpoch;
    final doc = ReadingNoteDocument(
      note: ReadingNote(
        id: 'n1',
        bookId: 1,
        title: '核心纪律',
        status: ReadingNoteStatus.active,
        captureKind: ReadingNoteCaptureKind.keyPoint,
        isFavorite: true,
        createdAt: now,
        updatedAt: now,
      ),
      blocks: [
        ReadingNoteBlock(
          id: 'b1',
          noteId: 'n1',
          type: ReadingNoteBlockType.quote,
          content: '安全边际永远排在第一位。',
          sortOrder: 0,
          origin: ReadingNoteBlockOrigin.source,
          createdAt: now,
          updatedAt: now,
        ),
        ReadingNoteBlock(
          id: 'b2',
          noteId: 'n1',
          type: ReadingNoteBlockType.text,
          content: '投资前先评估下行风险。',
          sortOrder: 1,
          origin: ReadingNoteBlockOrigin.user,
          createdAt: now,
          updatedAt: now,
        ),
      ],
      sources: [
        ReadingNoteSource(
          noteId: 'n1',
          type: ReadingNoteSourceType.annotation,
          sourceRef: '10',
          chapterTitle: '第20章 安全边际',
          cfi: 'epubcfi(/6/20)',
          textSnapshot: '安全边际永远排在第一位。',
          createdAt: now,
        ),
      ],
      tags: [
        ReadingNoteTag(
          id: 't1',
          name: '价值投资',
          normalizedName: '价值投资',
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );
    final item = ReadingNoteListItem(document: doc, book: book);

    final md = formatReadingNotesMarkdown(book, [item]);
    expect(md, contains('# 聪明的投资者'));
    expect(md, contains('## 第20章 安全边际'));
    expect(md, contains('> 安全边际永远排在第一位。'));
    expect(md, contains('核心纪律'));
    expect(md, contains('投资前先评估下行风险。'));
    expect(md, contains('#价值投资'));

    final plain = formatReadingNotesPlain(book, [item]);
    expect(plain, contains('聪明的投资者'));
    expect(plain, contains('安全边际永远排在第一位。'));

    final csv = formatReadingNotesCsv(book, [item]);
    expect(csv, contains('Book,Author,Chapter,Content,Reader Note'));
    expect(csv, contains('聪明的投资者'));
    expect(csv, contains('安全边际永远排在第一位。'));
  });
}
