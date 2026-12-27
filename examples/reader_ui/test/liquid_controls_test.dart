import 'dart:ui' as ui;

import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/widgets/liquid.dart';
import 'package:anx_reader_ui/widgets/tab_lens.dart';
import 'package:anx_reader_ui/src/third_party/liquid_glass_widgets/lens_content_warp.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_shader/liquid_glass_shader.dart';

const items = [
  ('books', 'Books', AnxGlyph.shelf),
  ('ai', 'AI', AnxGlyph.spark),
  ('notes', 'Notes', AnxGlyph.note),
];

Widget scene(
  Widget child, {
  Display mode = Display.liquid,
  bool motion = true,
  bool rtl = false,
  bool reduce = false,
  bool contrast = false,
  double radius = 32,
}) => MaterialApp(
  home: Directionality(
    textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(disableAnimations: reduce, highContrast: contrast),
      child: AnxTheme(
        display: mode,
        motion: motion,
        cornerRadius: radius,
        child: Center(child: SizedBox(width: 312, child: child)),
      ),
    ),
  ),
);

Widget navigation(ValueChanged<int> select) =>
    AnxNavigation(items: items, current: 0, onSelect: select);

Widget segments(ValueChanged<int> select) => AnxSegments(
  options: [for (final (_, name, _) in items) (label: name, child: Text(name))],
  selected: 0,
  onChanged: select,
);

Finder get lens =>
    find.byWidgetPredicate((w) => w is LiquidLens && w.kind != LensKind.bar);
Finder get filter => find.byType(GlassBackdrop);

