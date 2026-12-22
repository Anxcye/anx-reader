import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/book_note.dart';
import 'package:anx_reader/models/selection_snapshot.dart';
import 'package:anx_reader/providers/ai_workspace.dart';
import 'package:anx_reader/widgets/context_menu/context_menu.dart';
import 'package:anx_reader/widgets/context_menu/excerpt_menu.dart';
import 'package:anx_reader/widgets/context_menu/selection_idea_editor.dart';
import 'package:anx_reader/enums/selection_menu_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

SelectionSnapshot _sampleSelection({
  String text = '阅读是与作者的深度对话。',
  String cfi = 'epubcfi(/6/4!/4/2:0)',
}) =>
    SelectionSnapshot(
      sessionId: 10,
      revision: 1,
      rangeType: SelectionRangeType.sentence,
      trigger: SelectionTrigger.longPress,
      text: text,
      cfi: cfi,
      contextText: '上下文片段',
      chapterIndex: 0,
      canMovePrevious: true,
      canMoveNext: true,
      supportsRangeSelection: true,
    );

Widget _wrap(Widget child, {bool zh = true, bool eink = false}) => MaterialApp(
      locale: Locale(zh ? 'zh' : 'en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: eink),
        child: Scaffold(body: child),
      ),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    await L10n.delegate.load(const Locale('zh'));
    await L10n.delegate.load(const Locale('en'));
  });

  test('smart bubble placement prefers below, flips above, and falls back on E-INK',
      () {
    // 1. Anchor near top -> places below anchor
    final below = computeSelectionBubblePlacement(
      anchorRect: const Rect.fromLTRB(0.2, 0.2, 0.8, 0.25),
      viewportOrigin: Offset.zero,
      viewportSize: const Size(400, 800),
      screenSize: const Size(400, 800),
      safePadding: const EdgeInsets.only(top: 24, bottom: 20),
      keyboardHeight: 0,
      estimatedHeight: 120,
      eInkMode: false,
      dockAtTop: false,
      usesMouse: false,
    );
    expect(below.top, greaterThan(200));
    expect(below.bottom, isNull);

    // 2. Anchor near bottom -> flips above anchor
    final above = computeSelectionBubblePlacement(
      anchorRect: const Rect.fromLTRB(0.2, 0.82, 0.8, 0.9),
      viewportOrigin: Offset.zero,
      viewportSize: const Size(400, 800),
      screenSize: const Size(400, 800),
      safePadding: const EdgeInsets.only(top: 24, bottom: 20),
      keyboardHeight: 0,
      estimatedHeight: 120,
      eInkMode: false,
      dockAtTop: true,
      usesMouse: false,
    );
    expect(above.top, lessThan(0.82 * 800));
    expect(above.top, greaterThanOrEqualTo(34));

    // 3. E-INK mode -> docks cleanly to edge
    final eink = computeSelectionBubblePlacement(
      anchorRect: const Rect.fromLTRB(0.2, 0.4, 0.8, 0.45),
      viewportOrigin: Offset.zero,
      viewportSize: const Size(400, 800),
      screenSize: const Size(400, 800),
      safePadding: const EdgeInsets.only(top: 24, bottom: 20),
      keyboardHeight: 0,
      estimatedHeight: 120,
      eInkMode: true,
      dockAtTop: false,
      usesMouse: false,
    );
    expect(eink.top, isNull);
    expect(eink.bottom, isNotNull);
  });

  testWidgets(
      'in-place highlight shows Remove label, 3 styles, 5 colors, and idea preview',
      (tester) async {
    final controller = AiWorkspaceController(bookId: 1);
    addTearDown(controller.dispose);
    final sel = _sampleSelection();
    controller.updateSelection(sel);
    controller.attachSavedAnnotation(
      BookNote(
        id: 9,
        bookId: 1,
        content: sel.text,
        cfi: sel.cfi,
        chapter: '第一章',
        type: 'highlight',
        color: 'F6D55C',
        readerNote: '这段话点出了全书主题。',
        updateTime: DateTime(2026),
      ),
    );

    final styleChanges = <(String, String)>[];
    var openedIdea = 0;

    await tester.pumpWidget(_wrap(Center(
      child: ExcerptMenu(
        controller: controller,
        actions: const [
          SelectionMenuAction.copy,
          SelectionMenuAction.highlight,
          SelectionMenuAction.note,
          SelectionMenuAction.lookupOrTranslate,
          SelectionMenuAction.ai,
        ],
        dictionary: false,
        hasAnnotation: true,
        showStyleBar: true,
        activeStyleType: 'highlight',
        activeStyleColor: 'F6D55C',
        existingIdeaPreview: '这段话点出了全书主题。',
        onAction: (_) {},
        onStyleChanged: (type, color) => styleChanges.add((type, color)),
        onOpenIdea: () => openedIdea++,
        onMore: () {},
        onClose: () {},
        onRange: (_) {},
        onAdjust: (_, __, ___) {},
        onExtend: () {},
        onUndoExtension: () {},
        onShowEnd: () {},
      ),
    )));
    await tester.pumpAndSettle();

    expect(find.text('取消划线'), findsOneWidget);
    expect(find.text('改想法'), findsOneWidget);
    expect(find.byKey(const ValueKey('selection-style-squiggly')), findsOneWidget);
    expect(find.byKey(const ValueKey('selection-color-F28B82')), findsOneWidget);
    expect(find.text('这段话点出了全书主题。'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('selection-style-squiggly')));
    await tester.tap(find.byKey(const ValueKey('selection-color-64B5F6')));
    await tester.tap(find.byKey(const ValueKey('selection-idea-preview')));

    expect(styleChanges, [
      ('squiggly', 'F28B82'),
      ('highlight', '64B5F6'),
    ]);
    expect(openedIdea, 1);
  });

  testWidgets('idea editor supports quick intent tags and per-CFI draft retention',
      (tester) async {
    final controller = AiWorkspaceController(bookId: 2);
    addTearDown(controller.dispose);
    final sel = _sampleSelection();
    controller.updateSelection(sel);
    controller.openSelectionPanel(SelectionPanelPage.note);

    var saved = 0;
    await tester.pumpWidget(_wrap(SelectionIdeaEditor(
      controller: controller,
      target: sel,
      chapterTitle: '第一章',
      editorUnavailable: false,
      onSave: () => saved++,
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('idea-tag-keyPoint')));
    await tester.pump();
    expect(controller.selectionNoteDraft, startsWith('【重点】'));
    expect(controller.ideaDraftForCfi(sel.cfi), startsWith('【重点】'));

    await tester.enterText(find.byType(TextFormField), '【重点】 很重要的观点');
    expect(controller.ideaDraftForCfi(sel.cfi), '【重点】 很重要的观点');

    // Reopen panel for the same CFI restores the draft
    controller.returnToSelection();
    controller.openSelectionPanel(SelectionPanelPage.note);
    expect(controller.selectionNoteDraft, '【重点】 很重要的观点');

    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    expect(saved, 1);
  });

  testWidgets(
      'short thought stays calm in Half mode on tap and auto-expands only on long note',
      (tester) async {
    final controller = AiWorkspaceController(bookId: 3);
    addTearDown(controller.dispose);
    final sel = _sampleSelection();
    controller.updateSelection(sel);
    controller.openSelectionPanel(SelectionPanelPage.note);
    expect(controller.sheetExpanded, isFalse);

    await tester.pumpWidget(_wrap(SelectionIdeaEditor(
      controller: controller,
      target: sel,
      chapterTitle: '第一章',
      editorUnavailable: false,
      onSave: () {},
    )));
    await tester.pumpAndSettle();

    final field = find.byType(TextFormField);
    await tester.tap(field);
    await tester.pump();
    expect(controller.sheetExpanded, isFalse);

    await tester.enterText(field, '简短记录一下灵感');
    await tester.pump();
    expect(controller.sheetExpanded, isFalse);

    final longText = List.filled(36, '深度思考这段话的论证结构。').join();
    await tester.enterText(field, longText);
    await tester.pump();
    expect(controller.sheetExpanded, isTrue);
  });
}
