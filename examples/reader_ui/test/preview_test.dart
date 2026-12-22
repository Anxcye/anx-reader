import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/backdrop.dart';
import 'package:anx_reader_ui/main.dart';
import 'package:anx_reader_ui/l10n/generated/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Finder control(String label) =>
    find.byWidgetPredicate((w) => w is AnxPress && w.label == label);
Finder column(Display mode) => find.byKey(ValueKey(mode));

Future<void> showPreview(
  WidgetTester t, {
  double width = 1180,
  Display? initialMode,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 800);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(PreviewApp(initialMode: initialMode));
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String label, [int index = 0]) async {
  await t.tap(control(label).at(index));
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
    'Direct links to lightweight modes skip the glass renderer on wide screens',
    (t) async {
      await showPreview(t, initialMode: Display.ink);
      expect(column(Display.ink), findsOneWidget);
      expect(find.byType(GlassSample), findsNothing);
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      await tap(t, 'Soft Glass');
      expect(column(Display.soft), findsOneWidget);
      expect(find.byType(GlassSample), findsNothing);
      expect(find.byType(AnxSlider), findsOneWidget);
    },
  );

  testWidgets('All columns share values, including reset', (t) async {
    await showPreview(t);
    await tap(t, '加入书架', 0);
    await tap(t, '标记已读', 1);
    await tap(t, '书签', 2);
    await tap(t, '增大', 1);
    await tap(t, '开关一', 0);
    await tap(t, '右对齐', 2);
    expect(control('已加入书架'), findsNWidgets(3));
    expect(control('已读'), findsNWidgets(3));
    expect(find.text('19'), findsNWidgets(3));
    for (var i = 0; i < 3; i++) {
      expect(t.widget<AnxPress>(control('书签').at(i)).selected, isTrue);
      expect(t.widget<AnxPress>(control('右对齐').at(i)).selected, isTrue);
      expect(t.widget<AnxPress>(control('开关一').at(i)).toggled, isFalse);
    }
    await tap(t, '重置');
    expect(control('加入书架'), findsNWidgets(3));
    expect(find.text('18'), findsNWidgets(3));
    expect(t.widget<AnxPress>(control('开关一').first).toggled, isTrue);
  });

  testWidgets('Motion turns off in flight and never runs in E Ink', (t) async {
    await showPreview(t);
    final animations = find.byType(TweenAnimationBuilder<double>);
    expect(
      find.descendant(of: column(Display.ink), matching: animations),
      findsNothing,
    );
    await t.tap(control('左对齐').at(1));
    await t.pump();
    await t.pump(const Duration(milliseconds: 45));
    expect(t.binding.transientCallbackCount, greaterThan(0));
    await t.tap(control('动效'));
    await t.pump();
    expect(animations, findsNothing);
    await tap(t, '深色');
    expect(animations, findsNothing);
    await tap(t, '动效');
    expect(animations, findsWidgets);
  });

  testWidgets('System motion preference overrides the demo switch', (t) async {
    t.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await showPreview(t);
    expect(t.widget<AnxSwitch>(find.byType(AnxSwitch).first).onChanged, isNull);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
  });

  testWidgets('E Ink commits on release, Soft Glass tracks the drag', (
    t,
  ) async {
    await showPreview(t);
    final sliders = find.byType(AnxSlider);
    final rect = t.getRect(sliders.last);
    final drag = await t.startGesture(rect.center);
    await drag.moveTo(rect.centerRight - const Offset(1, 0));
    await t.pump();
    expect(find.text('64%'), findsNWidgets(3));
    await drag.up();
    await t.pumpAndSettle();
    expect(find.text('100%'), findsNWidgets(4));
    await t.pump(const Duration(seconds: 3));
    final soft = t.getRect(sliders.at(1));
    final pointer = await t.startGesture(soft.centerRight - const Offset(3, 0));
    await pointer.moveTo(soft.centerLeft + const Offset(1, 0));
    await t.pump();
    expect(find.text('0%'), findsNWidgets(4));
    await pointer.up();
    await t.pumpAndSettle();
  });

  testWidgets(
    'slider popup is centered, interactive and dismisses after its last touch',
    (t) async {
      await showPreview(t, width: 320, initialMode: Display.soft);
      final slider = find.byType(AnxSlider);
      final rect = t.getRect(slider);
      final drag = await t.startGesture(rect.center);
      await drag.moveBy(const Offset(25, 0));
      await t.pump();
      final popup = find.byKey(const ValueKey('sliderStepper'));
      expect(popup.hitTestable(), findsOneWidget);
      expect(t.getRect(popup).center.dx, closeTo(rect.center.dx, 1));
      expect(t.getRect(popup).bottom, lessThanOrEqualTo(rect.top));
      await drag.up();
      await t.pump();
      final valueBefore = t.widget<AnxSlider>(slider).value;
      final plus = find.descendant(of: popup, matching: control('增大'));
      await t.pump(const Duration(milliseconds: 1800));
      await t.tap(plus);
      await t.pump();
      expect(t.widget<AnxSlider>(slider).value, valueBefore + 1);
      await t.pump(const Duration(milliseconds: 800));
      expect(popup, findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(popup, findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'segment horizontal drag selects; vertical drag leaves it alone',
    (t) async {
      await showPreview(t, width: 390, initialMode: Display.soft);
      final segment = find.byType(AnxSegments).last;
      await t.ensureVisible(segment);
      final rect = t.getRect(segment);
      final vertical = await t.startGesture(rect.center);
      await vertical.moveBy(const Offset(2, -35));
      await vertical.up();
      await t.pumpAndSettle();
      expect(t.widget<AnxSegments>(segment).selected, 1);
      await t.ensureVisible(segment);
      final current = t.getRect(segment);
      final drag = await t.startGesture(current.center);
      await drag.moveTo(current.centerRight - const Offset(2, 0));
      await drag.up();
      await t.pumpAndSettle();
      expect(t.widget<AnxSegments>(segment).selected, 2);
    },
  );

  testWidgets('slider cancellation at large text', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 800);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      WidgetsApp(
        color: const Color(0xff344cec),
        builder: (context, _) => Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: Navigator(
              onGenerateRoute: (_) => PageRouteBuilder<void>(
                pageBuilder: (_, __, ___) =>
                    const PreviewApp(initialMode: Display.soft),
              ),
            ),
          ),
        ),
      ),
    );
    // Override Directionality at the comparator itself; the preview app
    // supplies its own locale direction.
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final slider = find.byType(AnxSlider);
    final start = t.widget<AnxSlider>(slider).value;
    final rect = t.getRect(slider);
    final swipe = await t.startGesture(rect.center);
    await swipe.moveTo(rect.centerLeft + const Offset(2, 0));
    await t.pump();
    expect(t.widget<AnxSlider>(slider).value, isNot(start));
    await swipe.cancel();
    await t.pumpAndSettle();
    expect(t.widget<AnxSlider>(slider).value, start);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'RTL drag maps physical right to first option and top slider opens below',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 640);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      var selected = 1;
      var value = 4;
      await t.pumpWidget(
        WidgetsApp(
          color: const Color(0xff344cec),
          locale: const Locale('en'),
          localizationsDelegates: Strings.localizationsDelegates,
          supportedLocales: Strings.supportedLocales,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: AnxTheme(
              display: Display.soft,
              dark: false,
              motion: false,
              child: StatefulBuilder(
                builder: (context, update) {
                  return Column(
                    children: [
                      AnxSlider(
                        label: 'Progress',
                        value: value,
                        divisions: 10,
                        format: (v) => '$v',
                        onChanged: (v) => update(() => value = v),
                      ),
                      AnxSegments(
                        options: [
                          for (final label in ['First', 'Second', 'Third'])
                            (label: label, child: Text(label)),
                        ],
                        selected: selected,
                        onChanged: (v) => update(() => selected = v),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, __) => builder(context),
          ),
        ),
      );
      await t.pumpAndSettle();
      final segment = t.getRect(find.byType(AnxSegments));
      final drag = await t.startGesture(segment.center);
      await drag.moveTo(segment.centerRight - const Offset(4, 0));
      await drag.up();
      await t.pump();
      expect(selected, 0);

      final slider = find.byType(AnxSlider);
      final track = t.getRect(slider);
      await t.tapAt(track.centerLeft + const Offset(12, 0));
      await t.pump();
      expect(value, 10);
      final popup = find.byKey(const ValueKey('sliderStepper'));
      expect(t.getRect(popup).top, greaterThanOrEqualTo(track.bottom));
      await t.tap(find.descendant(of: popup, matching: control('Decrease')));
      await t.pump();
      expect(value, 9);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('shelf tag and rating samples are interactive', (t) async {
    await showPreview(t, width: 390, initialMode: Display.ink);
    final tag = control('小说');
    await t.ensureVisible(tag);
    await t.tap(tag);
    await t.pump();
    expect(t.widget<AnxPress>(tag).selected, isTrue);
    final rate = control('评分 5/5');
    await t.ensureVisible(rate);
    await t.tap(rate);
    await t.pump();
    expect(t.widget<AnxPress>(rate).selected, isTrue);
  });

  testWidgets('Download retains its neutral rail even when empty', (t) async {
    await showPreview(t, width: 390, initialMode: Display.soft);
    final slider = find.byType(AnxSlider);
    final sliderRect = t.getRect(slider);
    final track = find.byKey(const ValueKey('previewDownloadTrack'));
    final fill = find.byKey(const ValueKey('previewDownloadFill'));
    final trackWidth = t.getSize(track).width;
    expect(trackWidth, greaterThan(100));
    expect(t.getSize(fill).width, closeTo(trackWidth * .64, .2));
    await t.tapAt(sliderRect.centerLeft + const Offset(2, 0));
    await t.pumpAndSettle();
    expect(t.getSize(track).width, trackWidth);
    expect(t.getSize(fill).width, 0);
    await t.pump(const Duration(seconds: 3));
  });

  for (final mode in Display.values) {
    testWidgets('Borders, sheet and dialog in ${mode.name}', (t) async {
      await showPreview(t, width: 320, initialMode: mode);
      await tap(t, '容器与弹层');
      await tap(t, '内嵌');
      expect(t.widget<AnxPress>(control('内嵌')).selected, isTrue);
      await tap(t, '平面');
      await tap(t, '浮起');
      await tap(t, '双线');
      expect(t.widget<AnxPress>(control('双线')).selected, isTrue);
      await tap(t, '底部面板');
      final slider = t.getRect(find.byType(AnxSlider));
      await t.tapAt(slider.centerRight - const Offset(2, 0));
      await t.pumpAndSettle();
      await tap(t, '关闭');
      expect(find.text('64%'), findsOneWidget);
      await tap(t, '底部面板');
      await t.tapAt(slider.centerRight - const Offset(2, 0));
      await t.pumpAndSettle();
      await tap(t, '完成');
      expect(find.text('100%'), findsOneWidget);
      await tap(t, '对话框');
      await tap(t, '取消');
      expect(find.text('100%'), findsOneWidget);
      await tap(t, '对话框');
      await tap(t, '进度归零');
      await tap(t, '控件');
      expect(find.text('0%'), findsOneWidget);
    });
  }

  for (final width in [320.0, 390.0, 550.0, 869.0]) {
    testWidgets(
      'Compact mode switches material without losing state at $width',
      (t) async {
        await showPreview(t, width: width);
        await tap(t, '加入书架');
        await tap(t, 'Soft Glass');
        expect(column(Display.soft), findsOneWidget);
        expect(find.byType(AnxBackdrop), findsNothing);
        await tap(t, 'E-Ink');
        expect(control('已加入书架'), findsOneWidget);
        expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
        await tap(t, 'Liquid Glass');
        expect(column(Display.liquid), findsOneWidget);
        expect(t.takeException(), isNull);
        expect(control('减小').hitTestable(), findsOneWidget);
      },
    );
  }
  for (final mode in Display.values) {
    testWidgets(
      'Sheet follows drag, snaps, scrolls, collapses and dismisses in ${mode.name}',
      (t) async {
        await showPreview(t, width: 390, initialMode: mode);
        await tap(t, '容器与弹层');
        await tap(t, '底部面板');
        final body = find.byKey(const ValueKey('sheetBody'));
        final grip = find.byKey(const ValueKey('sheetGrip'));
        double height() => t.getSize(body).height;
        final initial = height();
        expect(initial, inInclusiveRange(330, 410));
        final finger = await t.startGesture(t.getCenter(grip));
        await finger.moveBy(const Offset(0, -30));
        await t.pump();
        await finger.moveBy(const Offset(0, -125));
        await t.pump();
        expect(height(), greaterThan(initial + 100));
        expect(height(), lessThan(650));
        await finger.moveBy(const Offset(0, -170));
        await t.pump(const Duration(milliseconds: 250));
        await finger.up();
        await t.pumpAndSettle();
        expect(height(), greaterThan(735));
        await t.dragFrom(t.getCenter(body), const Offset(0, -220));
        await t.pumpAndSettle();
        expect(height(), greaterThan(735));
        expect(grip.hitTestable(), findsOneWidget);
        await t.tap(grip);
        await t.pumpAndSettle();
        expect(height(), closeTo(initial, 1));
        await t.tap(grip);
        await t.pumpAndSettle();
        expect(height(), greaterThan(735));
        await t.drag(grip, const Offset(0, 330));
        await t.pumpAndSettle();
        expect(height(), closeTo(initial, 1));
        await t.drag(find.byType(AnxSlider), const Offset(55, 0));
        await t.pumpAndSettle();
        expect(height(), closeTo(initial, 1));
        await t.pump(const Duration(seconds: 3));
        await t.drag(grip, const Offset(0, 255));
        await t.pumpAndSettle();
        expect(body, findsNothing);
        expect(find.text('64%'), findsOneWidget);
      },
    );
  }
}
