import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/reading_page.dart'
    show shouldHandleGlobalReaderKey;
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/reading_page/reader_image_overlay_layer.dart';
import 'package:anx_reader/page/book_player/image_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _sample =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAGAAAABACAIAAABqVuVZAAAAhklEQVR4nO3QMRGAMBRAsUphRFOVVA7CEIMIhv+G3EVB1nV2yvvcKWt8RJAgQYJCxkcECRIkKESQIEGCBAkSJEhQxPiIIEGCBIUIEiRIkCBBggQJihgfESRIkKAQQYIECRIkSJAgQRHjI4IECRIUIkiQIEGCBAkSJChifESQIEGCQgQJ+ucD0EEJ0rKE4iMAAAAASUVORK5CYII=';

class _RouteCounter extends NavigatorObserver {
  int pushes = 0;
  int pops = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pushes++;
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => pops++;
}

/// Fake book view with the actual in-place modal host. It stands in for the
/// native WebView, whose pointer and key handling must not run while blocked.
class _BookPage extends StatefulWidget {
  const _BookPage({required super.key});

  @override
  State<_BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<_BookPage> {
  int page = 7;
  int taps = 0;
  int drags = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => taps++,
      onHorizontalDragEnd: (_) => drags++,
      child: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.arrowRight) {
            setState(() => page++);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: ColoredBox(
          color: const Color(0xffe8dfc8),
          child: Center(
            child: Semantics(
              label: 'Synthetic book page $page',
              child: Text('CFI synthetic-$page'),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReaderRoute extends StatefulWidget {
  const _ReaderRoute({required super.key, required this.book});

  final GlobalKey<_BookPageState> book;

  @override
  State<_ReaderRoute> createState() => _ReaderRouteState();
}

class _ReaderRouteState extends State<_ReaderRoute> {
  String? image;

  void open() {
    if (image == null) setState(() => image = _sample);
  }

  void close() => setState(() => image = null);

  @override
  Widget build(BuildContext context) {
    return ReaderImageOverlayLayer(
      image: image,
      bookName: 'Synthetic book',
      onClose: close,
      child: Scaffold(
        body: Stack(children: [
          Positioned.fill(child: _BookPage(key: widget.book)),
          Positioned(
            left: 20,
            top: 20,
            child: TextButton(onPressed: open, child: const Text('Open image')),
          ),
        ]),
      ),
    );
  }
}

void main() {
  test('global reader keyboard fallback is blocked during image preview', () {
    expect(
      shouldHandleGlobalReaderKey(
        mounted: true,
        bottomBarOffstage: true,
        isCurrentRoute: true,
        isDrawerOpen: false,
        isEditingText: false,
        readerHasFocus: false,
        imageViewerVisible: true,
      ),
      isFalse,
    );
  });

  testWidgets(
      'image overlay retains reader route and page, blocks input, closes on Escape and system Back',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 600);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    await tester.runAsync(() => L10n.delegate.load(const Locale('en')));
    final observer = _RouteCounter();
    final book = GlobalKey<_BookPageState>();
    final route = GlobalKey<_ReaderRouteState>();

    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [observer],
      locale: const Locale('en'),
      supportedLocales: L10n.supportedLocales,
      localizationsDelegates: L10n.localizationsDelegates,
      builder: (context, child) =>
          ReaderComponentTheme(motion: false, child: child!),
      home: Scaffold(body: Builder(builder: (context) {
        return TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
                builder: (_) => _ReaderRoute(key: route, book: book)),
          ),
          child: const Text('Read'),
        );
      })),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    final original = book.currentState!;
    final pushes = observer.pushes;
    final pops = observer.pops;
    expect(original.page, 7);

    await tester.tap(find.text('Open image'));
    await tester.pumpAndSettle();
    // Let Flutter decode the harmless, synthetic test PNG.
    await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsOneWidget);
    expect(tester.getRect(find.byKey(const ValueKey('image-viewer-viewport'))),
        const Rect.fromLTWH(0, 0, 800, 600));
    expect(identical(book.currentState, original), isTrue);
    expect(observer.pushes, pushes);
    expect(observer.pops, pops);
    expect(find.text('Open image').hitTestable(), findsNothing);

    // A click and drag on the preview must not reach the book.
    await tester.tapAt(const Offset(400, 300));
    await tester.dragFrom(const Offset(400, 300), const Offset(100, 0));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsOneWidget);
    expect(original.taps, 0);
    expect(original.drags, 0);
    expect(original.page, 7);

    // Escape leaves the route mounted, not the whole reading page.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
    expect(identical(book.currentState, original), isTrue);
    expect(observer.pops, pops);
    expect(original.page, 7);
    expect(find.text('Open image').hitTestable(), findsOneWidget);

    // An outside click dismisses the modal without turning the underlying page.
    route.currentState!.open();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
    expect(original.taps, 0);
    expect(original.page, 7);
    expect(observer.pops, pops);

    // System Back must likewise be consumed once; another Back can leave the
    // reading route as usual. There is never a new Navigator route for a photo.
    route.currentState!.open();
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
    expect(observer.pops, pops);
    expect(book.currentState, same(original));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(observer.pops, pops + 1);
    expect(book.currentState, isNull);
    expect(find.text('Read'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
