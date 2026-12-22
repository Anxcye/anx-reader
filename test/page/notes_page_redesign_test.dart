import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/reading_note.dart';
import 'package:anx_reader/page/home_page/notes_page.dart';
import 'package:anx_reader/providers/reading_note_workspace.dart';
import 'package:anx_reader/service/reading_note/reading_note_repository.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeWorkspaceController extends ReadingNoteWorkspaceController {
  _FakeWorkspaceController(this._initial);

  final ReadingNoteWorkspaceState _initial;

  @override
  Future<ReadingNoteWorkspaceState> build() async => _initial;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> setCollection(
    ReadingNoteCollection collection, {
    String? tagId,
  }) async {
    final current = state.valueOrNull ?? _initial;
    state = AsyncValue.data(
      current.copyWith(
        collection: collection,
        tagId: tagId,
        clearTag: collection != ReadingNoteCollection.tag,
      ),
    );
  }

  @override
  Future<void> setSearch(String value) async {
    final current = state.valueOrNull ?? _initial;
    state = AsyncValue.data(current.copyWith(search: value));
  }
}

Book _sampleBook() => Book(
      id: 42,
      title: '聪明的投资者',
      coverPath: '',
      filePath: 'investor.epub',
      lastReadPosition: '',
      readingPercentage: 0.45,
      author: '本杰明·格雷厄姆',
      isDeleted: false,
      rating: 5,
      groupId: 0,
      createTime: DateTime(2026),
      updateTime: DateTime(2026),
    );

ReadingNoteListItem _sampleItem(Book book) {
  final now = DateTime(2026, 4, 1, 10, 0).millisecondsSinceEpoch;
  return ReadingNoteListItem(
    book: book,
    document: ReadingNoteDocument(
      note: ReadingNote(
        id: 'note-1',
        bookId: book.id,
        title: '安全边际笔记',
        status: ReadingNoteStatus.active,
        captureKind: ReadingNoteCaptureKind.keyPoint,
        isFavorite: true,
        createdAt: now,
        updatedAt: now,
      ),
      blocks: [
        ReadingNoteBlock(
          id: 'q1',
          noteId: 'note-1',
          type: ReadingNoteBlockType.quote,
          content: '投资业务是以深入分析为基础，确保本金的安全。',
          sortOrder: 0,
          origin: ReadingNoteBlockOrigin.source,
          createdAt: now,
          updatedAt: now,
        ),
        ReadingNoteBlock(
          id: 't1',
          noteId: 'note-1',
          type: ReadingNoteBlockType.text,
          content: '先看风险，再看收益。',
          sortOrder: 1,
          origin: ReadingNoteBlockOrigin.user,
          createdAt: now,
          updatedAt: now,
        ),
      ],
      sources: [
        ReadingNoteSource(
          noteId: 'note-1',
          type: ReadingNoteSourceType.annotation,
          sourceRef: '1',
          chapterTitle: '第一章 投资与投机',
          cfi: 'epubcfi(/6/2)',
          textSnapshot: '投资业务是以深入分析为基础，确保本金的安全。',
          createdAt: now,
        ),
      ],
      tags: [
        ReadingNoteTag(
          id: 'tag-1',
          name: '价值投资',
          normalizedName: '价值投资',
          createdAt: now,
          updatedAt: now,
        ),
      ],
    ),
  );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  testWidgets('NotesPage switches cleanly between 按书整理 and 全部笔记',
      (tester) async {
    final book = _sampleBook();
    final item = _sampleItem(book);
    final initialState = ReadingNoteWorkspaceState(
      homeMode: ReadingNoteHomeMode.byBook,
      items: [item],
      books: [book],
      tags: item.document!.tags,
      bookSummaries: [
        ReadingNoteBookSummary(
          book: book,
          totalCount: 1,
          thoughtCount: 1,
          favoriteCount: 1,
          latestUpdatedAt: item.updatedAt,
          latestPreview: '安全边际笔记',
          latestChapter: '第一章 投资与投机',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readingNoteWorkspaceProvider.overrideWith(
            () => _FakeWorkspaceController(initialState),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: NotesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default view: By Book
    expect(find.text('笔记'), findsOneWidget);
    expect(find.text('按书整理'), findsOneWidget);
    expect(find.text('全部笔记'), findsOneWidget);
    expect(find.text('聪明的投资者'), findsAtLeastNWidgets(1));
    expect(find.text('1 条笔记'), findsOneWidget);

    // Switch to All Notes
    await tester.tap(find.text('全部笔记'));
    await tester.pumpAndSettle();

    expect(find.text('安全边际笔记'), findsOneWidget);
    expect(find.text('投资业务是以深入分析为基础，确保本金的安全。'), findsOneWidget);
    expect(find.text('先看风险，再看收益。'), findsOneWidget);
    expect(find.text('#价值投资'), findsOneWidget);
    expect(find.text('收藏'), findsOneWidget);
    expect(find.text('回收站'), findsOneWidget);
  });

  testWidgets('ReadingNoteDetail renders cards and respects E-INK monochrome',
      (tester) async {
    final book = _sampleBook();
    final item = _sampleItem(book);
    final einkTheme = ThemeData(
      colorScheme: const ColorScheme.light(
        primary: Colors.black,
        secondary: Colors.black,
        surface: Colors.white,
        onSurface: Colors.black,
      ),
      scaffoldBackgroundColor: Colors.white,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readingNoteWorkspaceProvider.overrideWith(
            () => _FakeWorkspaceController(
              ReadingNoteWorkspaceState(
                items: [item],
                books: [book],
                tags: item.document!.tags,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          theme: einkTheme,
          home: Scaffold(
            body: ReadingNoteDetail(item: item),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('回到原文'), findsOneWidget);
    expect(find.text('生成摘录图'), findsOneWidget);
    expect(find.text('我的想法'), findsOneWidget);
    expect(find.text('已保存'), findsOneWidget);
    expect(find.text('#价值投资'), findsOneWidget);
    expect(find.text('添加标签'), findsOneWidget);
    expect(find.text('整理状态'), findsOneWidget);
    expect(find.text('分享图'), findsOneWidget);
    expect(find.text('导出'), findsOneWidget);

    // Strict E-INK guarantees: zero spinning/linear progress indicators.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    // E-INK loading view must also have zero CircularProgressIndicator.
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: einkTheme,
        home: const Scaffold(
          body: AppleNotesLoadingView(label: '正在加载笔记…'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('正在加载笔记…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
