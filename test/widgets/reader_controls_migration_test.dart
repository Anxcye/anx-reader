import 'dart:async';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/ai_prompts.dart';
import 'package:anx_reader/enums/lang_list.dart';
import 'package:anx_reader/enums/sync_protocol.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/models/ai_provider.dart';
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/models/sync_status.dart';
import 'package:anx_reader/providers/sync_status.dart';
import 'package:anx_reader/page/home_page/ai_page.dart';
import 'package:anx_reader/page/settings_page/ai.dart';
import 'package:anx_reader/page/settings_page/sync.dart';
import 'package:anx_reader/page/settings_page/translate.dart';
import 'package:anx_reader/widgets/ai/chat_controls.dart';
import 'package:anx_reader/widgets/ai/model_picker_dialog.dart';
import 'package:anx_reader/widgets/bookshelf/book_bottom_sheet.dart';
import 'package:anx_reader/widgets/bookshelf/book_opened_folder.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader/widgets/common/reader_swipe_row.dart';
import 'package:anx_reader/widgets/common/reader_tab_view.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/more_settings.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/page_turning/page_turn_dropdown.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/dashboard_tile_detail_view.dart';
import 'package:anx_reader/widgets/statistic/dashboard_tiles/tiles/top_book_tile.dart';
import 'package:anx_reader/widgets/statistic/statistic_card.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<BuildContext> host(
  WidgetTester tester, {
  Widget child = const Text('Home'),
  bool motion = false,
  bool ink = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  await Prefs().initPrefs();
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 720);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    navigatorKey: navigatorKey,
    locale: const Locale('zh', 'CN'),
    supportedLocales: L10n.supportedLocales,
    localizationsDelegates: L10n.localizationsDelegates,
    builder: (context, child) => ProviderScope(
        child: ReaderComponentTheme(motion: motion, ink: ink, child: child!)),
    home: Scaffold(body: Center(child: child)),
  ));
  await tester.pumpAndSettle();
  return tester.element(find.byType(Scaffold));
}

class _LocalSyncStatus extends SyncStatus {
  @override
  Future<SyncStatusModel> build() async => const SyncStatusModel(
        localOnly: [],
        remoteOnly: [],
        both: [],
        nonExistent: [],
        downloading: [],
        uploading: [],
      );
}

class _DetailTile extends TopBookTile {
  const _DetailTile();

  @override
  Widget buildFlipSide(BuildContext context, WidgetRef ref) =>
      const Text('Book title', style: TextStyle(fontSize: 20));
}

