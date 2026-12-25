import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/main.dart';
import 'package:anx_reader_ui/widgets/lens.dart' show LensTouch;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Finder button(String label) =>
    find.byWidgetPredicate((w) => w is AnxPress && w.label == label);

Future<void> tap(WidgetTester t, String label) async {
  final target = button(label).first;
  if (target.hitTestable().evaluate().isEmpty) await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> gallery(
  WidgetTester t,
  Display? mode, {
  double width = 390,
  double height = 844,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, height);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(PreviewApp(initialMode: mode));
  await t.pumpAndSettle();
  await tap(t, '交互');
}

void main() {
  for (final mode in Display.values) {
    testWidgets(
      'cover swipe, queue drag and callout stay interactive in ${mode.name}',
      (t) async {
        await gallery(t, mode, width: 320);
        final covers = find.byType(AnxCarousel);
        int book() => t.widget<AnxCarousel>(covers).index;
        expect(book(), 1);
        await t.timedDrag(
          covers,
          const Offset(-91, 0),
          const Duration(milliseconds: 450),
        );
        await t.pumpAndSettle();
        expect(book(), 2);
        await tap(t, '上一本');
        expect(book(), 1);
        final handle = find.byKey(const ValueKey(('handle', 1)));
        final queue = find.byType(AnxReorderList<int>);
        List<int> order() => t.widget<AnxReorderList<int>>(queue).items;
        final initial = t.getCenter(handle);
        final drag = await t.startGesture(initial);
        await drag.moveBy(const Offset(0, 94));
        await t.pump();
        expect(order(), [1, 2, 3]);
        expect(t.getCenter(handle).dy, greaterThan(initial.dy + 75));
        await drag.up();
        await t.pumpAndSettle();
        expect(order(), [2, 3, 1]);
        final cancel = await t.startGesture(t.getCenter(handle));
        await cancel.moveBy(const Offset(0, -105));
        await t.pump();
        await cancel.cancel();
        await t.pumpAndSettle();
        expect(order(), [2, 3, 1]);
        await t.drag(handle, const Offset(0, -103));
        await t.pumpAndSettle();
        expect(order(), [1, 2, 3]);
        final chart = find.byType(AnxBarChart);
        await t.ensureVisible(chart);
        await t.pumpAndSettle();
        final rect = t.getRect(chart);
        final finger = await t.startGesture(rect.center);
        for (final right in [true, false]) {
          await finger.moveTo(right ? rect.centerRight : rect.centerLeft);
          await t.pumpAndSettle();
          final bubble = t.getRect(find.byKey(const ValueKey('chart-callout')));
          expect(bubble.left, greaterThanOrEqualTo(rect.left - .01));
          expect(bubble.right, lessThanOrEqualTo(rect.right + .01));
          expect(t.widget<AnxBarChart>(chart).selected, right ? 6 : 0);
        }
        await finger.up();
        await t.pumpAndSettle();
        if (mode == Display.ink) {
          expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
          expect(find.byType(AnimatedSwitcher), findsNothing);
          expect(t.binding.transientCallbackCount, 0);
        }
      },
    );
  }

  testWidgets(
    'reversing a cover selection mid-flight keeps the title and page in sync',
    (t) async {
      await gallery(t, Display.soft);
      await t.tap(button('下一本'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 12));
      await t.tap(button('上一本'));
      await t.pumpAndSettle();
      final pager = t.widget<PageView>(find.byType(PageView));
      expect(pager.controller!.page, closeTo(1, .001));
      expect(t.widget<AnxCarousel>(find.byType(AnxCarousel)).index, 1);
      await t.tap(button('下一本'));
      await t.pump();
      await t.tap(button('动效'));
      await t.pumpAndSettle();
      expect(pager.controller!.page, closeTo(2, .001));
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'gallery selection and reset are shared across the three samples',
    (t) async {
      await gallery(t, null, width: 1140);
      final covers = find.byType(AnxCarousel);
      expect(covers, findsNWidgets(3));
      await tap(t, '下一本');
      for (final c in t.widgetList<AnxCarousel>(covers)) {
        expect(c.index, 2);
      }
      await tap(t, '重置');
      for (final p in t.widgetList<PageView>(find.byType(PageView))) {
        expect(p.controller!.page, closeTo(1, .001));
      }
    },
  );

  testWidgets(
    'menu flips above a low anchor and closes on escape, outside tap and back',
    (t) async {
      await gallery(t, Display.soft, height: 740);
      await tap(t, '上次阅读时间');
      expect(
        t.getBottomLeft(button('升序')).dy,
        lessThan(t.getTopLeft(button('上次阅读时间').first).dy),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(button('升序'), findsNothing);
      await tap(t, '上次阅读时间');
      await t.tapAt(const Offset(10, 23));
      await t.pumpAndSettle();
      expect(button('升序'), findsNothing);
      await tap(t, '上次阅读时间');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(button('升序'), findsNothing);
      expect(button('交互'), findsOneWidget);
    },
  );

  testWidgets(
    'single-frame taps release smoothly, and motion-off cancels a running press',
    (t) async {
      Widget app(bool motion) => MaterialApp(
        home: AnxTheme(
          display: Display.soft,
          motion: motion,
          child: Center(
            child: AnxButton(label: 'Press', onTap: () {}),
          ),
        ),
      );
      await t.pumpWidget(app(true));
      await t.tap(button('Press'));
      await t.pump();
      expect(
        t.widget<LensTouch>(find.byType(LensTouch)).pressure,
        greaterThan(.4),
      );
      await t.pumpWidget(app(false));
      expect(t.widget<LensTouch>(find.byType(LensTouch)).pressure, 0);
      await t.pumpAndSettle();
      expect(t.binding.transientCallbackCount, 0);
    },
  );
}
