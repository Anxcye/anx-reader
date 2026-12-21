import 'dart:io';
import 'dart:ui' as ui;

import 'package:anx_reader_ui/settings_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final file = File('/System/Library/Fonts/Supplemental/Arial Unicode.ttf');
    if (Platform.environment.containsKey('ANX_SETTINGS_SHOTS') &&
        file.existsSync()) {
      final bytes = ByteData.sublistView(await file.readAsBytes());
      for (final name in ['Roboto', '.SF UI Text', 'Fixture Arial']) {
        await (FontLoader(name)..addFont(Future.value(bytes))).load();
      }
    }
  });

  Widget preview({
    Locale locale = const Locale('en'),
    double scale = 1,
    bool highContrast = false,
    bool initiallyDark = false,
    bool ink = false,
    GlobalKey? capture,
  }) => RepaintBoundary(
    key: capture,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('fa'), Locale('zh')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          highContrast: highContrast,
          disableAnimations: highContrast,
        ),
        child: child!,
      ),
      home: AnxSettingsPreview(initiallyDark: initiallyDark, ink: ink),
    ),
  );

  void viewport(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  }

  testWidgets('mobile choices and switches only affect this preview session', (
    tester,
  ) async {
    viewport(tester, const Size(390, 844));
    await tester.pumpWidget(preview());
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    var scaffold = tester.element(find.byType(Scaffold));
    expect(Theme.of(scaffold).brightness, Brightness.dark);
    expect(find.textContaining('Changes are not saved'), findsOneWidget);

    final pageTurn = find.text('Page turn');
    await tester.ensureVisible(pageTurn);
    await tester.tap(pageTurn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Page curl'));
    await tester.pumpAndSettle();
    expect(find.text('Page curl'), findsOneWidget);

    final larger = find.byTooltip('Larger text');
    await tester.ensureVisible(larger);
    await tester.tap(larger);
    await tester.pumpAndSettle();
    expect(find.text('18'), findsOneWidget);

    final sync = find.widgetWithText(SwitchListTile, 'WebDAV');
    await tester.ensureVisible(sync);
    await tester.tap(sync);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(sync).value, isTrue);
    expect(find.textContaining('No server is contacted'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(preview());
    scaffold = tester.element(find.byType(Scaffold));
    expect(Theme.of(scaffold).brightness, Brightness.light);
    await tester.scrollUntilVisible(sync, 250);
    expect(tester.widget<SwitchListTile>(sync).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop settings section can be selected with keyboard focus', (
    tester,
  ) async {
    viewport(tester, const Size(1200, 800));
    await tester.pumpWidget(preview(initiallyDark: true));
    expect(find.text('Appearance'), findsNWidgets(2));
    expect(find.text('Page turn'), findsNothing);
    for (int i = 0; i < 7 && find.text('Page turn').evaluate().isEmpty; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }
    expect(find.text('Page turn'), findsOneWidget);
    final tile = find.widgetWithText(ListTile, 'Page turn');
    expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '320px Persian, 200% text and high contrast avoid horizontal overflow',
    (tester) async {
      viewport(tester, const Size(320, 760));
      await tester.pumpWidget(
        preview(locale: const Locale('fa'), scale: 2, highContrast: true),
      );
      expect(
        Directionality.of(tester.element(find.byType(Scaffold))),
        TextDirection.rtl,
      );
      expect(find.text('تنظیمات'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      final themeRow = find.text('پوسته');
      if (themeRow.hitTestable().evaluate().isEmpty) {
        await tester.ensureVisible(themeRow);
        await tester.pumpAndSettle();
      }
      expect(themeRow.hitTestable(), findsOneWidget);
      await tester.tap(themeRow);
      await tester.pumpAndSettle();
      expect(find.text('سیستم'), findsWidgets);
      expect(find.text('روشن'), findsOneWidget);
      expect(find.text('تاریک'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'an embedded route keeps its own back and returns to the caller',
    (tester) async {
      viewport(tester, const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const AnxSettingsPreview()),
                ),
                child: const Text('Open preview'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open preview'));
      await tester.pumpAndSettle();
      expect(find.byType(AnxSettingsPreview), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Open preview'), findsOneWidget);
    },
  );

  for (final frame in [
    (name: 'phone-light', size: const Size(390, 844), dark: false, rtl: false),
    (name: 'desktop-dark', size: const Size(1120, 770), dark: true, rtl: false),
    (name: 'phone-fa-2x', size: const Size(320, 760), dark: false, rtl: true),
  ]) {
    testWidgets('capture ${frame.name}', (tester) async {
      final out = Platform.environment['ANX_SETTINGS_SHOTS'];
      if (out == null) return;
      viewport(tester, frame.size);
      final capture = GlobalKey();
      await tester.pumpWidget(
        preview(
          locale: Locale(frame.rtl ? 'fa' : 'en'),
          scale: frame.rtl ? 2 : 1,
          highContrast: frame.rtl,
          initiallyDark: frame.dark,
          capture: capture,
        ),
      );
      if (frame.dark) {
        await tester.tap(find.widgetWithText(ListTile, 'Reading'));
        await tester.pumpAndSettle();
      }
      await tester.runAsync(() async {
        final boundary =
            capture.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File(
          '$out/${frame.name}.png',
        ).writeAsBytes(bytes.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    });
  }
}
