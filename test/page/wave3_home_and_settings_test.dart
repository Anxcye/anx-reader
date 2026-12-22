import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/page_turn_mode.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/tag.dart';
import 'package:anx_reader/models/vocabulary_item.dart';
import 'package:anx_reader/page/home_page/bookshelf_page.dart';
import 'package:anx_reader/page/settings_page/display_eink.dart';
import 'package:anx_reader/page/settings_page/home_bookshelf_settings.dart';
import 'package:anx_reader/page/settings_page/interaction.dart';
import 'package:anx_reader/page/settings_page/vocabulary_page.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/tags.dart';
import 'package:anx_reader/providers/vocabulary.dart';
import 'package:anx_reader/utils/color_scheme.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:anx_reader/widgets/reading_page/style_widget.dart';
import 'package:anx_reader/widgets/settings/eink_refresh_settings.dart';
import 'package:anx_reader/widgets/settings/settings_section.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart' as provider;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBookList extends BookList {
  _FakeBookList(this._groups);
  final List<List<Book>> _groups;

  @override
  Future<List<List<Book>>> build() async => _groups;
}

class _FakeTagList extends TagList {
  @override
  Future<List<Tag>> build() async => const [];
}

class _FakeVocabularyNotifier extends VocabularyNotifier {
  _FakeVocabularyNotifier(
    List<VocabularyItem> items, {
    this.removeOnFamiliar = false,
  }) : _items = List<VocabularyItem>.from(items) {
    state = AsyncValue.data(List<VocabularyItem>.from(_items));
  }

  final List<VocabularyItem> _items;
  final bool removeOnFamiliar;

  @override
  Future<void> load({bool? dueOnly}) async {
    state = AsyncValue.data(List<VocabularyItem>.from(_items));
  }

  @override
  Future<void> markFamiliar(VocabularyItem item) async {
    if (removeOnFamiliar) {
      _items.removeWhere((e) => e.id == item.id);
    }
    state = AsyncValue.data(List<VocabularyItem>.from(_items));
  }
}

Book _sampleBook(int id, {required double progress}) => Book(
      id: id,
      title: '系统之美 #$id',
      coverPath: 'cover_$id.png',
      filePath: 'book_$id.epub',
      lastReadPosition: '',
      readingPercentage: progress,
      author: '德内拉·梅多斯',
      isDeleted: false,
      rating: 4,
      createTime: DateTime(2026, 1, id),
      updateTime: DateTime(2026, 2, id),
    );

VocabularyItem _sampleWord() => VocabularyItem(
      id: 'word-1',
      word: 'resilience',
      phonetic: '/rɪˈzɪliəns/',
      definitionCn: '韧性；恢复力',
      definitionEn: 'the capacity to recover quickly from difficulties',
      partOfSpeech: 'n.',
      bookId: '1',
      bookTitle: '系统之美',
      sourceSentence: 'Resilience is the capacity of a system to absorb change.',
      sourceSentenceTranslation: '韧性是系统吸收变化的能力。',
      reviewStage: 1,
      nextReviewAt: DateTime(2026, 3, 2),
      familiarity: VocabularyFamiliarity.newWord,
      correctCount: 0,
      wrongCount: 0,
      isMastered: false,
      createdAt: DateTime(2026, 3, 1),
      updatedAt: DateTime(2026, 3, 1),
    );

