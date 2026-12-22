import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/widgets/reading_page/reading_workspace_host.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  testWidgets(
      'mobile ReadingWorkspaceHost installs backdrop scrim that blocks reader gestures and dismisses sheet',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var readerTaps = 0;
    var readerDrags = 0;
    var backdropDismisses = 0;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ReadingWorkspaceHost(
          visible: true,
          expanded: false,
          onDismissBackdrop: () => backdropDismisses++,
          reader: GestureDetector(
            key: const ValueKey('mock-reader'),
            behavior: HitTestBehavior.opaque,
            onTap: () => readerTaps++,
            onHorizontalDragStart: (_) => readerDrags++,
            child: const SizedBox.expand(),
          ),
          panel: const Center(child: Text('AI Panel')),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final backdrop =
        find.byKey(const ValueKey('reading-workspace-mobile-backdrop'));
    expect(backdrop, findsOneWidget);

    // Dragging on the exposed upper area must NOT leak to the reader below.
    await tester.drag(backdrop, const Offset(-120, 0));
    await tester.pump();
    expect(readerDrags, 0);

    // Tapping the exposed upper area dismisses the sheet instead of hitting reader.
    await tester.tap(backdrop);
    await tester.pump();
    expect(backdropDismisses, 1);
    expect(readerTaps, 0);
  });

  testWidgets(
      'wide split ReadingWorkspaceHost keeps reader interactive with no mobile backdrop scrim',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var readerTaps = 0;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ReadingWorkspaceHost(
          visible: true,
          expanded: false,
          onDismissBackdrop: () {},
          reader: GestureDetector(
            key: const ValueKey('mock-reader'),
            behavior: HitTestBehavior.opaque,
            onTap: () => readerTaps++,
            child: const SizedBox.expand(),
          ),
          panel: const Center(child: Text('AI Split')),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('reading-workspace-mobile-backdrop')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('mock-reader')));
    await tester.pump();
    expect(readerTaps, 1);
  });

  testWidgets(
      'ReadingWorkspaceHost defaults to ~48% half height, toggles via grabber, and differentiates keyboard expansion',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var expanded = false;
    var expandOnKeyboard = false;
    late StateSetter rebuildHost;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            rebuildHost = setState;
            return MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                viewInsets: EdgeInsets.zero,
              ),
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: ReadingWorkspaceHost(
                  visible: true,
                  expanded: expanded,
                  expandOnKeyboard: expandOnKeyboard,
                  onExpandedChanged: (next) => setState(() => expanded = next),
                  onDismissBackdrop: () {},
                  reader: const SizedBox.expand(),
                  panel: const Center(
                    key: ValueKey('workspace-panel-content'),
                    child: Text('Workspace Body'),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final halfRect =
        tester.getRect(find.byKey(const ValueKey('workspace-panel-content')));
    expect(halfRect.top, greaterThan(844 * 0.45));

    await tester.fling(
      find.byKey(const ValueKey('progressive-sheet-grabber')),
      const Offset(0, -300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(expanded, isTrue);

    await tester.fling(
      find.byKey(const ValueKey('progressive-sheet-grabber')),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(expanded, isFalse);

    // Note mode (expandOnKeyboard: false) stays compact above keyboard;
    // AI mode (expandOnKeyboard: true) fills available height above keyboard.
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            rebuildHost = setState;
            return MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                viewInsets: EdgeInsets.only(bottom: 300),
              ),
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: ReadingWorkspaceHost(
                  visible: true,
                  expanded: expanded,
                  expandOnKeyboard: expandOnKeyboard,
                  onExpandedChanged: (next) => setState(() => expanded = next),
                  onDismissBackdrop: () {},
                  reader: const SizedBox.expand(),
                  panel: const SizedBox.expand(
                    key: ValueKey('workspace-panel-content'),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final noteKeyboardRect =
        tester.getRect(find.byKey(const ValueKey('workspace-panel-content')));
    expect(noteKeyboardRect.top, greaterThan(150));

    rebuildHost(() => expandOnKeyboard = true);
    await tester.pumpAndSettle();
    final aiKeyboardRect =
        tester.getRect(find.byKey(const ValueKey('workspace-panel-content')));
    expect(aiKeyboardRect.top, lessThan(80));
  });

  testWidgets(
      'Reader State is never remounted across closed -> half -> full -> wide split transitions',
      (tester) async {
    _SentinelReaderState.initCount = 0;
    _SentinelReaderState.disposeCount = 0;
    var visible = false;
    var expanded = false;
    late StateSetter rebuildHost;

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            rebuildHost = setState;
            return Scaffold(
              body: ReadingWorkspaceHost(
                visible: visible,
                expanded: expanded,
                onDismissBackdrop: () {},
                reader: const _SentinelReader(key: ValueKey('sentinel-reader')),
                panel: const Center(child: Text('Panel')),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialState = tester.state<_SentinelReaderState>(
      find.byKey(const ValueKey('sentinel-reader')),
    );
    expect(_SentinelReaderState.initCount, 1);
    expect(_SentinelReaderState.disposeCount, 0);

    rebuildHost(() => visible = true);
    await tester.pumpAndSettle();
    expect(
      identical(
        initialState,
        tester.state(find.byKey(const ValueKey('sentinel-reader'))),
      ),
      isTrue,
    );

    rebuildHost(() => expanded = true);
    await tester.pumpAndSettle();
    expect(
      identical(
        initialState,
        tester.state(find.byKey(const ValueKey('sentinel-reader'))),
      ),
      isTrue,
    );

    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(
      identical(
        initialState,
        tester.state(find.byKey(const ValueKey('sentinel-reader'))),
      ),
      isTrue,
    );
    expect(_SentinelReaderState.initCount, 1);
    expect(_SentinelReaderState.disposeCount, 0);
  });

  testWidgets(
      'Half-sheet reveals lower-half selection via non-reflowing shift and resets on full/wide/closed',
      (tester) async {
    _SentinelReaderState.initCount = 0;
    _SentinelReaderState.disposeCount = 0;
    var visible = true;
    var expanded = false;
    var anchorRect = const Rect.fromLTRB(0.1, 0.78, 0.9, 0.84);
    late StateSetter rebuildHost;

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            rebuildHost = setState;
            return MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                padding: EdgeInsets.only(top: 24),
              ),
              child: Scaffold(
                body: ReadingWorkspaceHost(
                  visible: visible,
                  expanded: expanded,
                  selectionAnchorRect: anchorRect,
                  onDismissBackdrop: () {},
                  reader: const _SentinelReader(key: ValueKey('reveal-reader')),
                  panel: const Center(child: Text('Lookup Panel')),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Transform readerTransform() => tester.widget<Transform>(
          find.byKey(const ValueKey('progressive-sheet-reader-shift')),
        );

    final initialState = tester.state<_SentinelReaderState>(
      find.byKey(const ValueKey('reveal-reader')),
    );

    // Lower-half selection shifts reader upward (dy < -100) in Half mode.
    expect(readerTransform().transform.getTranslation().y, lessThan(-100));

    // Upper-half selection does NOT shift reader unnecessarily.
    rebuildHost(
      () => anchorRect = const Rect.fromLTRB(0.1, 0.15, 0.9, 0.22),
    );
    await tester.pumpAndSettle();
    expect(readerTransform().transform.getTranslation().y, 0.0);

    // Restore lower-half selection, then verify Full mode resets shift to 0 without remount.
    rebuildHost(
      () => anchorRect = const Rect.fromLTRB(0.1, 0.78, 0.9, 0.84),
    );
    await tester.pumpAndSettle();
    expect(readerTransform().transform.getTranslation().y, lessThan(-100));

    rebuildHost(() => expanded = true);
    await tester.pumpAndSettle();
    expect(readerTransform().transform.getTranslation().y, 0.0);

    // Wide split also resets shift to 0 and preserves reader State.
    rebuildHost(() => expanded = false);
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(readerTransform().transform.getTranslation().y, 0.0);

    // Closing resets shift to 0 on phone as well.
    await tester.binding.setSurfaceSize(const Size(390, 844));
    rebuildHost(() => visible = false);
    await tester.pumpAndSettle();
    expect(readerTransform().transform.getTranslation().y, 0.0);
    expect(
      identical(
        initialState,
        tester.state(find.byKey(const ValueKey('reveal-reader'))),
      ),
      isTrue,
    );
    expect(_SentinelReaderState.initCount, 1);
    expect(_SentinelReaderState.disposeCount, 0);
  });

  testWidgets(
      'Note mode with open keyboard keeps mobile backdrop scrim above compact sheet',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var readerTaps = 0;
    var dismisses = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            viewInsets: EdgeInsets.only(bottom: 300),
          ),
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: ReadingWorkspaceHost(
              visible: true,
              expanded: false,
              expandOnKeyboard: false,
              onDismissBackdrop: () => dismisses++,
              reader: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => readerTaps++,
                child: const SizedBox.expand(),
              ),
              panel: const Center(child: Text('Note Editor')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final backdrop =
        find.byKey(const ValueKey('reading-workspace-mobile-backdrop'));
    expect(backdrop, findsOneWidget);
    await tester.tap(backdrop);
    await tester.pump();
    expect(dismisses, 1);
    expect(readerTaps, 0);
  });
}

class _SentinelReader extends StatefulWidget {
  const _SentinelReader({super.key});

  @override
  State<_SentinelReader> createState() => _SentinelReaderState();
}

class _SentinelReaderState extends State<_SentinelReader> {
  static int initCount = 0;
  static int disposeCount = 0;

  @override
  void initState() {
    super.initState();
    initCount++;
  }

  @override
  void dispose() {
    disposeCount++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
