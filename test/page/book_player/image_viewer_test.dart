import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as dart_ui;

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/book_player/image_viewer.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _captureDirectory =
    String.fromEnvironment('ANX_IMAGE_VIEWER_CAPTURE_DIR');
const _picture = ValueKey('image-viewer-picture');
const _viewport = ValueKey('image-viewer-viewport');
const _transform = ValueKey('image-viewer-transform');
const _syntheticBook = 'Illustrated Field Notes';

late String _dataUri;

Future<String> _makeSyntheticImage() async {
  // An asymmetric, original synthetic landscape so orientation is obvious
  // in geometry assertions and screenshot captures.
  final recorder = dart_ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const size = Size(900, 480);
  final background = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xffdce6ec), Color(0xfff4d2ae)],
    ).createShader(Offset.zero & size);
  canvas.drawRect(Offset.zero & size, background);
  canvas.drawCircle(
      const Offset(690, 120), 66, Paint()..color = const Color(0xffdf9764));
  final ridge = Path()
    ..moveTo(0, 365)
    ..lineTo(180, 120)
    ..lineTo(360, 330)
    ..lineTo(510, 165)
    ..lineTo(740, 365)
    ..lineTo(900, 235)
    ..lineTo(900, 480)
    ..lineTo(0, 480)
    ..close();
  canvas.drawPath(ridge, Paint()..color = const Color(0xff71898c));
  final foreground = Path()
    ..moveTo(0, 420)
    ..quadraticBezierTo(230, 300, 430, 415)
    ..quadraticBezierTo(700, 510, 900, 350)
    ..lineTo(900, 480)
    ..lineTo(0, 480)
    ..close();
  canvas.drawPath(foreground, Paint()..color = const Color(0xff365b65));
  canvas.drawRect(const Rect.fromLTWH(55, 45, 10, 64),
      Paint()..color = const Color(0xff365b65));
  canvas.drawRect(const Rect.fromLTWH(55, 45, 64, 10),
      Paint()..color = const Color(0xff365b65));
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.toInt(), size.height.toInt());
  picture.dispose();
  final bytes = (await image.toByteData(format: dart_ui.ImageByteFormat.png))!
      .buffer
      .asUint8List();
  image.dispose();
  // MIME is intentionally generic, as some EPUB blobs only have this type.
  return 'data:application/octet-stream;base64,${base64Encode(bytes)}';
}

Future<void> _capture(WidgetTester t, GlobalKey key, String name) async {
  if (_captureDirectory.isEmpty) return;
  await t.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = await image.toByteData(format: dart_ui.ImageByteFormat.png);
      Directory(_captureDirectory).createSync(recursive: true);
      File('$_captureDirectory/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

Rect _worldBounds(WidgetTester tester, Finder finder) {
  final box = tester.renderObject<RenderBox>(finder);
  final size = box.size;
  final corners = [
    Offset.zero,
    Offset(size.width, 0),
    Offset(0, size.height),
    Offset(size.width, size.height),
  ].map(box.localToGlobal).toList();
  return Rect.fromLTRB(
    corners.map((p) => p.dx).reduce(math.min),
    corners.map((p) => p.dy).reduce(math.min),
    corners.map((p) => p.dx).reduce(math.max),
    corners.map((p) => p.dy).reduce(math.max),
  );
}

double _zoom(WidgetTester tester) {
  final m = tester.widget<Transform>(find.byKey(_transform)).transform.storage;
  return math.sqrt(m[0] * m[0] + m[1] * m[1]);
}

double _angle(WidgetTester tester) {
  final m = tester.widget<Transform>(find.byKey(_transform)).transform.storage;
  return math.atan2(m[1], m[0]);
}

Finder _button(String name) => find.byKey(ValueKey('image-viewer-$name'));

Future<void> _waitFor(WidgetTester t, Finder finder) async {
  for (var spin = 0; spin < 100; spin++) {
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await t.pump();
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Image viewer did not render: $finder');
}

Widget _readerBackground(VoidCallback onTap, VoidCallback onScroll) {
  return Listener(
    behavior: HitTestBehavior.opaque,
    onPointerSignal: (_) => onScroll(),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ColoredBox(
        color: const Color(0xfff4ebd8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
          child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('CHAPTER 04   /   THE QUIET RIDGE',
                      style: TextStyle(
                          color: Color(0xff665b4c),
                          fontSize: 14,
                          letterSpacing: 1.2)),
                  const SizedBox(height: 30),
                  for (int i = 0; i < 4; i++) ...[
                    const Text(
                      'The trail followed the ridge into a place of still water and distant peaks. We paused to record the changing light before continuing toward the valley.',
                      style: TextStyle(
                          fontSize: 17, color: Color(0xff323530), height: 1.65),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 16),
                  ],
                ],
              )),
        ),
      ),
    ),
  );
}

