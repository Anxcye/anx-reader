import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/home_layouts.dart';
import 'package:anx_reader_ui/l10n/generated/strings.dart';
import 'package:anx_reader_ui/pages/design.dart';
import 'package:anx_reader_ui/pages/shelf.dart';
import 'package:anx_reader_ui/reader_pages.dart';
import 'package:anx_reader_ui/widgets/liquid.dart';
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
  bool compareStyles = false,
  bool highMaterial = true,
  int initialRadius = 20,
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
      home: ReaderPagesPreview(
        ink: ink,
        initialPage: initial,
        highMaterial: highMaterial,
        initialRadius: initialRadius,
        compareStyles: compareStyles,
      ),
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

  testWidgets(
    'advanced preview floats above the shelf and keeps both edges on screen',
    (t) async {
      await demo(t, width: 320, initialRadius: 32);
      final nav = find.byType(AnxNavigation);
      final lens = find.byWidgetPredicate(
        (w) => w is LiquidLens && w.kind == LensKind.tab,
      );
      expect(theme(t).liquid, isTrue);
      expect(theme(t).cornerRadius, 32);
      expect(t.getSize(nav).width, 300);
      expect(
        t.getRect(find.byType(BookshelfGrid)).overlaps(t.getRect(nav)),
        isTrue,
      );
      final finger = await t.startGesture(
        t.getCenter(find.byKey(const ValueKey('tab-shelf'))),
      );
      await t.pumpAndSettle();
      expect(t.getRect(lens).left, greaterThan(0));
      for (final direction in [1, -1]) {
        await finger.moveBy(Offset(direction * 400, 0));
        await t.pumpAndSettle();
        final rect = t.getRect(lens);
        expect(rect.left, greaterThan(0));
        expect(rect.right, lessThan(320));
        expect(t.widget<AnxNavigation>(nav).current, 0);
      }
      await finger.cancel();
      await t.pumpAndSettle();
      await tab(t, 'settings');
      expect(t.widget<AnxNavigation>(nav).current, 2);
      await press(t, 'Page style');
      await press(t, 'Reset appearance');
      expect(data(t).radius, 32);
    },
  );

  testWidgets('standard and ink previews keep the bar below the shelf', (
    t,
  ) async {
    for (final ink in [false, true]) {
      await demo(t, width: 320, ink: ink, highMaterial: ink);
      expect(theme(t).display, ink ? Display.ink : Display.soft);
      expect(
        t
            .getRect(find.byType(BookshelfGrid))
            .overlaps(t.getRect(find.byType(AnxNavigation))),
        isFalse,
      );
      expect(find.byType(LiquidSelector), findsOneWidget);
      expect(
        t.widget<LiquidSelector>(find.byType(LiquidSelector)).programs,
        isNull,
      );
      expect(find.byType(LiquidLens), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'Style comparison keeps filters, book edits and preferences in one session',
    (t) async {
      await demo(t, compareStyles: true);
      expect(theme(t).paper, isTrue);
      await press(t, 'Not started');
      await press(t, 'Bare');
      expect(t.widget<AnxPress>(named('Not started')).selected, isTrue);
      await press(t, 'Not started');
      await press(t, 'Search');
      await t.enterText(find.byType(EditableText), 'Tidal');
      await press(t, 'Lumen');
      expect(find.text('Tidal'), findsOneWidget);
      await press(t, 'Close search');
      await tab(t, 'controls');
      await press(t, 'Save book');
      await press(t, 'Show authors');
      await press(t, 'Motion');
      await press(t, 'Folio');
      expect(theme(t).motion, isFalse);
      expect(data(t).saved, contains(0));
      expect(data(t).authors, isFalse);
      await tab(t, 'settings');
      await press(t, 'Page style');
      await press(t, 'Iris');
      await press(t, 'Close');
      await press(t, 'Lumen');
      expect(data(t).seed, const Color(0xff7453b3));
      await tab(t, 'shelf');
      expect(find.text('Continue reading'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Comparison fits compact, wide, reduced motion and ink layouts', (
    t,
  ) async {
    for (final width in [320.0, 860.0]) {
      await demo(
        t,
        width: width,
        compareStyles: true,
        ink: width > 600,
        scale: 1.5,
        rtl: width > 600,
        reduced: true,
      );
      for (final style in ['Folio', 'Bare', 'Lumen']) {
        await press(t, style);
        for (final page in ['settings', 'controls', 'statistics', 'shelf']) {
          await tab(t, page);
          expect(theme(t).motion, isFalse);
          expect(t.takeException(), isNull);
        }
      }
      await t.pumpWidget(const SizedBox.shrink());
    }
  });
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
      expect(find.byType(BookshelfGrid), findsOneWidget);
      expect(find.byType(BookshelfFilterBar), findsOneWidget);
      expect(data(t).library, hasLength(9));
      await press(t, 'Not started');
      expect(find.byType(BookTile), findsNWidgets(2));
      await press(t, 'Not started');
      await press(t, 'Search');
      await t.enterText(find.byType(EditableText), 'Tidal');
      await t.pumpAndSettle();
      expect(find.byType(BookTile), findsOneWidget);
      await press(t, 'Tidal Letters · 64%');
      await press(t, 'Save book');
      expect(data(t).saved, contains(0));
      await press(t, 'Close');
      await press(t, 'Close search');
      await press(t, 'Filter by tag');
      await press(t, 'Fiction');
      await press(t, 'Done');
      expect(find.byType(BookTile), findsNWidgets(3));
      await press(t, 'Tidal Letters · 64%');
      final slider = find.byType(AnxSlider).last;
      await t.tapAt(t.getTopLeft(slider) + const Offset(20, 22));
      await t.pumpAndSettle();
      await press(t, 'Done');
      expect(data(t).readings.first, lessThan(10));
      await press(t, 'Undo');
      expect(data(t).readings.first, 64);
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

  testWidgets('search keyboard navigation and sample imports are local', (
    t,
  ) async {
    await demo(t);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyK);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(find.byType(EditableText), findsOneWidget);
    expect(
      t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(t.widget<BookDetails>(find.byType(BookDetails)).index, 1);
    await press(t, 'Close');
    await press(t, 'Close search');
    await press(t, 'Import sample');
    expect(find.text('A Letter from Winter'), findsWidgets);
    await press(t, 'Import book');
    expect(data(t).library, contains(9));
    await press(t, 'Undo');
    expect(data(t).library, isNot(contains(9)));
    await press(t, 'Sort');
    await press(t, 'Progress');
    await press(t, 'Ascending');
    expect(find.text('Done'), findsNothing);
    await t.tapAt(const Offset(2, 2));
    await t.pumpAndSettle();
    expect(t.widget<BookTile>(find.byType(BookTile).first).index, 5);
    await tab(t, 'statistics');
    await tab(t, 'shelf');
    await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyK);
    await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await t.pumpAndSettle();
    expect(find.byType(EditableText), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
  });

  testWidgets('statistics keep the dashboard, period, heatmap and records', (
    t,
  ) async {
    await demo(t, initial: ReaderPage.statistics);
    expect(find.byType(StatisticsBody), findsOneWidget);
    expect(find.text('Active days'), findsOneWidget);
    await t.drag(find.byType(StatisticsBody), const Offset(0, -510));
    await t.pumpAndSettle();
    await press(t, 'Mon · 24 min');
    expect(find.text('Mon · 24 min'), findsOneWidget);
    expect(find.text('2025-11-24'), findsOneWidget);
    await press(t, 'month');
    expect(find.text('2025-11'), findsWidgets);
    await press(t, 'Previous period');
    expect(find.text('2025-10'), findsWidgets);
    await press(t, 'year');
    expect(find.text('2025'), findsWidgets);
    await press(t, 'All');
    expect(find.text('All time'), findsOneWidget);
    await press(t, '2025-11-30');
    expect(find.text('2025-11-30'), findsOneWidget);
    await press(t, 'Plant Time');
    expect(find.byType(BookDetails), findsOneWidget);
    await press(t, 'Close');
    final record = named('Plant Time').last;
    await t.ensureVisible(record);
    await t.drag(record, const Offset(-320, 0));
    await t.pumpAndSettle();
    expect(named('Undo'), findsOneWidget);
    await press(t, 'Undo');
    expect(named('Plant Time').hitTestable(), findsOneWidget);
  });

  testWidgets('mock toggles do not survive closing the route', (t) async {
    await demo(t, initial: ReaderPage.settings);
    expect(find.byType(SettingsBody), findsOneWidget);
    expect(find.text('Anx'), findsOneWidget);
    await press(t, 'WebDAV sync');
    await press(t, 'More Settings');
    await press(t, 'Motion');
    expect(theme(t).motion, isFalse);
    expect(data(t).sync, isTrue);
    await press(t, 'Show authors');
    await press(t, 'List');
    expect(data(t).grid, isFalse);
    await press(t, 'Close');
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
      await t.dragUntilVisible(
        named('year'),
        find
            .descendant(
              of: find.byType(StatisticsBody),
              matching: find.byType(Scrollable),
            )
            .first,
        const Offset(0, -250),
      );
      await t.pumpAndSettle();
      await press(t, 'year');
      await tab(t, 'settings');
      await press(t, 'Page style');
      await press(t, 'E-Ink');
      expect(theme(t).ink, isTrue);
      expect(theme(t).accent, Colors.black);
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
