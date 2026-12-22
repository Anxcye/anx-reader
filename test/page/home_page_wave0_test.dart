import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/device_display_profile.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/tag.dart';
import 'package:anx_reader/models/vocabulary_item.dart';
import 'package:anx_reader/page/home_page.dart';
import 'package:anx_reader/page/home_page/knowledge_hub_page.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/reading_note_workspace.dart';
import 'package:anx_reader/providers/tags.dart';
import 'package:anx_reader/providers/vocabulary.dart';
import 'package:anx_reader/service/reading_note/reading_note_repository.dart';
import 'package:anx_reader/utils/color_scheme.dart';
import 'package:anx_reader/widgets/reading_note/apple_notes_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart' as provider;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBookList extends BookList {
  _FakeBookList([this._groups = const []]);

  final List<List<Book>> _groups;

  @override
  Future<List<List<Book>>> build() async => _groups;
}

class _FakeTagList extends TagList {
  @override
  Future<List<Tag>> build() async => const [];
}

class _FakeReadingNoteWorkspace extends ReadingNoteWorkspaceController {
  _FakeReadingNoteWorkspace([
    this._state = const ReadingNoteWorkspaceState(),
  ]);

  final ReadingNoteWorkspaceState _state;

  @override
  Future<ReadingNoteWorkspaceState> build() async => _state;
}

class _FakeVocabularyNotifier extends VocabularyNotifier {
  _FakeVocabularyNotifier() : super() {
    state = const AsyncValue.data(<VocabularyItem>[]);
  }

  @override
  Future<void> load({bool? dueOnly}) async {
    state = const AsyncValue.data(<VocabularyItem>[]);
  }
}

List<Book> _sampleBooks() => List.generate(
      8,
      (i) => Book(
        id: i + 1,
        title: '测试书籍 $i',
        coverPath: '',
        filePath: 'book_$i.epub',
        lastReadPosition: '',
        readingPercentage: 0.25 + i * 0.05,
        author: '作者 $i',
        isDeleted: false,
        rating: 4,
        createTime: DateTime(2026, 1, i + 1),
        updateTime: DateTime(2026, 2, i + 1),
      ),
    );

ReadingNoteWorkspaceState _sampleNoteState(List<Book> books) {
  final now = DateTime(2026, 3, 1).millisecondsSinceEpoch;
  return ReadingNoteWorkspaceState(
    homeMode: ReadingNoteHomeMode.byBook,
    books: books,
    bookSummaries: [
      for (final b in books)
        ReadingNoteBookSummary(
          book: b,
          totalCount: 3,
          thoughtCount: 2,
          favoriteCount: 1,
          latestUpdatedAt: now,
          latestPreview: '${b.title} 笔记摘要',
          latestChapter: '第 1 章',
        ),
    ],
  );
}

List<Override> _testOverrides({
  List<List<Book>> bookGroups = const [],
  ReadingNoteWorkspaceState noteState = const ReadingNoteWorkspaceState(),
}) =>
    [
      bookListProvider.overrideWith(() => _FakeBookList(bookGroups)),
      tagListProvider.overrideWith(_FakeTagList.new),
      readingNoteWorkspaceProvider.overrideWith(
        () => _FakeReadingNoteWorkspace(noteState),
      ),
      vocabularyProvider.overrideWith((_) => _FakeVocabularyNotifier()),
      vocabularySummaryProvider.overrideWith(
        (_) async => const VocabularySummary(total: 0, due: 0, mastered: 0),
      ),
    ];