class _Host extends StatefulWidget {
  const _Host(
      {required this.desktop,
      required this.image,
      required this.ink,
      required this.onBackgroundTap,
      required this.onBackgroundScroll});
  final bool desktop, ink;
  final String image;
  final VoidCallback onBackgroundTap, onBackgroundScroll;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool opened = true;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            _readerBackground(
                widget.onBackgroundTap, widget.onBackgroundScroll),
            if (opened)
              ImageViewer(
                  image: widget.image,
                  bookName: _syntheticBook,
                  onClose: () => setState(() => opened = false),
                  isDesktop: widget.desktop),
            if (!opened)
              Align(
                alignment: Alignment.bottomCenter,
                child: TextButton(
                  onPressed: () => setState(() => opened = true),
                  child: const Text('Reopen'),
                ),
              ),
          ],
        ),
      );
}

Future<void> _host(
  WidgetTester t,
  GlobalKey key,
  Size size, {
  required bool desktop,
  bool ink = false,
  bool dark = true,
  String? image,
  VoidCallback? onBackgroundTap,
  VoidCallback? onBackgroundScroll,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      theme: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        fontFamily: _captureDirectory.isEmpty ? null : 'AnxTestSans',
      ),
      builder: (context, child) => ReaderComponentTheme(
        ink: ink,
        motion: false,
        child: child!,
      ),
      home: _Host(
        desktop: desktop,
        ink: ink,
        image: image ?? _dataUri,
        onBackgroundTap: onBackgroundTap ?? () {},
        onBackgroundScroll: onBackgroundScroll ?? () {},
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await L10n.delegate.load(const Locale('en'));
    if (_captureDirectory.isNotEmpty) {
      for (final family in [
        'AnxTestSans',
        'AnxSans',
        'packages/anx_reader_ui/AnxSans',
      ]) {
        final loader = FontLoader(family)
          ..addFont(rootBundle.load('packages/anx_reader_ui/assets/Sans.ttf'));
        await loader.load();
      }
    }
    _dataUri = await _makeSyntheticImage();
  });

  testWidgets(
      'desktop actual buttons/wheel/drag/keyboard, quarter-turn fit, modal close',
      (t) async {
    final key = GlobalKey();
    int taps = 0, scrolls = 0;
    await _host(t, key, const Size(1040, 720),
        desktop: true,
        onBackgroundTap: () => taps++,
        onBackgroundScroll: () => scrolls++);
    await _waitFor(t, find.byKey(_picture));
    await t.pumpAndSettle();
    expect(find.byType(ImageViewer), findsOneWidget);
    final scrim =
        t.widget<ColoredBox>(find.byKey(const ValueKey('image-viewer-scrim')));
    expect(scrim.color.a, greaterThan(0));
    expect(scrim.color.a, lessThan(1));
    expect(_zoom(t), closeTo(1, .01));
    expect(_angle(t), closeTo(0, .01));
    final initial = _worldBounds(t, find.byKey(_picture));
    final viewport = t.getRect(find.byKey(_viewport));
    expect(viewport, const Rect.fromLTWH(0, 0, 1040, 720));
    expect(initial.width / initial.height, closeTo(900 / 480, .01));
    await _capture(t, key, 'desktop-fit');

    await t.tap(_button('rotate-right'));
    await t.pumpAndSettle();
    final rotated = _worldBounds(t, find.byKey(_picture));
    expect(_angle(t), closeTo(math.pi / 2, .01));
    expect(rotated.width / rotated.height, closeTo(480 / 900, .01));
    expect(rotated.width, lessThanOrEqualTo(viewport.width + .1));
    expect(rotated.height, lessThanOrEqualTo(viewport.height + .1));
    await _capture(t, key, 'desktop-rotated-fit');
    await t.tap(_button('zoom-in'));
    await t.tap(_button('zoom-in'));
    await t.pumpAndSettle();
    expect(_zoom(t), greaterThan(1.4));
    final zoomed = _worldBounds(t, find.byKey(_picture));
    await t.sendEventToBinding(PointerScrollEvent(
      position: viewport.center,
      scrollDelta: const Offset(0, -120),
    ));
    await t.pumpAndSettle();
    expect(_zoom(t), greaterThan(1.6));
    final beforePan = _worldBounds(t, find.byKey(_picture)).center;
    final drag = await t.startGesture(viewport.center);
    await drag.moveBy(const Offset(0, -30));
    await t.pump();
    await drag.moveBy(const Offset(0, -40));
    await drag.up();
    await t.pumpAndSettle();
    final afterPan = _worldBounds(t, find.byKey(_picture)).center;
    expect(afterPan.dy, lessThan(beforePan.dy - 10));
    expect(scrolls, 0);
    expect(taps, 0);
    expect(zoomed.height, greaterThan(rotated.height));
    await _capture(t, key, 'desktop-rotated-zoomed');
    await t.tap(_button('fit'));
    await t.pumpAndSettle();
    expect(_zoom(t), closeTo(1, .01));
    expect(_angle(t), closeTo(math.pi / 2, .01));
    await t.tap(_button('reset'));
    await t.pumpAndSettle();
    expect(_angle(t), closeTo(0, .01));
    await t.sendKeyEvent(LogicalKeyboardKey.equal);
    await t.pumpAndSettle();
    expect(_zoom(t), greaterThan(1));
    await t.tap(_button('zoom-out'));
    await t.pumpAndSettle();
    expect(_zoom(t), closeTo(1, .01));
    final provider = t.widget<Image>(find.byKey(_picture)).image;
    await t.tapAt(const Offset(5, 150));
    await t.pumpAndSettle();
    expect(find.byType(ImageViewer), findsOneWidget);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
    expect(PaintingBinding.instance.imageCache.containsKey(provider), isFalse);
    expect(taps, 0);
    await t.tap(find.text('Reopen'));
    await _waitFor(t, find.byKey(_picture));
    expect(_zoom(t), closeTo(1, .01));
    expect(_angle(t), closeTo(0, .01));
    await t.tap(_button('close'));
    await t.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'mobile two-finger twist/pinch, one-finger pan, double tap and reset',
      (t) async {
    final key = GlobalKey();
    await _host(t, key, const Size(390, 844), desktop: false, dark: false);
    await _waitFor(t, find.byKey(_picture));
    expect(_button('zoom-in'), findsNothing);
    expect(_button('rotate-left'), findsNothing);
    final viewport = t.getRect(find.byKey(_viewport));
    final center = viewport.center;
    await _capture(t, key, 'mobile-fit');
    final left =
        await t.startGesture(center - const Offset(55, 0), pointer: 11);
    final right =
        await t.startGesture(center + const Offset(55, 0), pointer: 12);
    for (var step = 1; step <= 8; step++) {
      final radius = 55.0 + 12 * step;
      final angle = step * math.pi / 32;
      final arm = Offset(math.cos(angle), math.sin(angle)) * radius;
      await left.moveTo(center - arm);
      await right.moveTo(center + arm);
      await t.pump();
    }
    await left.up();
    await right.up();
    await t.pumpAndSettle();
    expect(_zoom(t), greaterThan(1.1));
    expect(_angle(t).abs(), greaterThan(.2));
    await _capture(t, key, 'mobile-pinch-twist');
    final beforePan = _worldBounds(t, find.byKey(_picture)).center;
    final drag = await t.startGesture(center);
    await drag.moveBy(const Offset(-24, 5));
    await t.pump();
    await drag.moveBy(const Offset(-45, 30));
    await drag.up();
    await t.pumpAndSettle();
    expect(_worldBounds(t, find.byKey(_picture)).center, isNot(beforePan));
    final zoom = _zoom(t);
    final angle = _angle(t);
    // Double-tap the image at its own center to reset the gesture transform.
    final imageCenter = _worldBounds(t, find.byKey(_picture)).center;
    await t.tapAt(imageCenter);
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(imageCenter);
    await t.pumpAndSettle();
    expect(zoom, greaterThan(1));
    expect(angle.abs(), greaterThan(.1));
    expect(_zoom(t), closeTo(1, .01));
    expect(_angle(t), closeTo(0, .01));
    await t.tapAt(center);
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(center);
    await t.pumpAndSettle();
    expect(_zoom(t), closeTo(2, .05));
    await t.tap(_button('reset'));
    await t.pumpAndSettle();
    expect(_zoom(t), closeTo(1, .01));
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'pinch and rotation paint to the screen edges under safe controls',
      (t) async {
    final key = GlobalKey();
    const screen = Rect.fromLTWH(0, 0, 390, 844);
    const insets = FakeViewPadding(left: 12, top: 54, right: 16, bottom: 34);
    t.view.viewPadding = insets;
    t.view.padding = insets;
    await _host(t, key, screen.size, desktop: false);
    await _waitFor(t, find.byKey(_picture));
    expect(t.getRect(find.byKey(_viewport)), screen);
    final close = t.getRect(_button('close'));
    final reset = t.getRect(_button('reset'));
    expect(close.top, greaterThanOrEqualTo(insets.top));
    expect(close.left, greaterThanOrEqualTo(insets.left));
    expect(t.getRect(_button('share')).right,
        lessThanOrEqualTo(screen.right - insets.right));
    expect(reset.bottom, lessThanOrEqualTo(screen.bottom - insets.bottom));

    // Compare the actual pixels in the system inset areas. Transformed image
    // bounds alone would miss an ancestor clipping the canvas.
    Future<List<int>?> edgePixels() => t.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          try {
            final bytes = (await image.toByteData())!;
            return [
              for (final y in [4, image.height - 5])
                bytes.getUint32((y * image.width + image.width ~/ 2) * 4)
            ];
          } finally {
            image.dispose();
          }
        });

    final before = (await edgePixels())!;
    final center = screen.center;
    final left = await t.startGesture(center - const Offset(50, 0));
    final right = await t.startGesture(center + const Offset(50, 0));
    for (var step = 1; step <= 12; step++) {
      final angle = step * math.pi / 24;
      final arm = Offset(math.cos(angle), math.sin(angle)) * (50.0 + step * 12);
      await left.moveTo(center - arm);
      await right.moveTo(center + arm);
      await t.pump();
    }
    await left.up();
    await right.up();
    await t.pumpAndSettle();
    expect(_angle(t).abs(), greaterThan(1));
    expect(_zoom(t), greaterThan(1.5));
    final after = (await edgePixels())!;
    expect(after.first, isNot(before.first));
    expect(after.last, isNot(before.last));
    expect(t.getRect(_button('close')), close);
    expect(t.getRect(_button('reset')), reset);
    await _capture(t, key, 'mobile-full-bleed');
    await t.tapAt(const Offset(195, 4));
    await t.pumpAndSettle();
    expect(find.byType(ImageViewer), findsOneWidget);
    await t.tap(_button('reset'));
    await t.pumpAndSettle();
    expect(_zoom(t), closeTo(1, .01));
    expect(_angle(t), closeTo(0, .01));
    await t.tap(_button('close'));
    await t.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'hybrid desktop still accepts touch pinch and twist without losing buttons',
      (t) async {
    await _host(t, GlobalKey(), const Size(800, 600), desktop: true);
    await _waitFor(t, find.byKey(_picture));
    expect(_button('rotate-left'), findsOneWidget);
    final center = t.getRect(find.byKey(_viewport)).center;
    final left =
        await t.startGesture(center - const Offset(70, 0), pointer: 21);
    final right =
        await t.startGesture(center + const Offset(70, 0), pointer: 22);
    for (var step = 1; step <= 6; step++) {
      final arm =
          Offset(math.cos(step * .1), math.sin(step * .1)) * (70.0 + 12 * step);
      await left.moveTo(center - arm);
      await right.moveTo(center + arm);
      await t.pump();
    }
    await left.up();
    await right.up();
    await t.pumpAndSettle();
    expect(_zoom(t), greaterThan(1.1));
    expect(_angle(t).abs(), greaterThan(.2));
    await t.tap(_button('reset'));
    await t.pumpAndSettle();
    expect(_angle(t), closeTo(0, .01));
    expect(_zoom(t), closeTo(1, .01));
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'narrow desktop/ink fits rotated image and handles viewport resize',
      (t) async {
    final key = GlobalKey();
    await _host(t, key, const Size(320, 240), desktop: true, ink: true);
    await _waitFor(t, find.byKey(_picture));
    await t.ensureVisible(_button('rotate-right'));
    await t.tap(_button('rotate-right'));
    await t.pumpAndSettle();
    final before = _worldBounds(t, find.byKey(_picture));
    final viewport = t.getRect(find.byKey(_viewport));
    expect(before.height, lessThanOrEqualTo(viewport.height + .1));
    t.view.physicalSize = const Size(410, 310);
    await t.pumpAndSettle();
    final after = _worldBounds(t, find.byKey(_picture));
    final resized = t.getRect(find.byKey(_viewport));
    expect(after.height, lessThanOrEqualTo(resized.height + .1));
    expect(after.width, lessThanOrEqualTo(resized.width + .1));
    final scrim =
        t.widget<ColoredBox>(find.byKey(const ValueKey('image-viewer-scrim')));
    expect(scrim.color.r, 1);
    expect(scrim.color.a, lessThan(1));
    t.view.physicalSize = const Size(320, 110);
    await t.pumpAndSettle();
    expect(_button('close'), findsOneWidget);
    expect(_button('fit'), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final data in ['invalid-data', 'data:image/png;base64,YmFk']) {
    testWidgets('invalid image can be dismissed without save/share', (t) async {
      await _host(t, GlobalKey(), const Size(390, 844),
          desktop: false, image: data);
      await _waitFor(t, find.text('Unable to display this image'));
      expect(t.widget<ui.AnxPress>(_button('download')).onTap, isNull);
      expect(t.widget<ui.AnxPress>(_button('share')).onTap, isNull);
      await t.tap(_button('close'));
      await t.pumpAndSettle();
      expect(find.byType(ImageViewer), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
