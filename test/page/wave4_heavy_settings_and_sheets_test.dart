import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/models/ai_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/storege_info_model.dart';
import 'package:anx_reader/models/tag.dart';
import 'package:anx_reader/page/book_detail.dart';
import 'package:anx_reader/page/home_page/bookshelf_page.dart';
import 'package:anx_reader/page/settings_page/ai.dart';
import 'package:anx_reader/page/settings_page/storege.dart';
import 'package:anx_reader/page/settings_page/sync.dart';
import 'package:anx_reader/providers/ai_cache_count.dart';
import 'package:anx_reader/providers/book_list.dart';
import 'package:anx_reader/providers/storage_info.dart';
import 'package:anx_reader/providers/tags.dart';
import 'package:anx_reader/utils/color_scheme.dart';
import 'package:anx_reader/widgets/bookshelf/book_bottom_sheet.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:anx_reader/widgets/delete_confirm.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart' as provider;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeStorageInfo extends StorageInfo {
  @override
  Future<StorageInfoModel> build() async => StorageInfoModel(
        databaseSize: 2 * 1024 * 1024,
        booksSize: 40 * 1024 * 1024,
        fontSize: 8 * 1024 * 1024,
        cacheSize: 5 * 1024 * 1024,
        logSize: 512 * 1024,
        coverSize: 4 * 1024 * 1024,
      );
}

class _ErrorStorageInfo extends StorageInfo {
  @override
  Future<StorageInfoModel> build() => Future.error(StateError('disk failure'));
}

class _FakeAiCacheCount extends AiCacheCount {
  @override
  Future<int> build() async => 12;
}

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

Book _sampleBook() => Book(
      id: 101,
      title: '系统之美',
      coverPath: 'cover_101.png',
      filePath: 'systems.epub',
      lastReadPosition: '',
      readingPercentage: 0.35,
      author: '德内拉·梅多斯',
      isDeleted: false,
      rating: 5,
      createTime: DateTime(2026, 1, 1),
      updateTime: DateTime(2026, 2, 1),
    );

