import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/backdrop.dart';
import 'package:anx_reader_ui/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Finder control(String label) => find.byWidgetPredicate((w) => w is AnxPress && w.label == label);
Finder column(Display mode) => find.byKey(ValueKey(mode));

Future<void> showPreview(WidgetTester t, {double width = 1180, Display? initialMode}) async {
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
  setUpAll(() => (FontLoader('AnxSans')..addFont(rootBundle.load('assets/Sans.ttf'))).load());

  testWidgets('Direct links to lightweight modes skip the glass renderer on wide screens', (
    t,
  ) async {
    await showPreview(t, initialMode: Display.ink);
    expect(column(Display.ink), findsOneWidget);
    expect(find.byType(GlassSample), findsNothing);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    await tap(t, 'Soft Glass');
    expect(column(Display.soft), findsOneWidget);
    expect(find.byType(GlassSample), findsNothing);
    expect(find.byType(AnxSlider), findsOneWidget);
  });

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
    expect(find.descendant(of: column(Display.ink), matching: animations), findsNothing);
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
    t.binding.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(t.binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await showPreview(t);
    expect(t.widget<AnxSwitch>(find.byType(AnxSwitch).first).onChanged, isNull);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
  });

  testWidgets('E Ink commits on release, Soft Glass tracks the drag', (t) async {
    await showPreview(t);
    final sliders = find.byType(AnxSlider);
    final rect = t.getRect(sliders.last);
    final drag = await t.startGesture(rect.center);
    await drag.moveTo(rect.centerRight - const Offset(1, 0));
    await t.pump();
    expect(find.text('64%'), findsNWidgets(3));
    await drag.up();
    await t.pumpAndSettle();
    expect(find.text('100%'), findsNWidgets(3));
    final soft = t.getRect(sliders.at(1));
    final pointer = await t.startGesture(soft.centerRight - const Offset(3, 0));
    await pointer.moveTo(soft.centerLeft + const Offset(1, 0));
    await t.pump();
    expect(find.text('0%'), findsNWidgets(3));
    await pointer.up();
    await t.pumpAndSettle();
  });

  for (final mode in Display.values) {
    testWidgets('Borders, sheet and dialog in ${mode.name}', (t) async {
      await showPreview(t, width: 320, initialMode: mode);
      await tap(t, '容器与弹层');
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
    testWidgets('Compact mode switches material without losing state at $width', (t) async {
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
    });
  }
}
