import 'package:anx_reader/page/reading_page.dart'
    show isPrimaryFocusEditingText, shouldHandleGlobalReaderKey;
import 'package:flutter/material.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Minimal test harness mirroring [ReadingPage]'s focus lifecycle, drawer,
/// AI split panel, AI bottom sheet, toolbar visibility, and global key handler
/// without requiring native WebView / database plugins.
class _ReadingFocusHarness extends StatefulWidget {
  const _ReadingFocusHarness({
    super.key,
    required this.onNextPage,
    required this.onPrevPage,
  });

  final VoidCallback onNextPage;
  final VoidCallback onPrevPage;

  @override
  State<_ReadingFocusHarness> createState() => _ReadingFocusHarnessState();
}

class _ReadingFocusHarnessState extends State<_ReadingFocusHarness> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final FocusNode _readerFocusNode;
  bool bottomBarOffstage = true;
  bool showAiSplitPanel = false;

  @override
  void initState() {
    super.initState();
    _readerFocusNode = FocusNode(debugLabel: 'test_reading_page_focus');
    HardwareKeyboard.instance.addHandler(_globalReaderKeyHandler);
    _scheduleReaderFocus();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_globalReaderKeyHandler);
    _readerFocusNode.dispose();
    super.dispose();
  }

  void requestReaderFocus() {
    if (!bottomBarOffstage) return;
    _readerFocusNode.requestFocus();
  }

  void _scheduleReaderFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        requestReaderFocus();
      }
    });
  }

  bool _globalReaderKeyHandler(KeyEvent event) {
    if (!mounted) return false;
    final isCurrentRoute = ModalRoute.of(context)?.isCurrent == true;
    final isDrawerOpen = _scaffoldKey.currentState?.isDrawerOpen ?? false;
    if (!shouldHandleGlobalReaderKey(
      mounted: mounted,
      bottomBarOffstage: bottomBarOffstage,
      isCurrentRoute: isCurrentRoute,
      isDrawerOpen: isDrawerOpen,
      isEditingText: isPrimaryFocusEditingText(),
      readerHasFocus: _readerFocusNode.hasFocus,
      aiSplitVisible: showAiSplitPanel,
    )) {
      return false;
    }
    if (event is! KeyDownEvent) return false;
    final result =
        _handleReaderKeyEvent(_readerFocusNode, event, requireFocus: false);
    return result == KeyEventResult.handled;
  }

  KeyEventResult _handleReaderKeyEvent(
    FocusNode node,
    KeyEvent event, {
    bool requireFocus = true,
  }) {
    if (!mounted ||
        !bottomBarOffstage ||
        ModalRoute.of(context)?.isCurrent != true ||
        (_scaffoldKey.currentState?.isDrawerOpen ?? false) ||
        isPrimaryFocusEditingText()) {
      return KeyEventResult.ignored;
    }
    if (requireFocus && !_readerFocusNode.hasFocus) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.space) {
      widget.onNextPage();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      widget.onPrevPage();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void openDrawer() {
    _scaffoldKey.currentState?.openDrawer();
  }

  void setToolbarVisible(bool visible) {
    setState(() {
      bottomBarOffstage = !visible;
      if (visible) {
        _readerFocusNode.unfocus();
      } else {
        requestReaderFocus();
      }
    });
  }

  void openAiSplitPanel() {
    setState(() {
      showAiSplitPanel = true;
    });
  }

  Future<void> openAiPopup() async {
    await showReaderSheet<void>(
      context: context,
      initialHeight: .8,
      liquidScrimOpacity: .15,
      fill: true,
      minFillHeight: 160,
      builder: (context) => const SizedBox(
        height: 200,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: TextField(key: ValueKey('ai-popup-input')),
        ),
      ),
    ).whenComplete(_scheduleReaderFocus);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      onDrawerChanged: (isOpened) {
        if (isOpened) {
          _readerFocusNode.unfocus();
        } else {
          _scheduleReaderFocus();
        }
      },
      drawer: Drawer(
        child: Column(
          children: [
            const TextField(key: ValueKey('drawer-search-input')),
            TextButton(
              key: const ValueKey('toc-chapter-item'),
              onPressed: () {
                setToolbarVisible(false);
                _scaffoldKey.currentState?.closeDrawer();
              },
              child: const Text('Chapter 2'),
            ),
          ],
        ),
      ),
      body: Row(
        children: [
          Expanded(
            child: Focus(
              focusNode: _readerFocusNode,
              onKeyEvent: _handleReaderKeyEvent,
              child: const ColoredBox(
                color: Colors.white,
                child: Center(child: Text('Reader')),
              ),
            ),
          ),
          if (showAiSplitPanel)
            SizedBox(
              width: 300,
              child: Column(
                children: [
                  IconButton(
                    key: const ValueKey('ai-close-button'),
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      setState(() {
                        showAiSplitPanel = false;
                      });
                      _scheduleReaderFocus();
                    },
                  ),
                  const TextField(key: ValueKey('ai-split-input')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

void main() {
  group('shouldHandleGlobalReaderKey', () {
    test('returns true only when reader is active, unobstructed, and unfocused',
        () {
      expect(
        shouldHandleGlobalReaderKey(
          mounted: true,
          bottomBarOffstage: true,
          isCurrentRoute: true,
          isDrawerOpen: false,
          isEditingText: false,
          readerHasFocus: false,
        ),
        isTrue,
      );
    });

    test('returns false when any guard blocks global handling', () {
      expect(
        shouldHandleGlobalReaderKey(
          mounted: true,
          bottomBarOffstage: true,
          isCurrentRoute: true,
          isDrawerOpen: false,
          isEditingText: false,
          readerHasFocus: false,
          aiSplitVisible: true,
        ),
        isFalse,
      );
      expect(
        shouldHandleGlobalReaderKey(
          mounted: false,
          bottomBarOffstage: true,
          isCurrentRoute: true,
          isDrawerOpen: false,
          isEditingText: false,
          readerHasFocus: false,
        ),
        isFalse,
      );
      expect(
        shouldHandleGlobalReaderKey(
          mounted: true,
          bottomBarOffstage: false,
          isCurrentRoute: true,
          isDrawerOpen: false,
          isEditingText: false,
          readerHasFocus: false,
        ),
        isFalse,
      );
      expect(
        shouldHandleGlobalReaderKey(
          mounted: true,
          bottomBarOffstage: true,
          isCurrentRoute: false,
          isDrawerOpen: false,
          isEditingText: false,
          readerHasFocus: false,
        ),
        isFalse,
      );
      expect(
        shouldHandleGlobalReaderKey(
          mounted: true,
          bottomBarOffstage: true,
          isCurrentRoute: true,
          isDrawerOpen: true,
          isEditingText: false,
          readerHasFocus: false,
        ),
        isFalse,
      );
      expect(
        shouldHandleGlobalReaderKey(
          mounted: true,
          bottomBarOffstage: true,
          isCurrentRoute: true,
          isDrawerOpen: false,
          isEditingText: true,
          readerHasFocus: false,
        ),
        isFalse,
      );
      expect(
        shouldHandleGlobalReaderKey(
          mounted: true,
          bottomBarOffstage: true,
          isCurrentRoute: true,
          isDrawerOpen: false,
          isEditingText: false,
          readerHasFocus: true,
        ),
        isFalse,
      );
    });
  });

  group('ReadingPage focus restoration and global key guards', () {
    testWidgets(
      'first ArrowRight and Space turn page immediately after TOC drawer closes',
      (tester) async {
        var nextPageCount = 0;
        var prevPageCount = 0;
        final key = GlobalKey<_ReadingFocusHarnessState>();

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: L10n.localizationsDelegates,
            builder: (context, child) => ReaderComponentTheme(
              ink: false,
              highMaterial: true,
              motion: false,
              child: child!,
            ),
            home: _ReadingFocusHarness(
              key: key,
              onNextPage: () => nextPageCount++,
              onPrevPage: () => prevPageCount++,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open TOC drawer and jump to a chapter (closing the drawer).
        key.currentState!.openDrawer();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('toc-chapter-item')));
        await tester.pumpAndSettle();

        // First ArrowRight must turn page immediately without being swallowed.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(nextPageCount, 1);

        // Space must also turn page immediately.
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(nextPageCount, 2);
        expect(prevPageCount, 0);
      },
    );

    testWidgets(
      'first ArrowRight turns page immediately after closing AI split panel',
      (tester) async {
        var nextPageCount = 0;
        final key = GlobalKey<_ReadingFocusHarnessState>();

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: L10n.localizationsDelegates,
            builder: (context, child) => ReaderComponentTheme(
              ink: false,
              highMaterial: true,
              motion: false,
              child: child!,
            ),
            home: _ReadingFocusHarness(
              key: key,
              onNextPage: () => nextPageCount++,
              onPrevPage: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open AI split panel and focus its TextField.
        key.currentState!.openAiSplitPanel();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('ai-split-input')));
        await tester.pumpAndSettle();

        // While TextField is focused, ArrowRight / Space must not turn pages.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(nextPageCount, 0);

        // Close the AI split panel via X button.
        await tester.tap(find.byKey(const ValueKey('ai-close-button')));
        await tester.pumpAndSettle();

        // First ArrowRight must immediately turn the page.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(nextPageCount, 1);
      },
    );

    testWidgets(
      'first ArrowRight turns page immediately after dismissing AI popup sheet',
      (tester) async {
        var nextPageCount = 0;
        final key = GlobalKey<_ReadingFocusHarnessState>();

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: L10n.localizationsDelegates,
            builder: (context, child) => ReaderComponentTheme(
              ink: false,
              highMaterial: true,
              motion: false,
              child: child!,
            ),
            home: _ReadingFocusHarness(
              key: key,
              onNextPage: () => nextPageCount++,
              onPrevPage: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open modal bottom sheet (route is no longer current).
        key.currentState!.openAiPopup();
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(nextPageCount, 0);

        // Dismiss the bottom sheet.
        Navigator.of(
                tester.element(find.byKey(const ValueKey('ai-popup-input'))))
            .pop();
        await tester.pumpAndSettle();

        // First ArrowRight after dismissal must turn the page immediately.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(nextPageCount, 1);
      },
    );

    testWidgets(
      'does not turn pages while drawer is open, toolbar is visible, or route is not current',
      (tester) async {
        var nextPageCount = 0;
        final key = GlobalKey<_ReadingFocusHarnessState>();

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: L10n.localizationsDelegates,
            builder: (context, child) => ReaderComponentTheme(
              ink: false,
              highMaterial: true,
              motion: false,
              child: child!,
            ),
            home: _ReadingFocusHarness(
              key: key,
              onNextPage: () => nextPageCount++,
              onPrevPage: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Drawer open: keys must not turn pages.
        key.currentState!.openDrawer();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(nextPageCount, 0);

        // Close drawer.
        Navigator.of(tester.element(find.byType(Drawer))).pop();
        await tester.pumpAndSettle();

        // 2. Toolbar visible (bottomBarOffstage == false): keys must not turn pages.
        key.currentState!.setToolbarVisible(true);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(nextPageCount, 0);

        // Hide toolbar again.
        key.currentState!.setToolbarVisible(false);
        await tester.pumpAndSettle();

        // 3. Secondary route pushed on top: keys must not turn pages.
        Navigator.of(key.currentContext!).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Book Detail')),
          ),
        );
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(nextPageCount, 0);
      },
    );
  });
}
