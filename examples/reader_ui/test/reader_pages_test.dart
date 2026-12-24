import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/l10n/generated/strings.dart';
import 'package:anx_reader_ui/pages/design.dart';
import 'package:anx_reader_ui/pages/shelf.dart';
import 'package:anx_reader_ui/reader_pages.dart';
import 'package:anx_reader_ui/widgets/theme.dart' show readableAccent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Finder named(String name) =>
    find.byWidgetPredicate((w) => w is AnxPress && w.label == name);
Future<void> press(WidgetTester t, String name) async {
  final finder = named(name).last;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

Future<void> tab(WidgetTester t, String name) async {
  await t.tap(find.byKey(ValueKey('tab-$name')));
  await t.pumpAndSettle();
}

PreviewData data(WidgetTester t) =>
    t.widget<PageScope>(find.byType(PageScope)).notifier!;
AnxTheme theme(WidgetTester t) =>
    t.widget<AnxTheme>(find.byType(AnxTheme).first);

Future<void> demo(
  WidgetTester t, {
  double width = 390,
  double scale = 1,
  bool ink = false,
  bool rtl = false,
  bool reduced = false,
  ReaderPage initial = ReaderPage.shelf,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 800);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(
    MaterialApp(
      localizationsDelegates: Strings.localizationsDelegates,
      supportedLocales: Strings.supportedLocales,
      locale: const Locale('en'),
      home: ReaderPagesPreview(ink: ink, initialPage: initial),
      builder: (context, child) => Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduced,
          ),
          child: child!,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(
    () => (FontLoader(
      'AnxSans',
    )..addFont(rootBundle.load('assets/Sans.ttf'))).load(),
  );

  test('custom accents retain text contrast at both brightness extremes', () {
    for (final seed in [
      Colors.white,
      Colors.black,
      Colors.yellow,
      Colors.blue,
      Colors.red,
    ]) {
      expect(
        readableAccent(seed, false).computeLuminance(),
        lessThanOrEqualTo(.145),
      );
      expect(
        readableAccent(seed, true).computeLuminance(),
        greaterThanOrEqualTo(.36),
      );
    }
  });

  testWidgets(
    'shelf search, layout, bookmark and detail edits stay in the mock',
    (t) async {
      await demo(t);
      expect(find.byType(BookTile), findsNWidgets(9));
      await press(t, 'List');
      expect(data(t).grid, isFalse);
      await press(t, 'Search');
      await t.enterText(find.byType(EditableText), 'Tidal');
      await t.pumpAndSettle();
      expect(find.byType(BookTile), findsOneWidget);
      await press(t, 'Tidal Letters · 64%');
      await press(t, 'Save book');
      expect(data(t).saved, contains(0));
      await press(t, 'Close');
      await press(t, 'Close search');
      await press(t, 'Saved');
      expect(find.byType(BookTile), findsNWidgets(4));
      await press(t, 'Continue reading');
      final slider = find.byType(AnxSlider).last;
      await t.tapAt(t.getTopLeft(slider) + const Offset(20, 22));
      await t.pumpAndSettle();
      await press(t, 'Done');
      expect(data(t).readings.first, lessThan(10));
      await t.pumpWidget(const SizedBox.shrink());
      await demo(t);
      expect(data(t).readings.first, 64);
      expect(data(t).saved, isNot(contains(0)));
      expect(data(t).grid, isTrue);
    },
  );

  testWidgets('custom theme and corners update all destinations, then reset', (
    t,
  ) async {
    await demo(t);
    await press(t, 'Page style');
    await press(t, 'Iris');
    expect(data(t).seed, const Color(0xff7453b3));
    const input = ValueKey('theme-hex');
    await t.enterText(find.byKey(input), '#badinput');
    await press(t, 'Apply color');
    expect(find.text('6 hex digits'), findsOneWidget);
    await t.enterText(find.byKey(input), '#ab0245');
    await press(t, 'Apply color');
    expect(data(t).seed, const Color(0xffab0245));
    final slider = find.byType(AnxSlider).last;
    await t.tapAt(t.getTopLeft(slider) + const Offset(4, 22));
    await t.pumpAndSettle();
    expect(data(t).radius, 0);
    await press(t, 'Compact');
    expect(data(t).margin, 14);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(AnxSnapSheet), findsNothing);
    for (final name in ['statistics', 'settings', 'shelf']) {
      await tab(t, name);
      expect(theme(t).accent, const Color(0xffab0245));
      expect(theme(t).corners(32), BorderRadius.zero);
    }
    await press(t, 'Page style');
    await press(t, 'Reset appearance');
    expect(data(t).radius, 20);
    expect(data(t).density, 1);
    expect(data(t).seed, data(t).original);
  });

  testWidgets('statistics change period, focus and details', (t) async {
    await demo(t, initial: ReaderPage.statistics);
    await press(t, 'Mon · 24 min');
    expect(find.text('Mon · 24 min'), findsOneWidget);
    await press(t, 'Month');
    expect(find.text('27 / 30'), findsOneWidget);
    await press(t, 'Year');
    expect(find.text('268 / 365'), findsOneWidget);
    await press(t, 'Show all');
    await press(t, 'Roaming');
    expect(find.byType(BookDetails), findsOneWidget);
    await press(t, 'Close');
    await press(t, 'Show less');
    expect(named('Roaming'), findsNothing);
  });

  testWidgets('mock toggles do not survive closing the route', (t) async {
    await demo(t, initial: ReaderPage.settings);
    await press(t, 'WebDAV sync');
    await press(t, 'Motion');
    expect(theme(t).motion, isFalse);
    expect(data(t).sync, isTrue);
    await press(t, 'Show authors');
    await tab(t, 'shelf');
    expect(data(t).authors, isFalse);
    await t.pumpWidget(const SizedBox.shrink());
    await demo(t);
    expect(data(t).sync, isFalse);
    expect(data(t).authors, isTrue);
  });

  testWidgets('closing an ink preview without a transition needs no ticker', (
    t,
  ) async {
    await demo(t, ink: true);
    expect(theme(t).motion, isFalse);
    await t.pumpWidget(const SizedBox.shrink());
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 1080.0]) {
    testWidgets('adaptive pages, reduced motion and ink at $width', (t) async {
      await demo(
        t,
        width: width,
        scale: width == 320 ? 1.8 : 1.2,
        rtl: width == 320,
        reduced: true,
      );
      expect(theme(t).motion, isFalse);
      await tab(t, 'statistics');
      await press(t, 'Year');
      await tab(t, 'settings');
      await press(t, 'E-Ink');
      expect(theme(t).ink, isTrue);
      expect(theme(t).accent, Colors.black);
      await press(t, 'Appearance');
      expect(find.byKey(const ValueKey('theme-hex')), findsNothing);
      await press(t, 'Light');
      expect(theme(t).ink, isFalse);
      await press(t, 'Dark');
      expect(theme(t).dark, isTrue);
      await press(t, 'Close');
      await tab(t, 'shelf');
      expect(t.takeException(), isNull);
    });
  }
}
