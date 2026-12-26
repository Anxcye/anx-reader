import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/settings_page/appearance.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_slider.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget host(Prefs prefs,
        {bool reduceMotion = false,
        double textScale = 1,
        Locale locale = const Locale('en')}) =>
    ListenableBuilder(
      listenable: prefs,
      builder: (_, __) => MaterialApp(
        locale: locale,
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              disableAnimations: reduceMotion,
              textScaler: TextScaler.linear(textScale)),
          child: ReaderComponentTheme(
            ink: prefs.eInkMode,
            highMaterial: prefs.componentHighMaterial,
            motion: prefs.componentMotion,
            radius: prefs.componentRadius,
            iconStrokeWidth: prefs.componentIconStrokeWidth,
            child: child!,
          ),
        ),
        home: const Scaffold(body: AppearanceSetting()),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await L10n.delegate.load(const Locale('en'));
    await L10n.delegate.load(const Locale('fa'));
  });
  testWidgets('icon stroke updates on drag, persists and resets',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {'locale': 'en', 'themeMode': 'dark'});
    final prefs = Prefs();
    await prefs.initPrefs();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(host(prefs));
    await tester.pumpAndSettle();

    final slider = find.byKey(const ValueKey('component-icon-stroke-slider'));
    final preview = find.byKey(const ValueKey('component-icon-stroke-preview'));
    final reset = find.byKey(const ValueKey('component-icon-stroke-reset'));

    await tester.ensureVisible(slider);
    await tester.pumpAndSettle();
    expect(prefs.componentIconStrokeWidth, ui.AnxIconStrokeTheme.defaultWidth);
    expect(
      ui.AnxIconStrokeTheme.of(tester.element(preview)),
      ui.AnxIconStrokeTheme.defaultWidth,
    );
    final rect = tester.getRect(slider);
    final drag = await tester.startGesture(rect.center);
    await drag.moveTo(rect.centerRight - const Offset(16, 0));
    await tester.pump();
    expect(prefs.componentIconStrokeWidth, ui.AnxIconStrokeTheme.maxWidth);
    expect(
      ui.AnxIconStrokeTheme.of(tester.element(preview)),
      ui.AnxIconStrokeTheme.maxWidth,
    );
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.widget<ReaderSlider>(slider).value,
        ui.AnxIconStrokeTheme.maxWidth);
    expect(prefs.prefs.getDouble('componentIconStrokeWidth'),
        ui.AnxIconStrokeTheme.maxWidth);

    await prefs.prefs.reload();
    await prefs.initPrefs();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(host(prefs));
    await tester.pumpAndSettle();
    await tester.ensureVisible(slider);
    expect(tester.widget<ReaderSlider>(slider).value,
        ui.AnxIconStrokeTheme.maxWidth);
    await tester.ensureVisible(reset);
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(prefs.componentIconStrokeWidth, ui.AnxIconStrokeTheme.defaultWidth);
    expect(tester.widget<ReaderSlider>(slider).value,
        ui.AnxIconStrokeTheme.defaultWidth);
    expect(
      ui.AnxIconStrokeTheme.of(tester.element(preview)),
      ui.AnxIconStrokeTheme.defaultWidth,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('icon stroke setting remains accessible in narrow RTL layout',
      (tester) async {
    SharedPreferences.setMockInitialValues({'locale': 'fa'});
    final prefs = Prefs();
    await prefs.initPrefs();
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(host(prefs,
        locale: const Locale('fa'), textScale: 1.6, reduceMotion: true));
    await tester.pumpAndSettle();
    final slider = find.byKey(const ValueKey('component-icon-stroke-slider'));
    final reset = find.byKey(const ValueKey('component-icon-stroke-reset'));
    await tester.scrollUntilVisible(slider, 150);
    await tester.pumpAndSettle();
    expect(Directionality.of(tester.element(slider)), TextDirection.rtl);
    // In RTL the maximum is physically on the left.
    final rect = tester.getRect(slider);
    await tester.tapAt(rect.centerLeft + const Offset(16, 0));
    await tester.pumpAndSettle();
    expect(prefs.componentIconStrokeWidth, ui.AnxIconStrokeTheme.maxWidth);
    await tester.ensureVisible(reset);
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(prefs.componentIconStrokeWidth, ui.AnxIconStrokeTheme.defaultWidth);
    expect(tester.takeException(), isNull);
  });

  testWidgets('appearance commits a radius drag and persists across reload',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {'locale': 'en', 'themeMode': 'dark'});
    final prefs = Prefs();
    await prefs.initPrefs();
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(host(prefs));
    await tester.pumpAndSettle();

    final radius = find.byKey(const ValueKey('component-radius-slider'));
    await tester.ensureVisible(radius);
    final rect = tester.getRect(radius);
    final drag = await tester.startGesture(rect.center);
    await drag.moveTo(rect.centerLeft + const Offset(18, 0));
    await tester.pump();
    // Drag previews locally; it must not write global preferences yet.
    expect(prefs.componentRadius, 20);
    await drag.up();
    await tester.pumpAndSettle();
    expect(prefs.componentRadius, 0);
    expect(tester.widget<ReaderSlider>(radius).value, 0);
    expect(ui.AnxTheme.of(tester.element(radius)).cornerRadius, 0);
    expect(prefs.prefs.getDouble('componentRadius'), 0);

    // Reload the actual preferences and recreate the route.
    await prefs.prefs.reload();
    await prefs.initPrefs();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(host(prefs));
    await tester.pumpAndSettle();
    await tester.ensureVisible(radius);
    expect(tester.widget<ReaderSlider>(radius).value, 0);
    expect(ui.AnxTheme.of(tester.element(radius)).cornerRadius, 0);
  });

  testWidgets('Liquid defaults on, ink and reduced motion override reversibly',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {'locale': 'en', 'themeMode': 'dark'});
    final prefs = Prefs();
    await prefs.initPrefs();
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(host(prefs));
    await tester.pumpAndSettle();

    Finder tile(String name) => find.byKey(ValueKey(name));
    Future<void> toggle(String name) async {
      final finder = tile(name);
      await tester.ensureVisible(finder);
      await tester.tap(find.descendant(
        of: finder,
        matching: find.byType(ui.AnxSwitch),
      ));
      await tester.pumpAndSettle();
    }

    ui.AnxTheme theme() =>
        ui.AnxTheme.of(tester.element(tile('component-high-material')));
    SettingsTile settings(String name) =>
        tester.widget<SettingsTile>(tile(name));

    expect(theme().display, ui.Display.liquid);
    expect(prefs.componentHighMaterial, isTrue);
    expect(theme().motion, isTrue);

    await toggle('component-high-material');
    expect(theme().display, ui.Display.soft);
    expect(prefs.componentHighMaterial, isFalse);
    await toggle('component-motion');
    expect(theme().motion, isFalse);
    expect(prefs.openBookAnimation, isFalse);
    await toggle('component-eink');
    expect(theme().display, ui.Display.ink);
    expect(settings('component-high-material').enabled, isFalse);
    expect(settings('component-motion').enabled, isFalse);
    expect(prefs.themeMode, ThemeMode.dark);
    await toggle('component-eink');
    expect(theme().display, ui.Display.soft);
    expect(theme().motion, isFalse);
    await toggle('component-high-material');
    await toggle('component-motion');
    expect(theme().display, ui.Display.liquid);
    expect(theme().motion, isTrue);
    expect(prefs.openBookAnimation, isTrue);

    await toggle('component-eink');
    expect(prefs.componentHighMaterial, isTrue);
    expect(prefs.componentMotion, isTrue);
    await toggle('component-eink');
    expect(theme().display, ui.Display.liquid);
    expect(theme().motion, isTrue);

    await tester.pumpWidget(host(prefs, reduceMotion: true));
    await tester.pumpAndSettle();
    expect(theme().display, ui.Display.liquid);
    expect(theme().motion, isFalse);
    expect(settings('component-motion').enabled, isFalse);
    expect(prefs.componentMotion, isTrue);
    await prefs.prefs.reload();
    expect(prefs.componentHighMaterial, isTrue);
    expect(prefs.componentMotion, isTrue);
  });
}