void main() {
  testWidgets('page-turn presets and custom cells work on a narrow phone',
      (t) async {
    final context = await host(t);
    t.view.physicalSize = const Size(320, 568);
    final l10n = L10n.of(context);
    showReaderDialog<void>(
        context: context,
        builder: (_) =>
            const ReadingSettingsPanel(initial: ReadingSettings.style));
    await t.pumpAndSettle();
    await t.tap(find.text(l10n.readingPageOther));
    await t.pumpAndSettle();
    final scroll = find.byKey(const PageStorageKey('other'));
    await t.drag(scroll, const Offset(0, -1200));
    await t.pumpAndSettle();
    final preset = find.byWidgetPredicate((w) =>
        w is ui.AnxPress &&
        w.label == '${l10n.readingPagePageTurningMethod} 2');
    await t.ensureVisible(preset);
    await t.pumpAndSettle();
    await t.tap(preset);
    await t.pumpAndSettle();
    expect(Prefs().pageTurningType, 1);
    final custom = find.text(l10n.pageTurnModeCustom);
    await t.ensureVisible(custom);
    await t.pumpAndSettle();
    await t.tap(custom);
    await t.pumpAndSettle();
    expect(Prefs().pageTurnMode, 'custom');
    expect(find.byType(PageTurnDropdown), findsNWidgets(9));
    await t.tap(find.byType(PageTurnDropdown).first);
    await t.pumpAndSettle();
    await t.tap(find.text(l10n.pageTurnActionNone).last);
    await t.pumpAndSettle();
    expect(Prefs().customPageTurnConfig.first, 0);
    await t.tap(find.text(l10n.pageTurnModeSimple));
    await t.pumpAndSettle();
    expect(Prefs().pageTurnMode, 'simple');
    expect(find.byType(PageTurnDropdown), findsNothing);
  });

  testWidgets(
      'a flipped statistics tile inherits normal text on an overlay route',
      (t) async {
    final context = await host(t);
    Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      pageBuilder: (_, __, ___) =>
          const DashboardTileDetailView(tile: _DetailTile(), heroTag: 'detail'),
    ));
    await t.pumpAndSettle();
    final style = DefaultTextStyle.of(t.element(find.text('Book title'))).style;
    expect(style.color, Theme.of(context).textTheme.bodyMedium!.color);
    expect(style.decoration, isNot(TextDecoration.underline));
  });

  testWidgets('a long folder scrolls to the last book with the footer pinned',
      (t) async {
    final context = await host(t);
    final books = List.generate(
        30,
        (i) => Book.mock()
            .copyWith(id: i + 1, title: 'Book $i', coverPath: 'cover-$i.png'));
    showReaderDialog<void>(
        context: context,
        builder: (_) => ProviderScope(
            overrides: [syncStatusProvider.overrideWith(_LocalSyncStatus.new)],
            child: BookOpenedFolder(books: books, groupName: 'Folder')));
    await t.pumpAndSettle();
    final footer = find.text(L10n.of(context).commonEdit);
    final before = t.getTopLeft(footer);
    expect(find.byKey(const ValueKey(30)).hitTestable(), findsNothing);
    await t.drag(
        find.byKey(const ValueKey('folder-books')), const Offset(0, -3600));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey(30)).hitTestable(), findsOneWidget);
    expect(t.getTopLeft(footer), before);
    await t.tap(footer);
    await t.pumpAndSettle();
    expect(find.text(L10n.of(context).commonCancel), findsOneWidget);
  });

  testWidgets(
      'phone sheets paint through the bottom inset and keep controls clear',
      (t) async {
    final context = await host(t);
    t.view.padding = const FakeViewPadding(top: 42, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 42, bottom: 34);
    await t.pumpAndSettle();
    showReaderSheet<void>(
        context: context,
        fill: true,
        headerBuilder: (_) => const Text('Header'),
        builder: (_) => const Align(
            alignment: Alignment.bottomCenter, child: Text('Apply')));
    await t.pumpAndSettle();
    final surface = find.byType(ui.AnxSheetSurface);
    expect(t.getBottomLeft(surface), const Offset(0, 720));
    expect(t.getBottomLeft(find.text('Apply')).dy, lessThanOrEqualTo(686));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    final controller =
        showBookDragActions(t.element(find.text('Home')), Book.mock());
    await t.pumpAndSettle();
    expect(t.getBottomLeft(surface), const Offset(0, 720));
    expect(t.getBottomLeft(find.byType(BookBottomSheet)).dy,
        lessThanOrEqualTo(686));
    expect(find.text('Home').hitTestable(), findsOneWidget);
    controller.close();
    await t.pumpAndSettle();
  });

  testWidgets(
      'first chat opening and keyboard resize keep the draft and controls',
      (t) async {
    final context = await host(t);
    final l10n = L10n.of(context);
    var notifications = 0;
    void countChanges() => notifications++;
    Prefs().addListener(countChanges);
    addTearDown(() => Prefs().removeListener(countChanges));
    showHomeAiSheet(context);
    await t.pumpAndSettle();
    expect(Prefs().getAiProviders(), isNotEmpty);
    expect(notifications, 0);
    await t.tap(find.text(l10n.aiQuickPromptExplain));
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 310);
    await t.pumpAndSettle();
    final field = find.byType(EditableText);
    expect(t.widget<EditableText>(field).controller.text,
        l10n.aiQuickPromptExplainText);
    expect(
        t.getBottomLeft(find.byType(ChatComposer)).dy, lessThanOrEqualTo(410));
    expect(find.byType(ChatStarters), findsOneWidget);
    t.view.physicalSize = const Size(320, 568);
    t.view.padding = const FakeViewPadding(top: 47);
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    expect(
        t.getBottomLeft(find.byType(ChatComposer)).dy, lessThanOrEqualTo(268));
    expect(t.widget<EditableText>(field).controller.text,
        l10n.aiQuickPromptExplainText);
  });

  testWidgets('chat suggestions distinguish preview from immediate send',
      (t) async {
    final calls = <(String, bool)>[];
    await host(t,
        child: ChatStarters(
            chips: const [],
            suggestions: const ['Summarize'],
            onPrompt: (prompt, {sendImmediately = false}) =>
                calls.add((prompt, sendImmediately))));
    await t.tap(find.text('Summarize'));
    await t.pumpAndSettle();
    await t.longPress(find.text('Summarize'));
    await t.pumpAndSettle();
    expect(calls, [('Summarize', false), ('Summarize', true)]);
  });

  testWidgets('loading owns only its route, even under a later confirmation',
      (t) async {
    await host(t, motion: true);
    final pending = Completer<int>();
    final task = withReaderLoading(label: 'Upload', run: () => pending.future);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Upload'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.text('Upload'), findsOneWidget);

    var closed = 0;
    final result = showReaderDialog<bool>(
        onDismiss: () => closed++,
        builder: (context) =>
            ReaderDialog(title: const Text('Confirm'), actions: [
              ReaderDialogAction(
                  label: 'OK',
                  onPressed: () => Navigator.of(context).pop(true)),
            ]));
    await t.pump();
    pending.complete(42);
    await t.pumpAndSettle();
    expect(await task, 42);
    expect(find.text('Upload'), findsNothing);
    expect(find.text('Confirm'), findsOneWidget);
    expect(closed, 0);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(await result, isTrue);
    expect(closed, 1);
    expect(navigatorKey.currentState!.canPop(), isFalse);
  });

  testWidgets('loading preserves errors and returns to the previous page',
      (t) async {
    await host(t);
    final task = withReaderLoading<void>(
        label: 'Work', run: () async => throw StateError('failed'));
    await expectLater(task, throwsStateError);
    await t.pumpAndSettle();
    expect(find.text('Work'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets(
      'a narrow WebDAV dialog keeps entered text through keyboard changes',
      (t) async {
    final context = await host(t);
    showWebdavDialog(context);
    await t.pumpAndSettle();
    final inputs = find.byType(EditableText);
    expect(inputs, findsNWidgets(3));
    expect(t.widget<EditableText>(inputs.last).obscureText, isTrue);
    await t.enterText(inputs.first, 'https://example.org/');
    t.view.physicalSize = const Size(320, 480);
    t.view.viewInsets = const FakeViewPadding(bottom: 230);
    await t.pumpAndSettle();
    expect(t.widget<EditableText>(inputs.first).controller.text,
        'https://example.org/');
    final save = find.text(L10n.of(context).commonSave);
    await t.ensureVisible(save);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(save).dy, lessThanOrEqualTo(250));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(ReaderDialog), findsNothing);
  });

  testWidgets(
      'WebDAV save trims the URL without changing credentials or other options',
      (t) async {
    final context = await host(t);
    Prefs().setSyncInfo(
        SyncProtocol.webdav, {'extraOption': true, 'username': 'reader'});
    showWebdavDialog(context);
    await t.pumpAndSettle();
    final inputs = find.byType(EditableText);
    await t.enterText(inputs.first, ' https://example.org/cloud/ ');
    await t.enterText(inputs.last, '  pass  ');
    await t.tap(find.text(L10n.of(context).commonSave));
    await t.pumpAndSettle();
    expect(Prefs().getSyncInfo(SyncProtocol.webdav), {
      'url': 'https://example.org/cloud/',
      'username': 'reader',
      'password': '  pass  ',
      'extraOption': true,
    });
  });

  testWidgets(
      'reading date returns only on confirmation and clamps to the archive',
      (t) async {
    final context = await host(t, ink: true);
    final result = showReadingDatePicker(context, DateTime(1990));
    await t.pumpAndSettle();
    expect(t.widget<ui.AnxCalendar>(find.byType(ui.AnxCalendar)).value,
        DateTime(2024));
    await t.tap(find.text('15'));
    await t.pumpAndSettle();
    await t.tap(find.text(L10n.of(context).commonConfirm));
    await t.pumpAndSettle();
    expect(await result, DateTime(2024, 1, 15));
    final cancel = showReadingDatePicker(context, DateTime.now());
    await t.pumpAndSettle();
    await t.tap(find.text(L10n.of(context).commonCancel));
    await t.pumpAndSettle();
    expect(await cancel, isNull);
  });

  testWidgets('language search updates only the requested translation mode',
      (t) async {
    final context = await host(t, motion: true);
    final prefs = Prefs();
    prefs.translateTo = LangListEnum.english;
    prefs.fullTextTranslateTo = LangListEnum.dutch;
    final pick =
        showTranslationLanguageSheet(context, isFrom: false, fullText: true);
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText), 'french');
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpAndSettle();
    expect(find.byType(ui.AnxChoiceRow), findsOneWidget);
    await t.tap(find.byType(ui.AnxChoiceRow));
    await t.pumpAndSettle();
    expect(await pick, isTrue);
    expect(prefs.fullTextTranslateTo, LangListEnum.french);
    expect(prefs.translateTo, LangListEnum.english);
    t.view.resetViewInsets();
    final cancel =
        showTranslationLanguageSheet(context, isFrom: false, fullText: false);
    await t.pumpAndSettle();
    await t.enterText(find.byType(EditableText), 'no-such-language');
    await t.pumpAndSettle();
    expect(find.byType(ui.AnxStatusView), findsOneWidget);
    await t.tapAt(const Offset(2, 2));
    await t.pumpAndSettle();
    expect(await cancel, isNull);
    expect(prefs.translateTo, LangListEnum.english);
  });

  testWidgets(
      'a full sheet allocates the keyboard inset once and keeps a bounded viewport',
      (t) async {
    final context = await host(t);
    showReaderSheet<void>(
        context: context,
        fill: true,
        initialHeight: .65,
        builder: (context) => Column(children: [
              Expanded(
                  child: ListView.builder(
                      itemCount: 90, itemBuilder: (_, i) => Text('Item $i'))),
              Text('Inset ${MediaQuery.viewInsetsOf(context).bottom}'),
            ]));
    await t.pumpAndSettle();
    const key = ValueKey('sheetBody');
    final before = t.getSize(find.byKey(key)).height;
    await t.tap(find.byKey(const ValueKey('sheetGrip')));
    await t.pumpAndSettle();
    expect(t.getSize(find.byKey(key)).height, greaterThan(before));
    t.view.viewInsets = const FakeViewPadding(bottom: 260);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(find.text('Inset 0.0')).dy, lessThan(460));
    await t.tapAt(const Offset(1, 1));
    await t.pumpAndSettle();
    expect(find.byKey(key), findsNothing);
  });

  testWidgets(
      'swipe actions work both ways and preserve note long press and secondary click',
      (t) async {
    var actions = 0;
    var selected = 0;
    await host(t,
        child: ReaderSwipeRow(
          actions: [
            ui.AnxMenuItem('Delete', ui.AnxGlyph.trash, () => actions++,
                destructive: true)
          ],
          child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () => selected++,
              child: const SizedBox(
                  width: 300, height: 64, child: Center(child: Text('Note')))),
        ));
    await t.longPress(find.text('Note'));
    await t.pumpAndSettle();
    expect(selected, 1);
    for (final delta in [-140.0, 140.0]) {
      await t.drag(find.text('Note'), Offset(delta, 0));
      await t.pumpAndSettle();
      await t.tap(find.byType(ui.AnxLineIcon));
      await t.pumpAndSettle();
      expect(find.byType(ui.AnxLineIcon), findsNothing);
    }
    expect(actions, 2);
    await t.tap(find.text('Note'),
        kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(actions, 3);
  });

  testWidgets('tabs jump without animation on ink and stay in sync on swipe',
      (t) async {
    await host(t,
        motion: true,
        ink: true,
        child: ReaderTabView(
            labels: ['A', 'B', 'C'],
            children: [Text('First'), Text('Second'), Text('Third')]));
    await t.tap(find.text('C'));
    await t.pump();
    expect(find.text('Third'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(280, 0));
    await t.pumpAndSettle();
    expect(t.widget<ui.AnxTabs>(find.byType(ui.AnxTabs)).selected, 1);
    expect(find.text('Second'), findsOneWidget);
  });

  testWidgets(
      'settings swipes retain the CSS draft, scroll and current book style',
      (t) async {
    final context = await host(t, motion: true);
    final l10n = L10n.of(context);
    Prefs().customCSSEnabled = true;
    showReaderDialog<void>(
        context: context,
        builder: (_) =>
            const ReadingSettingsPanel(initial: ReadingSettings.style));
    await t.pumpAndSettle();
    final css = find.byType(EditableText);
    final controller = t.widget<EditableText>(css).controller;
    await t.ensureVisible(css);
    await t.pumpAndSettle();
    await t.enterText(css, 'p { color: green; }');
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    final editorY = t.getTopLeft(css).dy;
    final page = find.byType(PageView);
    Future<void> swipe(double dx, int tab) async {
      final bounds = t.getRect(page);
      await t.dragFrom(
          bounds.topLeft + Offset(dx > 0 ? 4 : bounds.width - 4, 82),
          Offset(dx, 0));
      await t.pumpAndSettle();
      expect(t.widget<ui.AnxTabs>(find.byType(ui.AnxTabs)).selected, tab);
    }

    await swipe(240, 0);
    await t.tap(find.text(l10n.readingPageWritingDirectionVertical));
    await t.pumpAndSettle();
    expect(Prefs().bookStyle.maxColumnCount, 1);
    await t.tap(find.text(l10n.readingPageOther));
    await t.pumpAndSettle();
    expect(t.widget<ui.AnxTabs>(find.byType(ui.AnxTabs)).selected, 2);
    await swipe(240, 1);
    expect(t.widget<EditableText>(css).controller, same(controller));
    expect(controller.text, 'p { color: green; }');
    expect(t.getTopLeft(css).dy, closeTo(editorY, 1));
    expect(find.text(l10n.readingPageVerticleMargin), findsOneWidget);
    await swipe(-240, 2);
    await t.tapAt(const Offset(4, 4));
    await t.pumpAndSettle();
    expect(find.byType(ReadingSettingsPanel), findsNothing);
    expect(Prefs().customCSS, isNot(contains('green')));
  });

  testWidgets('reading style values and controls fit a small phone', (t) async {
    final context = await host(t);
    t.view.physicalSize = const Size(320, 568);
    showReaderDialog<void>(
        context: context,
        builder: (_) =>
            const ReadingSettingsPanel(initial: ReadingSettings.style));
    await t.pumpAndSettle();
    expect(find.byType(ui.AnxSlider), findsWidgets);
    expect(find.byType(ui.AnxSwitch), findsWidgets);
    await t.tap(find.byType(ui.AnxSwitch).first);
    await t.pumpAndSettle();
    expect(Prefs().useBookStyles, isTrue);
  });
  testWidgets(
      'prompt editor replaces the selection and only saves a confirmed draft',
      (t) async {
    final context = await host(t, motion: true);
    const prompt = AiPrompts.translate;
    final l10n = L10n.of(context);
    Prefs().saveAiPrompt(prompt, 'Replace me');
    void open() {
      showPromptEditor(context,
          prompt: prompt, title: 'Translate', variables: const ['text']);
    }

    open();
    await t.pumpAndSettle();
    final input = t.widget<EditableText>(find.byType(EditableText)).controller;
    input.selection = const TextSelection(baseOffset: 8, extentOffset: 10);
    await t.tap(find.text('{{text}}'));
    await t.pumpAndSettle();
    expect(input.text, 'Replace {{text}}');
    expect(input.selection.baseOffset, input.text.length);
    await t.tap(find.text(l10n.commonSave));
    await t.pumpAndSettle();
    expect(Prefs().getAiPrompt(prompt), 'Replace {{text}}');
    open();
    await t.pumpAndSettle();
    await t.tap(find.text(l10n.commonReset));
    await t.pumpAndSettle();
    expect(t.widget<EditableText>(find.byType(EditableText)).controller.text,
        prompt.getPrompt());
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(Prefs().getAiPrompt(prompt), 'Replace {{text}}');
  });
  testWidgets('model picker keeps manual input through keyboard resize',
      (t) async {
    final context = await host(t);
    final model = showModelPickerDialog(
        context: context,
        provider: const AiProvider(
            id: 'local', title: 'Local', url: '', protocol: AiProtocol.openai),
        currentModel: 'original');
    await t.pumpAndSettle();
    final field = find.byType(EditableText);
    expect(t.widget<EditableText>(field).controller.text, 'original');
    await t.enterText(field, '  another-model  ');
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    await t.tap(find.text(L10n.of(context).commonConfirm));
    await t.pumpAndSettle();
    expect(await model, 'another-model');
  });

  testWidgets('dismissing a sheet does not crush a fixed composer', (t) async {
    final context = await host(t);
    showReaderSheet<void>(
        context: context,
        fill: true,
        initialHeight: .7,
        builder: (_) => const Column(children: [
              Spacer(),
              SizedBox(height: 110, child: Text('Compose'))
            ]));
    await t.pumpAndSettle();
    final gesture = await t
        .startGesture(t.getCenter(find.byKey(const ValueKey('sheetGrip'))));
    await gesture.moveBy(const Offset(0, 30));
    await t.pump();
    await gesture.moveBy(const Offset(0, 385));
    await t.pump();
    expect(t.getSize(find.byKey(const ValueKey('sheetBody'))).height,
        lessThan(135));
    expect(t.takeException(), isNull);
    await gesture.moveBy(const Offset(0, 175));
    await gesture.up();
    await t.pumpAndSettle();
    expect(find.text('Compose'), findsNothing);
  });
}