Widget _wrapApp(
  Widget child, {
  List<Override> overrides = const [],
}) =>
    provider.ChangeNotifierProvider<Prefs>.value(
      value: Prefs(),
      child: ProviderScope(
        overrides: overrides,
        child: Builder(
          builder: (context) => MaterialApp(
            navigatorKey: navigatorKey,
            locale: const Locale('zh', 'CN'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            theme: colorSchema(Prefs(), context, Brightness.light),
            home: child,
          ),
        ),
      ),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    await L10n.delegate.load(const Locale('zh', 'CN'));
  });

  testWidgets(
      'BookshelfPage shows Hero continue-reading card and live Display progressive sheet',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final books = [
      [_sampleBook(1, progress: 0.42)],
      [_sampleBook(2, progress: 0.0)],
    ];

    await tester.pumpWidget(
      _wrapApp(
        const BookshelfPage(),
        overrides: [
          bookListProvider.overrideWith(() => _FakeBookList(books)),
          tagListProvider.overrideWith(_FakeTagList.new),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('bookshelf-continue-reading-hero')),
      findsOneWidget,
    );
    expect(find.text('42.0%'), findsWidgets);

    final displayBtn = find.byKey(const ValueKey('bookshelf-display-sheet-btn'));
    expect(displayBtn, findsOneWidget);
    await tester.tap(displayBtn);
    await tester.pumpAndSettle();

    expect(find.byType(ProgressiveSheetHost), findsOneWidget);
    final slider = find.byKey(const ValueKey('bookshelf-cover-width-slider'));
    expect(slider, findsOneWidget);

    final initialWidth = Prefs().bookCoverWidth;
    await tester.drag(slider, const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(Prefs().bookCoverWidth, isNot(equals(initialWidth)));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'VocabularyPage uses Editorial layout without settingsSections and supports Flashcard reveal',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final word = _sampleWord();
    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(body: VocabularyPage()),
        overrides: [
          vocabularyProvider.overrideWith(
            (ref) => _FakeVocabularyNotifier([word]),
          ),
          vocabularySummaryProvider.overrideWith(
            (ref) async => const VocabularySummary(total: 1, due: 1, mastered: 0),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Completely detached from settingsSections
    expect(find.byType(CustomSettingsSection), findsNothing);

    final flashBtn =
        find.byKey(const ValueKey('vocabulary-flashcard-mode-btn'));
    expect(flashBtn, findsOneWidget);
    await tester.tap(flashBtn);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('vocabulary-flashcard-deck')),
      findsOneWidget,
    );
    expect(find.text('resilience'), findsOneWidget);
    expect(find.text('韧性；恢复力'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('vocabulary-flashcard-reveal-btn')),
    );
    await tester.pumpAndSettle();
    expect(find.text('韧性；恢复力'), findsOneWidget);

    // E-INK adaptation renders cleanly with zero exceptions
    Prefs().eInkMode = true;
    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(body: VocabularyPage()),
        overrides: [
          vocabularyProvider.overrideWith(
            (ref) => _FakeVocabularyNotifier([word]),
          ),
          vocabularySummaryProvider.overrideWith(
            (ref) async => const VocabularySummary(total: 1, due: 1, mastered: 0),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'InteractionSettings toggles exclusive modes, updates 3x3 custom tap zones, and locks animation in E-INK',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapApp(const Scaffold(body: InteractionSettings())),
    );
    await tester.pumpAndSettle();

    expect(Prefs().swipeToTurnPage, isTrue);
    await tester.tap(find.byKey(const ValueKey('interaction-mode-select')));
    await tester.pumpAndSettle();
    expect(Prefs().swipeToTurnPage, isFalse);

    // Switch Tap Zone Simulator to custom 3x3 and tap zone 0
    await tester.tap(find.text('自定义'));
    await tester.pumpAndSettle();
    expect(Prefs().pageTurnMode, PageTurnMode.custom.code);

    final zone0 = find.byKey(const ValueKey('interaction-tap-zone-0'));
    await tester.ensureVisible(zone0);
    await tester.tap(zone0);
    await tester.pumpAndSettle();

    expect(find.byType(ProgressiveSheetHost), findsOneWidget);
    await tester.tap(find.text('无动作').last);
    await tester.pumpAndSettle();
    expect(Prefs().customPageTurnConfig[0], 0);

    // E-INK locks animation choices to noAnimation
    Prefs().eInkMode = true;
    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(
          body: InteractionSettings(key: ValueKey('interaction-eink')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final slideChip = tester.widget<ChoiceChip>(
      find.byKey(ValueKey('interaction-animation-${PageTurn.slide.name}')),
    );
    expect(slideChip.onSelected, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'DisplayEInkSettings and HomeBookshelfSettings respect E-INK locking',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Prefs().eInkMode = true;

    await tester.pumpWidget(
      _wrapApp(const Scaffold(body: DisplayEInkSettings())),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('已启用墨水屏优化'), findsOneWidget);
    expect(find.byType(EInkRefreshSettingsSection), findsOneWidget);

    await tester.pumpWidget(
      _wrapApp(const Scaffold(body: HomeBookshelfSettings())),
    );
    await tester.pumpAndSettle();
    final autoHideTile = tester.widget<SettingsTile>(
      find.byKey(const ValueKey('home-settings-auto-hide-bar')),
    );
    expect(autoHideTile.enabled, isFalse);
    expect(autoHideTile.initialValue, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'VocabularyPage flashcard advances sequentially in All and Due modes without skipping',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final word1 = _sampleWord().copyWith(id: 'w1', word: 'alpha');
    final word2 = _sampleWord().copyWith(id: 'w2', word: 'beta');

    // 1. All Words mode: item remains after review -> must advance to beta (not wrap to alpha)
    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(body: VocabularyPage(key: ValueKey('vocab-all'))),
        overrides: [
          vocabularyProvider.overrideWith(
            (ref) => _FakeVocabularyNotifier([word1, word2]),
          ),
          vocabularySummaryProvider.overrideWith(
            (ref) async => const VocabularySummary(total: 2, due: 2, mastered: 0),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('vocabulary-flashcard-mode-btn')));
    await tester.pumpAndSettle();
    expect(find.text('alpha'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('vocabulary-flashcard-reveal-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('认识').first);
    await tester.pumpAndSettle();
    expect(find.text('beta'), findsOneWidget);

    // 2. Due mode: item is removed on review -> [w1, w2, w3] -> next must be w2 (not skip to w3)
    final word3 = _sampleWord().copyWith(id: 'w3', word: 'gamma');
    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(body: VocabularyPage(key: ValueKey('vocab-due'))),
        overrides: [
          vocabularyProvider.overrideWith(
            (ref) => _FakeVocabularyNotifier(
              [word1, word2, word3],
              removeOnFamiliar: true,
            ),
          ),
          vocabularySummaryProvider.overrideWith(
            (ref) async => const VocabularySummary(total: 3, due: 3, mastered: 0),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('vocabulary-flashcard-mode-btn')));
    await tester.pumpAndSettle();
    expect(find.text('alpha'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('vocabulary-flashcard-reveal-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('认识').first);
    await tester.pumpAndSettle();
    expect(find.text('beta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'InteractionSettings clamps malformed custom tap-zone config and resets defaults cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Prefs().pageTurnMode = PageTurnMode.custom.code;
    Prefs().customPageTurnConfig = [99, -2, 0];
    Prefs().pageTurnStyle = PageTurn.cover;

    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(
          body: InteractionSettings(key: ValueKey('interaction-malformed')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('interaction-tap-zone-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('interaction-tap-zone-8')), findsOneWidget);

    final resetBtn = find.byKey(const ValueKey('interaction-reset-btn'));
    await tester.scrollUntilVisible(
      resetBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(resetBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();

    expect(Prefs().pageTurnStyle, PageTurn.slide);
    expect(Prefs().pageTurnMode, PageTurnMode.simple.code);
    expect(Prefs().customPageTurnConfig.length, 9);
    expect(tester.takeException(), isNull);
  });
}
