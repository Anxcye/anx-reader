import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/widgets/common/progressive_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  testWidgets(
      'ProgressiveSheetHost transitions closed -> half (48%) -> full (94%) and blocks backdrop leaks',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller =
        ProgressiveSheetController(initialDetent: SheetDetent.half);
    addTearDown(controller.dispose);

    var readerTaps = 0;
    var readerDrags = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => ProgressiveSheetHost(
              detent: controller.detent,
              onDetentChanged: controller.setDetent,
              headerTitle: '伴读测试',
              reader: GestureDetector(
                key: const ValueKey('sheet-mock-reader'),
                behavior: HitTestBehavior.opaque,
                onTap: () => readerTaps++,
                onHorizontalDragStart: (_) => readerDrags++,
                child: const SizedBox.expand(),
              ),
              panel: const Center(child: Text('Sheet Body')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify ~48% half height on 390x844
    final halfPanelRect = tester.getRect(find.text('Sheet Body'));
    expect(halfPanelRect.top, greaterThan(844 * 0.45));

    // Dragging on exposed backdrop must NOT leak to reader below.
    final backdrop = find.byKey(const ValueKey('progressive-sheet-backdrop'));
    expect(backdrop, findsOneWidget);
    await tester.drag(backdrop, const Offset(-120, 0));
    await tester.pump();
    expect(readerDrags, 0);

    // Drag grabber up to expand to full (~94%)
    await tester.fling(
      find.byKey(const ValueKey('progressive-sheet-grabber')),
      const Offset(0, -300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(controller.detent, SheetDetent.full);

    // Top 6% exposed strip remains guarded by backdrop; dragging doesn't leak
    // and tapping it cleanly steps Full -> Half.
    final fullBackdrop =
        find.byKey(const ValueKey('progressive-sheet-backdrop'));
    expect(fullBackdrop, findsOneWidget);
    await tester.drag(fullBackdrop, const Offset(-80, 0));
    await tester.pump();
    expect(readerDrags, 0);
    await tester.tap(fullBackdrop);
    await tester.pumpAndSettle();
    expect(controller.detent, SheetDetent.half);
    expect(readerTaps, 0);

    // Re-expand to full, then drag grabber down to return to half
    await tester.fling(
      find.byKey(const ValueKey('progressive-sheet-grabber')),
      const Offset(0, -300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(controller.detent, SheetDetent.full);

    await tester.fling(
      find.byKey(const ValueKey('progressive-sheet-grabber')),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(controller.detent, SheetDetent.half);

    // Tap exposed backdrop dismisses sheet without hitting reader
    await tester.tap(find.byKey(const ValueKey('progressive-sheet-backdrop')));
    await tester.pumpAndSettle();
    expect(controller.detent, SheetDetent.closed);
    expect(readerTaps, 0);
  });

  testWidgets('expandOnKeyboard differentiates note quick-capture vs AI chat',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final expandNotifier = ValueNotifier<bool>(false);
    addTearDown(expandNotifier.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            viewInsets: EdgeInsets.only(bottom: 300),
          ),
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: ValueListenableBuilder<bool>(
              valueListenable: expandNotifier,
              builder: (context, expandOnKeyboard, _) => ProgressiveSheetHost(
                detent: SheetDetent.half,
                expandOnKeyboard: expandOnKeyboard,
                headerTitle: '写想法',
                reader: const SizedBox.expand(),
                panel: const SizedBox(
                  key: ValueKey('sheet-panel-content'),
                  child: SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Note quick capture: stays compact above keyboard (not forced full height)
    final compactRect =
        tester.getRect(find.byKey(const ValueKey('sheet-panel-content')));
    expect(compactRect.top, greaterThan(150));

    // AI chat: expands to fill available height above keyboard
    expandNotifier.value = true;
    await tester.pumpAndSettle();
    final expandedRect =
        tester.getRect(find.byKey(const ValueKey('sheet-panel-content')));
    expect(expandedRect.top, lessThan(80));
  });

  testWidgets('Wide screen uses side split pane and keeps reader interactive',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var readerTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProgressiveSheetHost(
            detent: SheetDetent.half,
            headerTitle: 'Wide Split',
            reader: GestureDetector(
              key: const ValueKey('wide-mock-reader'),
              behavior: HitTestBehavior.opaque,
              onTap: () => readerTaps++,
              child: const SizedBox.expand(),
            ),
            panel: const Center(child: Text('Side Panel')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('progressive-sheet-backdrop')),
        findsNothing);
    expect(find.byKey(const ValueKey('progressive-sheet-grabber')),
        findsNothing);
    await tester.tap(find.byKey(const ValueKey('wide-mock-reader')));
    await tester.pump();
    expect(readerTaps, 1);
  });

  testWidgets('E-INK mode hides grabber and switches detents via buttons',
      (tester) async {
    Prefs().eInkMode = true;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller =
        ProgressiveSheetController(initialDetent: SheetDetent.half);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [AnxEditorialTokens.eInk()]),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => ProgressiveSheetHost(
              detent: controller.detent,
              onDetentChanged: controller.setDetent,
              eInkMode: true,
              headerTitle: '墨水屏面板',
              reader: const SizedBox.expand(),
              panel: const Center(child: Text('E-INK Content')),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('progressive-sheet-grabber')),
        findsNothing);

    await tester.tap(find.byKey(const ValueKey('progressive-sheet-toggle-btn')));
    await tester.pump();
    expect(controller.detent, SheetDetent.full);

    await tester.tap(find.byKey(const ValueKey('progressive-sheet-close-btn')));
    await tester.pump();
    expect(controller.detent, SheetDetent.closed);
  });

  testWidgets(
      'showProgressiveSheet handles full close, back-button full->half->pop, and external close()',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    late BuildContext hostContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    // Case 1: initialDetent == full -> explicit close button must close without soft-lock.
    var completed = false;
    showProgressiveSheet<void>(
      context: hostContext,
      title: '全框关闭测试',
      initialDetent: SheetDetent.full,
      builder: (_) => const Center(child: Text('Full Sheet 1')),
    ).whenComplete(() => completed = true);
    await tester.pumpAndSettle();
    expect(find.text('Full Sheet 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('progressive-sheet-close-btn')));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(find.text('Full Sheet 1'), findsNothing);

    // Case 2: initialDetent == half -> expand to full -> maybePop steps full->half->pop.
    final controller =
        ProgressiveSheetController(initialDetent: SheetDetent.half);
    addTearDown(controller.dispose);
    var completed2 = false;
    showProgressiveSheet<void>(
      context: hostContext,
      title: '半全返回测试',
      controller: controller,
      builder: (_) => const Center(child: Text('Sheet 2')),
    ).whenComplete(() => completed2 = true);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('progressive-sheet-toggle-btn')));
    await tester.pumpAndSettle();
    expect(controller.detent, SheetDetent.full);

    await Navigator.of(hostContext, rootNavigator: true).maybePop();
    await tester.pumpAndSettle();
    expect(completed2, isFalse);
    expect(controller.detent, SheetDetent.half);

    await Navigator.of(hostContext, rootNavigator: true).maybePop();
    await tester.pumpAndSettle();
    expect(completed2, isTrue);
    expect(find.text('Sheet 2'), findsNothing);

    // Case 3: external controller.close() pops modal route.
    final controller3 =
        ProgressiveSheetController(initialDetent: SheetDetent.half);
    addTearDown(controller3.dispose);
    var completed3 = false;
    showProgressiveSheet<void>(
      context: hostContext,
      title: '外部关闭测试',
      controller: controller3,
      builder: (_) => const Center(child: Text('Sheet 3')),
    ).whenComplete(() => completed3 = true);
    await tester.pumpAndSettle();
    expect(find.text('Sheet 3'), findsOneWidget);

    controller3.close();
    await tester.pumpAndSettle();
    expect(completed3, isTrue);
    expect(find.text('Sheet 3'), findsNothing);
  });

  testWidgets(
      'ProgressiveSheetHost ignores horizontal overscroll and collapses only on vertical overscroll',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller =
        ProgressiveSheetController(initialDetent: SheetDetent.full);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => ProgressiveSheetHost(
              detent: controller.detent,
              onDetentChanged: controller.setDetent,
              headerTitle: '滚动手势测试',
              reader: const SizedBox.expand(),
              panel: Column(
                children: [
                  SizedBox(
                    height: 60,
                    child: ListView.builder(
                      key: const ValueKey('sheet-horizontal-list'),
                      scrollDirection: Axis.horizontal,
                      physics: const ClampingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      itemCount: 3,
                      itemBuilder: (_, i) => SizedBox(
                        width: 140,
                        child: Center(child: Text('Chip $i')),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      key: const ValueKey('sheet-vertical-list'),
                      physics: const ClampingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      itemCount: 3,
                      itemBuilder: (_, i) => SizedBox(
                        height: 60,
                        child: Center(child: Text('Row $i')),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const ValueKey('sheet-horizontal-list')),
      const Offset(200, 0),
    );
    await tester.pumpAndSettle();
    expect(controller.detent, SheetDetent.full);

    await tester.drag(
      find.byKey(const ValueKey('sheet-vertical-list')),
      const Offset(0, 200),
    );
    await tester.pumpAndSettle();
    expect(controller.detent, SheetDetent.half);
  });

  testWidgets(
      'Grabber drag with keyboard inset inside resizing Scaffold avoids double-inset collapse',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller =
        ProgressiveSheetController(initialDetent: SheetDetent.half);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            viewInsets: EdgeInsets.only(bottom: 300),
          ),
          child: Scaffold(
            resizeToAvoidBottomInset: true,
            body: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => ProgressiveSheetHost(
                detent: controller.detent,
                expandOnKeyboard: true,
                onDetentChanged: controller.setDetent,
                headerTitle: '键盘拖拽测试',
                reader: const SizedBox.expand(),
                panel: const Center(child: Text('Keyboard Panel')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Drag slightly down (~50px on 544px available height => stays ~494px / ~90%, remains full/half without closing).
    await tester.drag(
      find.byKey(const ValueKey('progressive-sheet-grabber')),
      const Offset(0, 40),
    );
    await tester.pumpAndSettle();
    expect(controller.detent, isNot(SheetDetent.closed));
  });

  testWidgets(
      'BouncingScrollPhysics top pull collapses full -> half only once per drag',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final controller =
        ProgressiveSheetController(initialDetent: SheetDetent.full);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => ProgressiveSheetHost(
              detent: controller.detent,
              onDetentChanged: controller.setDetent,
              headerTitle: 'iOS 下拉单步测试',
              reader: const SizedBox.expand(),
              panel: ListView.builder(
                key: const ValueKey('ios-bouncing-list'),
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                itemCount: 3,
                itemBuilder: (_, i) => SizedBox(
                  height: 60,
                  child: Center(child: Text('Item $i')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Drag down continuously well past 56px across multiple frames.
    await tester.timedDrag(
      find.byKey(const ValueKey('ios-bouncing-list')),
      const Offset(0, 260),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();

    // Must stop at half, never skipping straight to closed in a single gesture.
    expect(controller.detent, SheetDetent.half);
  });

  testWidgets(
      'External controller syncs to closed on UI dismiss and can be reused to reopen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    late BuildContext hostContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    final sharedController =
        ProgressiveSheetController(initialDetent: SheetDetent.half);
    addTearDown(sharedController.dispose);

    showProgressiveSheet<void>(
      context: hostContext,
      title: '外部控制器复用',
      controller: sharedController,
      builder: (_) => const Center(child: Text('Reusable Body')),
    );
    await tester.pumpAndSettle();
    expect(sharedController.detent, SheetDetent.half);
    expect(find.text('Reusable Body'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('progressive-sheet-close-btn')));
    await tester.pumpAndSettle();
    expect(sharedController.detent, SheetDetent.closed);
    expect(find.text('Reusable Body'), findsNothing);

    // Reopen using the same previously-closed controller.
    showProgressiveSheet<void>(
      context: hostContext,
      title: '外部控制器复用',
      controller: sharedController,
      initialDetent: SheetDetent.half,
      builder: (_) => const Center(child: Text('Reopened Body')),
    );
    await tester.pumpAndSettle();
    expect(sharedController.detent, SheetDetent.half);
    expect(find.text('Reopened Body'), findsOneWidget);
  });

  testWidgets(
      'Keyboard-open Half note keeps backdrop scrim while expandOnKeyboard resets shift and hides scrim',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final expandNotifier = ValueNotifier<bool>(false);
    addTearDown(expandNotifier.dispose);
    var readerTaps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            padding: EdgeInsets.only(top: 24),
            viewInsets: EdgeInsets.only(bottom: 300),
          ),
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: ValueListenableBuilder<bool>(
              valueListenable: expandNotifier,
              builder: (context, expandOnKeyboard, _) => ProgressiveSheetHost(
                detent: SheetDetent.half,
                expandOnKeyboard: expandOnKeyboard,
                selectionAnchorRect: const Rect.fromLTRB(0.1, 0.78, 0.9, 0.84),
                headerTitle: '写想法防穿刺',
                reader: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => readerTaps++,
                  child: const SizedBox.expand(),
                ),
                panel: const Center(child: Text('Keyboard Panel')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Compact note sheet above keyboard must protect the upper exposed reader.
    final backdrop = find.byKey(const ValueKey('progressive-sheet-backdrop'));
    expect(backdrop, findsOneWidget);
    await tester.tap(backdrop);
    await tester.pump();
    expect(readerTaps, 0);

    // Expanding on keyboard fills full available height, hides scrim, and resets shift to 0.
    expandNotifier.value = true;
    await tester.pumpAndSettle();
    expect(backdrop, findsNothing);
    final shiftTransform = tester.widget<Transform>(
      find.byKey(const ValueKey('progressive-sheet-reader-shift')),
    );
    expect(shiftTransform.transform.getTranslation().y, 0.0);
  });

  testWidgets(
      'Full 94% sheet respects tall Dynamic Island safeTop clearance and exposes top strip',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(393, 852),
            padding: EdgeInsets.only(top: 59),
          ),
          child: const Scaffold(
            body: ProgressiveSheetHost(
              detent: SheetDetent.full,
              fullFraction: 0.94,
              headerTitle: '灵动岛安全间距',
              reader: SizedBox.expand(),
              panel: Center(
                key: ValueKey('island-panel-body'),
                child: Text('Panel'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toggleRect = tester.getRect(
      find.byKey(const ValueKey('progressive-sheet-toggle-btn')),
    );
    // Header must sit strictly below the 59dp Dynamic Island + 8dp breathing room.
    expect(toggleRect.top, greaterThanOrEqualTo(67.0));
  });
}
