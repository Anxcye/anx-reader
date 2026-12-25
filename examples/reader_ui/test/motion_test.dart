import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/l10n/generated/strings.dart';
import 'package:anx_reader_ui/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder action(String label) =>
    find.byWidgetPredicate((w) => w is AnxPress && w.label == label);

Future<void> gallery(WidgetTester t, Display mode) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(390, 844);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(PreviewApp(initialMode: mode));
  await t.pumpAndSettle();
  await t.tap(action('容器与弹层'));
  await t.pumpAndSettle();
}

Widget scope(Widget child, {bool motion = true, Display mode = Display.soft}) =>
    MaterialApp(
      localizationsDelegates: Strings.localizationsDelegates,
      supportedLocales: Strings.supportedLocales,
      home: AnxTheme(
        display: mode,
        motion: motion,
        child: Center(child: child),
      ),
    );

void main() {
  testWidgets('a stack keeps three messages, expands, undoes and swipes', (
    t,
  ) async {
    await gallery(t, Display.soft);
    for (var i = 0; i < 4; i++) {
      await t.tap(action('叠放消息'));
      await t.pump(const Duration(milliseconds: 95));
    }
    await t.pumpAndSettle();
    final cards = find.byType(Dismissible);
    expect(cards, findsNWidgets(3));
    expect(action('撤销').hitTestable(), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    final front = find.textContaining('灯塔');
    final old = find.textContaining('港口');
    final stacked = t.getCenter(front).dy - t.getCenter(old).dy;
    await t.tap(front);
    await t.pumpAndSettle();
    expect(action('撤销').hitTestable(), findsNWidgets(3));
    expect(
      t.getCenter(front).dy - t.getCenter(old).dy,
      greaterThan(stacked + 70),
    );
    await t.pump(const Duration(seconds: 7));
    expect(cards, findsNWidgets(3));
    await t.tap(action('撤销').at(1));
    await t.pumpAndSettle();
    expect(find.textContaining('盐与雾'), findsNothing);
    expect(find.text('3'), findsOneWidget);
    await t.drag(old, const Offset(230, 0));
    await t.pumpAndSettle();
    expect(cards, findsOneWidget);
    expect(front, findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(cards, findsNothing);
  });

  testWidgets(
    'messages follow the vertical drag and settle without disabling swipe',
    (t) async {
      await gallery(t, Display.soft);
      for (var i = 0; i < 3; i++) {
        await t.tap(action('叠放消息'));
        await t.pumpAndSettle();
      }
      final oldest = find.textContaining('风起');
      final first = find.textContaining('盐与雾');
      final y = t.getCenter(oldest).dy;
      final finger = await t.startGesture(t.getCenter(first));
      await finger.moveBy(const Offset(0, -48));
      await t.pump();
      expect(y - t.getCenter(oldest).dy, inInclusiveRange(35, 60));
      await finger.moveBy(const Offset(0, -60));
      await finger.up();
      await t.pumpAndSettle();
      expect(action('撤销').hitTestable(), findsNWidgets(3));
      await t.drag(oldest, const Offset(0, 125));
      await t.pumpAndSettle();
      expect(action('撤销').hitTestable(), findsOneWidget);
      await t.drag(first, const Offset(-240, 0));
      await t.pumpAndSettle();
      expect(first, findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('ink and motion-off remove notification animations immediately', (
    t,
  ) async {
    await gallery(t, Display.soft);
    await t.tap(action('叠放消息'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    await t.tap(action('动效'));
    await t.pumpAndSettle();
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    await t.tap(action('关闭消息'));
    await t.pump();
    expect(find.byType(Dismissible), findsNothing);
    await t.tap(action('E-Ink'));
    await t.pumpAndSettle();
    await t.tap(action('叠放消息'));
    await t.pump();
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    expect(find.byType(Dismissible), findsOneWidget);
    await t.tap(action('重置'));
    await t.pump();
    expect(find.byType(Dismissible), findsNothing);
  });

  testWidgets('number carry can be interrupted, reversed and stopped', (
    t,
  ) async {
    Widget counter(int n, {bool motion = true}) => scope(
      AnxNumber(n, style: const TextStyle(fontSize: 24)),
      motion: motion,
    );
    await t.pumpWidget(counter(99));
    expect(find.text('99'), findsOneWidget);
    await t.pumpWidget(counter(100));
    await t.pump(const Duration(milliseconds: 93));
    final wheels = find.descendant(
      of: find.byType(AnxNumber),
      matching: find.byType(FractionalTranslation),
    );
    expect(wheels, findsNWidgets(6));
    await t.pumpWidget(counter(98));
    await t.pump(const Duration(milliseconds: 35));
    await t.pumpWidget(counter(105));
    await t.pumpAndSettle();
    expect(find.text('105'), findsOneWidget);
    await t.pumpWidget(counter(9));
    await t.pump(const Duration(milliseconds: 53));
    await t.pumpWidget(counter(9, motion: false));
    expect(wheels, findsNothing);
    expect(find.text('9'), findsOneWidget);
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('switch drag follows the thumb and commits only at release', (
    t,
  ) async {
    final changes = <bool>[];
    await t.pumpWidget(
      scope(
        AnxSwitch(
          label: 'test',
          compact: true,
          value: false,
          onChanged: changes.add,
        ),
      ),
    );
    final track = action('test');
    final thumb = find.descendant(
      of: track,
      matching: find.byWidgetPredicate(
        (w) => w is SizedBox && w.height == 24.4,
      ),
    );
    final before = t.getCenter(thumb);
    final finger = await t.startGesture(before);
    await finger.moveBy(const Offset(20, 0));
    await t.pump();
    expect(t.getCenter(thumb).dx, greaterThan(before.dx + 9));
    expect(changes, isEmpty);
    await finger.up();
    await t.pumpAndSettle();
    expect(changes, [true]);
  });

  testWidgets('the scrim tracks a partial pull and recovers on snap back', (
    t,
  ) async {
    await gallery(t, Display.soft);
    await t.tap(action('底部面板'));
    await t.pumpAndSettle();
    double opacity() => t
        .widget<ModalBarrier>(
          find.descendant(
            of: find.byType(AnxSheetLayer),
            matching: find.byType(ModalBarrier),
          ),
        )
        .color!
        .a;
    final initial = opacity();
    final grip = find.byKey(const ValueKey('sheetGrip'));
    final finger = await t.startGesture(t.getCenter(grip));
    await finger.moveBy(const Offset(0, 25));
    await t.pump();
    await finger.moveBy(const Offset(0, 96));
    await t.pump();
    expect(opacity(), inExclusiveRange(0.0, initial));
    await t.pump(const Duration(milliseconds: 300));
    await finger.up();
    await t.pumpAndSettle();
    expect(opacity(), closeTo(initial, .001));
    await t.tapAt(const Offset(40, 70));
    await t.pumpAndSettle();
    expect(grip, findsNothing);
  });
}
