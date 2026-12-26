import 'package:anx_reader_ui/advanced_samples.dart';
import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/l10n/generated/strings.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Finder action(String label) =>
    find.byWidgetPredicate((w) => w is AnxPress && w.label == label);

Future<void> open(
  WidgetTester t, {
  double width = 390,
  bool reduced = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 844);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: Strings.localizationsDelegates,
      supportedLocales: Strings.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData.fromView(
          t.view,
        ).copyWith(disableAnimations: reduced),
        child: const AdvancedSamples(),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder finder) async {
  await Scrollable.ensureVisible(t.element(finder), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

Future<void> dragItem(WidgetTester t, Finder from, Finder to) async {
  final pointer = await t.startGesture(t.getCenter(from));
  await t.pump(kLongPressTimeout + const Duration(milliseconds: 100));
  await pointer.moveTo(t.getCenter(to));
  await t.pump();
  await pointer.up();
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Status retry, motion override, disclosure and notification dismissal',
    (t) async {
      await open(t, reduced: true);
      await tap(t, action('Loading'));
      expect(find.byType(AnxSkeleton), findsOneWidget);
      expect(t.binding.transientCallbackCount, 0);
      await tap(t, action('Error'));
      await tap(t, action('Retry'));
      expect(find.byType(AnxSkeleton), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(find.byType(AnxSkeleton), findsNothing);
      await tap(t, action('What gets synced?'));
      expect(
        find.text('Bookmarks, notes and reading positions'),
        findsOneWidget,
      );
      await tap(t, action('Run demo'));
      await t.pump(const Duration(seconds: 4));
      expect(find.text('All changes synced'), findsOneWidget);
      await tap(t, action('Close'));
      expect(find.byType(AnxBanner), findsNothing);
      await tap(t, action('Show notice'));
      expect(find.byType(AnxBanner), findsOneWidget);
    },
  );

  testWidgets('Long press, context click, nested menu and swipe shortcuts', (
    t,
  ) async {
    await open(t);
    await tap(t, action('Actions'));
    final row = find.byKey(const ValueKey('swipe-0'));
    await t.longPress(row);
    await t.pumpAndSettle();
    await tap(t, action('Move to'));
    await tap(t, action('Archive'));
    expect(find.text('Archive'), findsOneWidget);
    await t.tap(
      row,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await t.pumpAndSettle();
    expect(action('Save book'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(action('Save book'), findsNothing);
    await t.drag(row, const Offset(-142, 0));
    await t.pumpAndSettle();
    await tap(t, action('Save book'));
    await t.tap(row);
    await t.pumpAndSettle();
    expect(action('Remove from saved'), findsOneWidget);
    await tap(t, action('Remove'));
    expect(row, findsNothing);
    await tap(t, action('Undo').first);
    expect(row, findsOneWidget);
  });

  testWidgets(
    'Search selection survives filtering, dates cross months and sort endpoints',
    (t) async {
      await open(t);
      await tap(t, action('Pickers'));
      final select = find.byType(AnxMultiSelect<int>);
      await tap(t, select);
      await t.enterText(find.byType(EditableText), 'travel');
      await t.pumpAndSettle();
      await tap(t, action('Travel'));
      expect(t.widget<AnxMultiSelect<int>>(select).selected, {0, 1, 3});
      await t.enterText(find.byType(EditableText), 'unknown');
      await t.pumpAndSettle();
      expect(find.text('No matches'), findsOneWidget);
      await tap(t, action('Done'));
      await tap(t, action('Increase Hours'));
      expect(
        t.widget<AnxTimePicker>(find.byType(AnxTimePicker)).value.hour,
        22,
      );
      final calendar = find.byType(AnxCalendar);
      final month = t.widget<AnxCalendar>(calendar).value;
      Finder date(int n) =>
          find.descendant(of: calendar, matching: find.text('$n'));
      await tap(t, date(5));
      await tap(t, action('Previous period'));
      await tap(t, date(22));
      final range = t
          .widget<AnxDateRangePicker>(find.byType(AnxDateRangePicker))
          .value;
      expect(range.start, DateTime(month.year, month.month - 1, 22));
      expect(range.end, DateTime(month.year, month.month, 5));
    },
  );

  testWidgets('Split pane follows pointer, cards resize, remove and restore', (
    t,
  ) async {
    await open(t);
    await tap(t, action('Layout'));
    final split = find.byType(AnxSplitView);
    final handle = find.descendant(
      of: split,
      matching: find.byWidgetPredicate(
        (w) => w is MouseRegion && w.cursor == SystemMouseCursors.resizeColumn,
      ),
    );
    await t.drag(handle, const Offset(70, 0));
    await t.pumpAndSettle();
    expect(t.widget<AnxSplitView>(split).fraction, greaterThan(.5));
    final grid = find.byType(AnxReorderGrid<int>);
    final card = find.descendant(
      of: grid,
      matching: find.byKey(const ValueKey(0)),
    );
    final width = t.getSize(card).width;
    await tap(t, action('Change width').first);
    expect(t.getSize(card).width, lessThan(width));
    await tap(t, action('Remove').first);
    expect(card, findsNothing);
    await tap(t, action('Add card'));
    await tap(t, action('Today'));
    expect(card, findsOneWidget);
  });

  testWidgets(
    'Drag to reorder, move across folders and undo without touching storage',
    (t) async {
      await open(t);
      await tap(t, action('Shelf'));
      final grid = find.byType(AnxReorderGrid<int>);
      List<int> items() => t.widget<AnxReorderGrid<int>>(grid).items;
      await dragItem(t, action('Tidal Letters'), action('Plant Time'));
      expect(items().take(2), [1, 0]);
      await dragItem(t, action('Tidal Letters'), action('Later · 2'));
      expect(items(), isNot(contains(0)));
      await tap(t, action('Undo'));
      expect(items().take(2), [1, 0]);
    },
  );

  testWidgets('Narrow screen supports each preview, static ink and reset', (
    t,
  ) async {
    await open(t, width: 320);
    for (final mode in ['Liquid', 'Soft', 'E-Ink']) {
      await tap(t, action(mode));
      for (final tab in ['Actions', 'Pickers', 'Layout', 'Shelf', 'Status']) {
        await tap(t, action(tab));
        expect(t.takeException(), isNull);
      }
    }
    await tap(t, action('Loading'));
    expect(t.binding.transientCallbackCount, 0);
    await tap(t, action('Reset'));
    expect(find.byType(AnxSkeleton), findsNothing);
  });

  testWidgets(
    'Stopping motion cancels a running skeleton, tooltips still work',
    (t) async {
      await open(t);
      await t.tap(action('Loading'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(t.binding.transientCallbackCount, greaterThan(0));
      await t.tap(action('Motion'));
      await t.pumpAndSettle();
      expect(t.binding.transientCallbackCount, 0);
      await t.longPress(action('Reset'));
      await t.pumpAndSettle();
      expect(find.text('Reset'), findsOneWidget);
      await t.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'Reader input survives reopening and AI only shows a local sample',
    (t) async {
      await open(t, width: 320);
      await tap(t, action('Actions'));
      await tap(t, action('Reading tools'));
      await tap(t, action('Expand sheet'));
      await t.enterText(find.byType(EditableText), 'Local note');
      await tap(t, action('Done'));
      await tap(t, action('Reading tools'));
      expect(find.text('Local note'), findsOneWidget);
      await tap(t, action('Close'));
      await tap(t, action('AI assistant'));
      await tap(t, action('Expand sheet'));
      await t.enterText(find.byType(EditableText), 'What does this mean?');
      await t.pumpAndSettle();
      await tap(t, action('Send'));
      expect(find.textContaining('Sample reply'), findsOneWidget);
      await tap(t, action('Close'));
      await tap(t, action('Reset'));
      await tap(t, action('Reading tools'));
      expect(find.text('Local note'), findsNothing);
    },
  );
}