Widget _buildApp(
  Widget child, {
  Locale locale = const Locale('zh', 'CN'),
  List<List<Book>> bookGroups = const [],
  ReadingNoteWorkspaceState noteState = const ReadingNoteWorkspaceState(),
  MediaQueryData? mediaQueryOverride,
}) =>
    provider.ChangeNotifierProvider<Prefs>.value(
      value: Prefs(),
      child: ProviderScope(
        overrides: _testOverrides(bookGroups: bookGroups, noteState: noteState),
        child: Builder(
          builder: (context) {
            final app = MaterialApp(
              navigatorKey: navigatorKey,
              locale: locale,
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
              theme: colorSchema(Prefs(), context, Brightness.light),
              home: child,
            );
            if (mediaQueryOverride == null) return app;
            return MediaQuery(data: mediaQueryOverride, child: app);
          },
        ),
      ),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    await L10n.delegate.load(const Locale('zh', 'CN'));
    await L10n.delegate.load(const Locale('en'));
  });

  testWidgets(
      'HomePage limits mobile bottom bar to 4 tabs, handles populated KnowledgeHub scrolling, and clears bottom safe area',
      (tester) async {
    Prefs().bottomNavigatorShowAI = true;
    Prefs().bottomNavigatorShowVocabulary = true;
    Prefs().bottomNavigatorShowNote = true;
    Prefs().bottomNavigatorShowStatistics = true;

    final books = _sampleBooks();
    final noteState = _sampleNoteState(books);

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildApp(
        AnimatedBuilder(
          animation: Prefs(),
          builder: (context, _) => Theme(
            data: colorSchema(Prefs(), context, Brightness.light),
            child: const HomePage(enableStartupChecks: false),
          ),
        ),
        bookGroups: [books],
        noteState: noteState,
        mediaQueryOverride: const MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(bottom: 34),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bottomNav = tester.widget<BottomNavigationBar>(
      find.byKey(const ValueKey('home-bottom-nav-bar')),
    );
    expect(bottomNav.items.length, 4);
    expect(find.byKey(const ValueKey('home-floating-bottom-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('bookshelf-global-ai-btn')), findsOneWidget);

    // GlobalTtsMiniBar slot stays clear of 34dp home indicator + 60dp floating bar.
    final ttsSlot = tester.widget<Positioned>(
      find.byKey(const ValueKey('home-tts-mini-bar-slot')),
    );
    expect(ttsSlot.bottom, greaterThanOrEqualTo(110));

    // Switch to KnowledgeHub Tab (Notes) and scroll populated list.
    await tester.tap(find.byIcon(Icons.note_outlined));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.drag(find.text('测试书籍 0').first, const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Switch to Outcomes tab inside KnowledgeHub and scroll without ScrollController conflict.
    await tester.tap(
      find.byKey(const ValueKey('knowledge-hub-tab-outcomes')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.drag(find.text('测试书籍 7').last, const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Switch back to Notes tab and scroll again.
    await tester.tap(
      find.byKey(const ValueKey('knowledge-hub-tab-notes')),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.text('测试书籍 0').first, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Switching to E-INK updates bottom bar to flush monochrome bar.
    await Prefs().saveDeviceDisplayProfile(DeviceDisplayProfile.eInk);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-eink-bottom-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-floating-bottom-bar')), findsNothing);

    // Also verify wide screen NavigationRail + bottomNavigatorShowAI toggle
    // inside the same ProviderScope (Sync provider uses a process-wide singleton).
    await Prefs().saveDeviceDisplayProfile(DeviceDisplayProfile.standard);
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('书架'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byKey(const ValueKey('rail-global-ai-btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('bookshelf-global-ai-btn')), findsOneWidget);

    Prefs().bottomNavigatorShowAI = false;
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('rail-global-ai-btn')), findsNothing);
    expect(find.byKey(const ValueKey('bookshelf-global-ai-btn')), findsNothing);
  });

  testWidgets(
      'KnowledgeHubPage switches Notes / Vocabulary / Outcomes without stacked segmented control and localizes English',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildApp(const KnowledgeHubPage(), locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    // No thick AppleNotesSegmentedControl inside embedded NotesPage
    expect(find.byType(AppleNotesSegmentedControl), findsNothing);
    expect(find.byKey(const ValueKey('notes-embedded-mode-toggle')),
        findsOneWidget);
    expect(find.text('Outcomes'), findsOneWidget);
    expect(find.text('成果'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('knowledge-hub-tab-notes')),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.button == true &&
              w.properties.selected == true,
        ),
      ),
      findsOneWidget,
    );

    final vocabTab = find.byKey(const ValueKey('knowledge-hub-tab-vocabulary'));
    await tester.ensureVisible(vocabTab);
    await tester.pumpAndSettle();
    await tester.tap(vocabTab);
    await tester.pumpAndSettle();
    expect(vocabTab, findsOneWidget);

    final outcomesTab = find.byKey(const ValueKey('knowledge-hub-tab-outcomes'));
    await tester.ensureVisible(outcomesTab);
    await tester.pumpAndSettle();
    await tester.tap(outcomesTab);
    await tester.pumpAndSettle();
    expect(find.text('No reading outcomes yet'), findsOneWidget);
  });
}