Future<void> lift(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 160));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (ui.ImageFilter.isShaderFilterSupported) {
      expect(await TabLensPrograms.supported, isNotNull);
    }
  });

  testWidgets(
    'material changes preserve one set of buttons and an active drag',
    (t) async {
      final calls = <int>[];
      final bar = navigation(calls.add);
      await t.pumpWidget(scene(bar));
      await t.pumpAndSettle();
      final buttons = find.byType(AnxPress);
      final first = find.byKey(const ValueKey('tab-books'));
      final initialButton = t.state(first);
      final selector = t.state(find.byType(LiquidSelector));
      final bounds = t.getRect(find.byType(AnxNavigation));
      final finger = await t.startGesture(t.getCenter(first));
      await lift(t);
      await finger.moveTo(bounds.center);
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      final native = ui.ImageFilter.isShaderFilterSupported;
      expect(buttons, findsNWidgets(items.length));
      expect(
        find.byType(LensContentWarp),
        native ? findsOneWidget : findsNothing,
      );
      expect(
        find.byType(TabLensBackdrop),
        native ? findsOneWidget : findsNothing,
      );
      expect(find.bySemanticsLabel('Books'), findsOneWidget);
      expect(find.bySemanticsLabel('AI'), findsOneWidget);
      await t.pumpWidget(scene(bar, mode: Display.soft));
      await t.pumpAndSettle();
      expect(t.state(find.byType(LiquidSelector)), same(selector));
      expect(t.state(first), same(initialButton));
      expect(t.getRect(find.byType(AnxNavigation)), bounds);
      expect(filter, findsNothing);
      expect(find.byType(LensContentWarp), findsNothing);
      expect(find.byType(TabLensBackdrop), findsNothing);
      expect(calls, isEmpty);
      await finger.moveTo(t.getCenter(find.byKey(const ValueKey('tab-notes'))));
      await finger.up();
      await t.pumpAndSettle();
      expect(calls, [2]);
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'pressing AI and crossing other tabs only commits the released destination',
    (t) async {
      final events = <int>[];
      await t.pumpWidget(scene(navigation(events.add)));
      final ai = t.getCenter(find.byKey(const ValueKey('tab-ai')));
      final finger = await t.startGesture(ai);
      await lift(t);
      expect(events, isEmpty);
      final native = ui.ImageFilter.isShaderFilterSupported;
      expect(filter, native ? findsOneWidget : findsNothing);
      expect(
        find.byType(TabLensBackdrop),
        native ? findsOneWidget : findsNothing,
      );
      expect(t.getSize(lens).height, greaterThan(50));
      final beforeMove = t.getCenter(lens).dx;
      await finger.moveBy(const Offset(32, 0));
      await t.pump();
      // The press is still travelling toward AI. Dragging redirects the
      // moving lens without jumping, then it catches the stationary finger.
      expect(t.getCenter(lens).dx, closeTo(beforeMove, .1));
      await t.pump(const Duration(milliseconds: 35));
      expect(t.getCenter(lens).dx, inExclusiveRange(beforeMove, ai.dx + 32));
      await t.pump(const Duration(milliseconds: 155));
      expect(t.getCenter(lens).dx, closeTo(ai.dx + 32, 2));
      final start = t.getSize(lens);
      await finger.moveBy(const Offset(54, 0));
      await t.pump();
      await t.pump(const Duration(milliseconds: 55));
      expect(t.getSize(lens).width, greaterThan(start.width));
      expect(t.getSize(lens).height, lessThan(start.height));
      expect(events, isEmpty);
      await finger.up();
      await t.pumpAndSettle();
      expect(events, [2]);
      expect(filter, native ? findsOneWidget : findsNothing);
      // An action can open a sheet without changing the current page.
      await t.tapAt(ai);
      await t.pumpAndSettle();
      expect(events, [2, 1]);
      expect(t.widget<LiquidMotion>(find.byType(LiquidMotion)).position, 0);
      expect(
        t.widget<AnxPress>(find.byKey(const ValueKey('tab-books'))).selected,
        isTrue,
      );
    },
  );

  testWidgets('the lens stays up in flight, gathers inward and rebounds', (
    t,
  ) async {
    var selected = 0;
    await t.pumpWidget(
      scene(
        StatefulBuilder(
          builder: (context, update) => AnxNavigation(
            items: items,
            current: selected,
            onSelect: (i) => update(() => selected = i),
          ),
        ),
      ),
    );
    final notes = find.byKey(const ValueKey('tab-notes'));
    final rest = t.getRect(notes);
    final books = find.byKey(const ValueKey('tab-books'));
    final left = t.getCenter(books).dx;
    await t.tap(notes);
    await t.pump();
    await t.pump(const Duration(milliseconds: 140));
    final travelling = t.getSize(lens);
    expect(travelling.width, greaterThan(rest.width + 20));
    expect(t.getCenter(lens).dx, lessThan(rest.center.dx - 15));
    expect(t.getCenter(books).dx, lessThan(left));
    await t.pump(const Duration(milliseconds: 250));
    final landing = t.getRect(lens);
    expect(landing.width, lessThan(rest.width - 4));
    expect(landing.height, greaterThan(rest.height));
    expect(landing.center.dx, closeTo(rest.center.dx, 7));
    await t.pump(const Duration(milliseconds: 90));
    expect(t.getCenter(books).dx, greaterThan(left));
    await t.pumpAndSettle();
    expect(t.getRect(notes), rest);
    expect(lens, findsNothing);
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('dragging to a stop contracts the lens before release', (
    t,
  ) async {
    final events = <int>[];
    await t.pumpWidget(scene(navigation(events.add)));
    // Measure away from the pinned outer edges so the size change comes
    // from braking alone.
    final finger = await t.startGesture(
      t.getCenter(find.byKey(const ValueKey('tab-ai'))),
    );
    await t.pumpAndSettle();
    final held = t.getSize(lens);
    await finger.moveBy(const Offset(70, 0));
    await t.pump();
    // Sample the acceleration oscillator at vsync intervals. It continues
    // moving after the finger stops and peaks later than the lead spring.
    for (var i = 0; i < 11; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(t.getSize(lens).width, greaterThan(held.width + 5));
    expect(t.getSize(lens).height, lessThan(held.height));
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(t.getSize(lens).width, lessThan(held.width - 2));
    expect(t.getSize(lens).height, greaterThan(held.height));
    expect(events, isEmpty);
    await finger.up();
    await t.pumpAndSettle();
    expect(events, [2]);
  });

  testWidgets(
    'stationary long press can be cancelled after the springs sleep',
    (t) async {
      final events = <bool>[];
      await t.pumpWidget(
        scene(
          Center(
            child: AnxSwitch(
              label: 'Sync',
              value: false,
              compact: true,
              onChanged: events.add,
            ),
          ),
        ),
      );
      final rest = t.getRect(lens);
      final finger = await t.startGesture(rest.center);
      await t.pumpAndSettle();
      expect(t.getSize(lens).width, greaterThan(rest.width));
      expect(t.binding.transientCallbackCount, 0);
      await finger.cancel();
      await t.pumpAndSettle();
      expect(t.getRect(lens), rest);
      expect(filter, findsNothing);
      expect(events, isEmpty);
    },
  );

  testWidgets('landing stays consistent at 60 and 120 frames per second', (
    t,
  ) async {
    Future<List<Rect>> sample(int hz) async {
      var selected = 0;
      await t.pumpWidget(
        scene(
          StatefulBuilder(
            builder: (context, update) => AnxNavigation(
              items: items,
              current: selected,
              onSelect: (i) => update(() => selected = i),
            ),
          ),
        ),
      );
      await t.tap(find.byKey(const ValueKey('tab-notes')));
      await t.pump();
      final frames = <Rect>[];
      final interval = Duration(microseconds: (1e6 / hz).round());
      // Compare the travel, catch-up and compression at identical times.
      for (var i = 1; i <= hz * 2 ~/ 5; i++) {
        await t.pump(interval);
        if (i % (hz ~/ 10) == 0) frames.add(t.getRect(lens));
      }
      await t.pumpWidget(const SizedBox.shrink());
      return frames;
    }

    final standard = await sample(60);
    final high = await sample(120);
    for (var i = 0; i < standard.length; i++) {
      expect(standard[i].center.dx, closeTo(high[i].center.dx, 1));
      expect(standard[i].width, closeTo(high[i].width, 1));
      expect(standard[i].height, closeTo(high[i].height, 1));
    }
  });

  testWidgets('fast taps reverse the spring and settle on the latest page', (
    t,
  ) async {
    var selected = 0;
    final events = <int>[];
    await t.pumpWidget(
      scene(
        StatefulBuilder(
          builder: (context, update) => AnxNavigation(
            items: items,
            current: selected,
            onSelect: (i) {
              events.add(i);
              update(() => selected = i);
            },
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const ValueKey('tab-notes')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(lens, findsOneWidget);
    await t.tap(find.byKey(const ValueKey('tab-books')));
    await t.pumpAndSettle();
    expect(events, [2, 0]);
    expect(t.widget<LiquidMotion>(find.byType(LiquidMotion)).position, 0);
    expect(lens, findsNothing);
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets(
    'two destinations bound overpull and a new layout cancels the drag',
    (t) async {
      final events = <int>[];
      await t.pumpWidget(
        scene(
          AnxNavigation(
            items: [items.first, items.last],
            current: 0,
            onSelect: events.add,
          ),
        ),
      );
      final bar = t.getRect(find.byType(AnxNavigation));
      final drag = await t.startGesture(bar.centerLeft + const Offset(70, 0));
      await lift(t);
      await drag.moveBy(const Offset(600, 0));
      await t.pump();
      expect(t.getRect(lens).right, lessThan(bar.right + 25));
      await t.pumpWidget(scene(navigation(events.add)));
      await drag.up();
      await t.pumpAndSettle();
      expect(events, isEmpty);
      expect(lens, findsNothing);
      await t.pumpWidget(
        scene(
          AnxNavigation(
            items: items,
            current: 1,
            onSelect: events.add,
            wide: true,
          ),
        ),
      );
      expect(find.byType(LiquidSelector), findsNothing);
      expect(filter, findsNothing);
    },
  );

  for (final isNav in [true, false]) {
    testWidgets(
      '${isNav ? "navigation" : "segments"} cancel, ignore vertical scroll and mirror drags',
      (t) async {
        final events = <int>[];
        final child = isNav ? navigation(events.add) : segments(events.add);
        await t.pumpWidget(scene(child, rtl: true, radius: 5));
        final c = t.getCenter(find.byType(LiquidSelector));
        final finger = await t.startGesture(c);
        await lift(t);
        expect(
          t.widget<LiquidLens>(lens).radius.topLeft.x,
          lessThanOrEqualTo(5),
        );
        await finger.moveBy(const Offset(-68, 0));
        await t.pump();
        await finger.cancel();
        await t.pumpAndSettle();
        expect(events, isEmpty);
        expect(lens, findsNothing);
        await t.dragFrom(c, const Offset(1, 58));
        await t.pumpAndSettle();
        expect(events, isEmpty);
        final drag = await t.startGesture(c);
        await lift(t);
        await drag.moveBy(const Offset(-225, 0));
        await t.pump();
        expect(events, isEmpty);
        expect(t.getCenter(lens).dx, greaterThan(c.dx - 120));
        await drag.up();
        await t.pumpAndSettle();
        expect(events, [2]);
      },
    );
  }

  testWidgets(
    'switch lifts, follows short drags and cancels without toggling',
    (t) async {
      final values = <bool>[];
      await t.pumpWidget(
        scene(
          Center(
            child: AnxSwitch(
              label: 'Toggle',
              compact: true,
              value: false,
              onChanged: values.add,
            ),
          ),
          rtl: true,
        ),
      );
      final rest = t.getRect(lens);
      expect(filter, findsNothing);
      final finger = await t.startGesture(rest.center);
      await lift(t);
      expect(t.getSize(lens).width, greaterThan(rest.width));
      expect(filter, findsOneWidget);
      await finger.moveBy(const Offset(-9, 0));
      await t.pump();
      expect(t.getCenter(lens).dx, closeTo(rest.center.dx - 9, 1));
      await finger.moveBy(const Offset(-24, 0));
      await finger.cancel();
      await t.pumpAndSettle();
      expect(values, isEmpty);
      expect(t.getRect(lens), rest);
      expect(filter, findsNothing);
      await t.dragFrom(rest.center, const Offset(-22, 0));
      await t.pumpAndSettle();
      expect(values, [true]);
    },
  );

  testWidgets(
    'slider previews, restores on cancel and commits once on release',
    (t) async {
      double current = .25;
      final committed = <double>[];
      await t.pumpWidget(
        scene(
          StatefulBuilder(
            builder: (context, update) => AnxContinuousSlider(
              label: 'Progress',
              value: current,
              format: (v) => v.toStringAsFixed(2),
              onChanged: (v) => update(() => current = v),
              onChangeEnd: committed.add,
            ),
          ),
        ),
      );
      final rest = t.getRect(lens);
      final drag = await t.startGesture(rest.center);
      await lift(t);
      expect(t.getSize(lens).width, greaterThan(rest.width));
      await drag.moveBy(const Offset(138, 0));
      await t.pump();
      expect(current, closeTo(.75, .001));
      expect(committed, isEmpty);
      expect(t.getCenter(lens).dx, closeTo(rest.center.dx + 138, 1));
      await drag.cancel();
      await t.pumpAndSettle();
      expect(committed, isEmpty);
      expect(current, .25);
      expect(t.getRect(lens), rest);
      await t.dragFrom(rest.center, const Offset(138, 0));
      await t.pumpAndSettle();
      expect(committed, hasLength(1));
      expect(committed.single, closeTo(.75, .001));
      await t.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'motion can stop during a press without leaving a lens or a ticker',
    (t) async {
      final events = <int>[];
      final tabs = segments(events.add);
      await t.pumpWidget(scene(tabs));
      final finger = await t.startGesture(
        t.getCenter(find.byType(AnxSegments)),
      );
      await lift(t);
      expect(lens, findsOneWidget);
      await t.pumpWidget(scene(tabs, motion: false));
      expect(lens, findsNothing);
      expect(t.binding.transientCallbackCount, 0);
      await finger.up();
      await t.pumpAndSettle();
      expect(events, [1]);
      await t.pumpWidget(scene(navigation(events.add), reduce: true));
      await t.drag(find.byType(AnxNavigation), const Offset(90, 0));
      await t.pump();
      expect(events, [1, 2]);
      expect(lens, findsNothing);
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'ink and soft skip liquid rendering and high contrast keeps the bar solid',
    (t) async {
      for (final mode in Display.values) {
        await t.pumpWidget(
          scene(
            Column(
              children: [
                navigation((_) {}),
                segments((_) {}),
                const AnxSwitch(
                  label: 'Disabled',
                  compact: true,
                  value: true,
                  onChanged: null,
                ),
                AnxContinuousSlider(
                  label: 'Progress',
                  value: .5,
                  format: (v) => '$v',
                  onChanged: (_) {},
                ),
              ],
            ),
            mode: mode,
            contrast: true,
          ),
        );
        expect(filter, findsNothing);
        expect(
          find.byType(LiquidMotion),
          mode == Display.liquid ? findsNWidgets(4) : findsOneWidget,
        );
        await t.tap(find.byType(AnxSwitch));
        await t.pumpAndSettle();
        expect(filter, findsNothing);
      }
    },
  );

  testWidgets('keyboard activation retains a single action per destination', (
    t,
  ) async {
    final events = <int>[];
    await t.pumpWidget(scene(navigation(events.add)));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(events, [0]);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pumpAndSettle();
    expect(events, [0, 1]);
  });
}