Widget _wrapApp(
  Widget child, {
  List<Override> overrides = const [],
  Key? scopeKey,
}) =>
    provider.ChangeNotifierProvider<Prefs>.value(
      value: Prefs(),
      child: ProviderScope(
        key: scopeKey,
        overrides: overrides,
        child: provider.Consumer<Prefs>(
          builder: (context, prefs, _) => MaterialApp(
            navigatorKey: navigatorKey,
            locale: const Locale('zh', 'CN'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            theme: colorSchema(prefs, context, Brightness.light),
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
      'SyncSetting shows 3-way scope card, and Bookshelf import + BookBottomSheet open via ProgressiveSheet',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final sample = _sampleBook();
    final pageNotifier = ValueNotifier<Widget>(
      const Scaffold(body: SyncSetting()),
    );
    addTearDown(pageNotifier.dispose);

    await tester.pumpWidget(
      _wrapApp(
        ValueListenableBuilder<Widget>(
          valueListenable: pageNotifier,
          builder: (_, child, __) => child,
        ),
        overrides: [
          bookListProvider.overrideWith(() => _FakeBookList([[sample]])),
          tagListProvider.overrideWith(_FakeTagList.new),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // 1. SyncSetting 3-way comparison card (Standard + E-INK)
    final comparisonCard =
        find.byKey(const ValueKey('sync-scope-comparison-card'));
    expect(comparisonCard, findsOneWidget);
    expect(
      find.descendant(of: comparisonCard, matching: find.text('WebDAV')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: comparisonCard, matching: find.text('CloudBase')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: comparisonCard, matching: find.text('自托管进度')),
      findsOneWidget,
    );

    Prefs().eInkMode = true;
    pageNotifier.value = const Scaffold(
      body: SyncSetting(key: ValueKey('sync-eink')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('sync-scope-comparison-card')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // 2. BookshelfPage '+' button opens Import ProgressiveSheet
    Prefs().eInkMode = false;
    late BuildContext bookshelfContext;
    pageNotifier.value = Builder(
      builder: (context) {
        bookshelfContext = context;
        return const BookshelfPage();
      },
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('bookshelf-import-btn')));
    await tester.pumpAndSettle();
    expect(find.byType(ProgressiveSheetHost), findsOneWidget);
    expect(
      find.byKey(const ValueKey('bookshelf-import-local-btn')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('bookshelf-import-wireless-btn')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('progressive-sheet-close-btn')));
    await tester.pumpAndSettle();
    expect(find.byType(ProgressiveSheetHost), findsNothing);

    // 3. showBookActionSheet opens Editorial BookBottomSheet without overflow
    showBookActionSheet(bookshelfContext, sample);
    await tester.pumpAndSettle();

    expect(find.byType(BookBottomSheet), findsOneWidget);
    expect(
      find.byKey(const ValueKey('book-sheet-detail-btn')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('book-sheet-share-btn')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('book-sheet-replace-btn')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('book-sheet-release-btn')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('progressive-sheet-close-btn')));
    await tester.pumpAndSettle();

    // 4. E-INK BookBottomSheet confirm icon is pure black and detail opens cleanly
    Prefs().eInkMode = true;
    showBookActionSheet(bookshelfContext, sample);
    await tester.pumpAndSettle();

    final deleteConfirmIconBtn = find.descendant(
      of: find.byType(DeleteConfirm),
      matching: find.byType(IconButton),
    );
    await tester.ensureVisible(deleteConfirmIconBtn);
    await tester.tap(deleteConfirmIconBtn);
    await tester.pumpAndSettle();

    final confirmIcons = tester.widgetList<Icon>(
      find.descendant(
        of: find.byType(DeleteConfirm),
        matching: find.byType(Icon),
      ),
    );
    expect(confirmIcons.every((icon) => icon.color == Colors.black), isTrue);

    final detailBtn = find.byKey(const ValueKey('book-sheet-detail-btn'));
    await tester.ensureVisible(detailBtn);
    await tester.tap(detailBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BookDetail), findsOneWidget);
    expect(find.byType(BookBottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'StorageSettings shows stacked distribution bar, error state, cache safety tip, and strict E-INK monochrome',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(body: StorageSettings()),
        overrides: [
          storageInfoProvider.overrideWith(_FakeStorageInfo.new),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('storage-distribution-bar')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('storage-cache-safety-tip')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    Prefs().eInkMode = true;
    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(body: StorageSettings(key: ValueKey('storage-eink'))),
        overrides: [
          storageInfoProvider.overrideWith(_FakeStorageInfo.new),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final einkBar = find.byKey(const ValueKey('storage-distribution-bar'));
    expect(einkBar, findsOneWidget);
    final coloredBoxes = tester.widgetList<ColoredBox>(
      find.descendant(of: einkBar, matching: find.byType(ColoredBox)),
    );
    const forbiddenGreys = {
      0xFF444444,
      0xFF777777,
      0xFFAAAAAA,
    };
    for (final box in coloredBoxes) {
      expect(forbiddenGreys.contains(box.color.toARGB32()), isFalse);
      expect(
        box.color == Colors.black || box.color == Colors.white,
        isTrue,
      );
    }
    final segmentDecoratedBoxes = tester
        .widgetList<DecoratedBox>(
          find.descendant(of: einkBar, matching: find.byType(DecoratedBox)),
        )
        .where((box) => box.position == DecorationPosition.foreground)
        .toList();
    expect(segmentDecoratedBoxes, isNotEmpty);
    expect(tester.takeException(), isNull);

    Prefs().eInkMode = false;
    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(body: StorageSettings(key: ValueKey('storage-error'))),
        scopeKey: const ValueKey('storage-error-scope'),
        overrides: [
          storageInfoProvider.overrideWith(_ErrorStorageInfo.new),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('storage-distribution-error')),
      findsOneWidget,
    );
    expect(find.text('正在统计存储占用…'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AISettings renders live summary card, 4 provider cards, and subpage survives parent unmount',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Prefs().saveAiProviders([
      AiProvider(
        id: 'general',
        title: 'DeepSeek',
        url: 'http://localhost:1234/v1',
        protocol: AiProtocol.openai,
        apiKeys: [AiApiKey(id: 'k1', key: 'secret')],
        model: 'deepseek-chat',
      ).toJson(),
    ]);
    Prefs().selectedAiService = 'general';

    final hostNotifier = ValueNotifier<Widget>(
      const Scaffold(body: AISettings()),
    );
    addTearDown(hostNotifier.dispose);

    await tester.pumpWidget(
      _wrapApp(
        ValueListenableBuilder<Widget>(
          valueListenable: hostNotifier,
          builder: (_, child, __) => child,
        ),
        overrides: [
          aiCacheCountProvider.overrideWith(_FakeAiCacheCount.new),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ai-live-summary-card')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('ai-general-provider-card')),
      findsOneWidget,
    );

    final promptsTile = find.byKey(const ValueKey('ai-subpage-prompts-cache'));
    await tester.scrollUntilVisible(
      promptsTile,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(promptsTile);
    await tester.pumpAndSettle();

    // Unmount parent AISettings while the pushed subpage remains active on top.
    hostNotifier.value = const Scaffold(body: SizedBox.shrink());
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.textContaining('12'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('12'), findsWidgets);

    final switchFinder = find.byType(CupertinoSwitch).first;
    await tester.scrollUntilVisible(
      switchFinder,
      -250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(switchFinder);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
