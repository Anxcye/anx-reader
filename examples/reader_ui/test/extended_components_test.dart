import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/l10n/generated/strings.dart';
import 'package:anx_reader_ui/preview.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Finder action(String text) =>
    find.byWidgetPredicate((w) => w is AnxPress && w.label == text);
Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> open(
  WidgetTester tester, {
  Display mode = Display.soft,
  double width = 390,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    WidgetsApp(
      color: const Color(0xffffffff),
      locale: const Locale('en'),
      localizationsDelegates: Strings.localizationsDelegates,
      supportedLocales: Strings.supportedLocales,
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      home: PreviewPage(initialMode: mode),
    ),
  );
  await tester.pumpAndSettle();
  await tap(tester, action('More'));
}

void main() {
  for (final mode in Display.values) {
    testWidgets('Continuous progress commits once on release in ${mode.name}', (
      t,
    ) async {
      await open(t, mode: mode, width: 320);
      final slider = find.byType(AnxContinuousSlider);
      final rect = t.getRect(slider);
      final pointer = await t.startGesture(rect.center);
      await pointer.moveBy(const Offset(32, 0));
      await pointer.moveTo(rect.centerLeft + const Offset(65, 0));
      await t.pump();
      expect(t.widget<AnxContinuousSlider>(slider).value, .638);
      await pointer.up();
      await t.pumpAndSettle();
      final end = t.widget<AnxContinuousSlider>(slider).value;
      expect(end, closeTo(47 / (rect.width - 36), .00001));
      final cancelled = await t.startGesture(rect.center);
      await cancelled.moveBy(const Offset(44, 0));
      await t.pump();
      await cancelled.cancel();
      await t.pumpAndSettle();
      expect(t.widget<AnxContinuousSlider>(slider).value, end);
      await t.pump(const Duration(seconds: 3));
    });
  }
  testWidgets(
    'Pinned sheet search handles keyboard insets and returns a chapter',
    (t) async {
      await open(t);
      await tap(t, action('Chapters'));
      final body = find.byKey(const ValueKey('sheetBody'));
      final field = find.descendant(
        of: body,
        matching: find.byType(EditableText),
      );
      await t.enterText(field, 'pola');
      t.view.viewInsets = const FakeViewPadding(bottom: 315);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(t.getBottomLeft(body).dy, lessThanOrEqualTo(844 - 315));
      expect(t.getTopLeft(body).dy, lessThan(70));
      expect(find.byType(AnxChoiceRow), findsOneWidget);
      await tap(t, find.text('Polaris'));
      expect(body, findsNothing);
      expect(find.text('Polaris'), findsOneWidget);
    },
  );
  testWidgets('Form validation, tags, multiple choices, rating, and reset', (
    t,
  ) async {
    await open(t, width: 320);
    final fields = find.byType(EditableText);
    await t.enterText(fields.first, '  ');
    await t.pumpAndSettle();
    expect(find.text('Enter a book title'), findsOneWidget);
    await t.enterText(fields.first, 'Book');
    await tap(t, find.byType(AnxDropdown<int>));
    await tap(t, find.text('Finished'));
    expect(t.widget<AnxDropdown<int>>(find.byType(AnxDropdown<int>)).value, 2);
    await tap(t, action('Print'));
    expect(
      t
          .widget<AnxMultiSegments<int>>(find.byType(AnxMultiSegments<int>))
          .selected,
      {0, 1, 2},
    );
    final tagInput = find.descendant(
      of: find.byType(AnxTagEditor),
      matching: fields,
    );
    await t.enterText(tagInput, '  Water  ');
    await tap(t, action('Add a tag'));
    expect(find.text('Water'), findsOneWidget);
    await t.enterText(tagInput, 'Water');
    await tap(t, action('Add a tag'));
    expect(find.text('This tag already exists'), findsOneWidget);
    await tap(t, action('Remove tag · Water'));
    expect(action('Remove tag · Water'), findsNothing);
    await tap(t, action('Rating 4.5/5'));
    expect(t.widget<AnxRating>(find.byType(AnxRating)).value, 4.5);
    await tap(t, action('Reset'));
    expect(t.widget<AnxRating>(find.byType(AnxRating)).value, 3.5);
  });
  testWidgets('Day selection drives the charts and sample files can be paged', (
    t,
  ) async {
    await open(t, mode: Display.ink, width: 320);
    final calendar = find.byType(AnxCalendar);
    final before = t.widget<AnxCalendar>(calendar).value;
    await tap(t, action('Previous period'));
    await tap(t, find.descendant(of: calendar, matching: find.text('3')));
    expect(
      t.widget<AnxCalendar>(calendar).value,
      DateTime(before.year, before.month - 1, 3),
    );
    expect(find.byType(AnxColorPicker), findsNothing);
    await tap(t, action('Heat map'));
    final days = find.descendant(
      of: find.byType(AnxHeatmap),
      matching: find.byType(AnxPress),
    );
    expect(days.evaluate().length, lessThan(200));
    expect(t.getSize(days.first), const Size.square(26));
    await tap(t, days.first);
    expect(
      t.widget<AnxHeatmap>(find.byType(AnxHeatmap)).value.weekday,
      DateTime.monday,
    );
    await tap(t, action('Edit cards'));
    expect(find.byType(AnxReorderList<int>), findsOneWidget);
    await tap(t, action('Try sample files'));
    await tap(t, action('Next page'));
    expect(t.widget<AnxCarousel>(find.byType(AnxCarousel)).index, 1);
    await tap(t, action('Preview loading'));
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    expect(t.binding.hasScheduledFrame, isFalse);
  });
  testWidgets('Long queues build lazily and hold-to-group keeps both entries', (
    t,
  ) async {
    await open(t);
    final list = find.byType(AnxSortableList<List<int>>);
    await t.ensureVisible(list);
    await t.pumpAndSettle();
    final first = find.text('1   Tidal Letters');
    final second = find.text('2   Plant Time');
    expect(find.text('80   Island Notes'), findsNothing);
    final pointer = await t.startGesture(t.getCenter(first));
    await t.pump(const Duration(milliseconds: 600));
    await pointer.moveTo(t.getCenter(second));
    await t.pump();
    await pointer.up();
    await t.pumpAndSettle();
    expect(find.text('Folder · 2'), findsOneWidget);
    expect(t.widget<AnxSortableList<List<int>>>(list).items.length, 79);
  });

  testWidgets('Dragging a handle reorders without grouping', (t) async {
    await open(t);
    final list = find.byType(AnxSortableList<List<int>>);
    await t.ensureVisible(list);
    await t.pumpAndSettle();
    final handle = find
        .descendant(
          of: list,
          matching: find.byType(ReorderableDragStartListener),
        )
        .first;
    final pointer = await t.startGesture(t.getCenter(handle));
    await t.pump();
    await pointer.moveBy(const Offset(0, 24));
    await t.pump();
    await pointer.moveBy(const Offset(0, 77));
    await t.pumpAndSettle();
    await pointer.up();
    await t.pumpAndSettle();
    final items = t.widget<AnxSortableList<List<int>>>(list).items;
    expect(items.first, [1]);
    expect(items[1], [0]);
    expect(items.length, 80);
  });

  testWidgets('File picker recovers on retry and ignores a cancelled choice', (
    t,
  ) async {
    var attempt = 0;
    final selections = <List<String>>[];
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: AnxTheme(
          display: Display.soft,
          motion: false,
          child: Center(
            child: AnxFileField(
              label: 'Pick',
              errorLabel: 'Try again',
              onChanged: selections.add,
              onPick: () async {
                attempt++;
                if (attempt == 1) throw StateError('Picker unavailable');
                if (attempt == 2) return [];
                return ['Book.EPUB'];
              },
            ),
          ),
        ),
      ),
    );
    await tap(t, action('Pick'));
    expect(find.text('Try again'), findsOneWidget);
    await tap(t, action('Pick'));
    expect(find.text('Try again'), findsNothing);
    expect(selections, isEmpty);
    await tap(t, action('Pick'));
    expect(selections.single, ['Book.EPUB']);
  });
}
