import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/models/book.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/page/settings_page/more_settings_page.dart';
import 'package:anx_reader/page/settings_page/reading.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/reading_page/more_settings/more_settings.dart'
    as panel;
import 'package:anx_reader/widgets/reading_page/widget_title.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Keep the real settings button, route and panel without creating a WebView.
class _TestReader extends ReadingPage {
  _TestReader()
      : super(key: readingPageKey, book: Book.mock(), initialThemes: const []);

  @override
  ConsumerState<ReadingPage> createState() => _TestReaderState();
}

class _TestReaderState extends ConsumerState<ReadingPage>
    implements ReadingPageState {
  @override
  void showOrHideAppBarAndBottomBar(bool show) {}

  @override
  Widget build(BuildContext context) => widgetTitle(
      L10n.of(context).readingPageStyle, panel.ReadingSettings.theme);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<L10n> mount(WidgetTester tester, Widget body,
    {bool desktop = false}) async {
  SharedPreferences.setMockInitialValues({});
  await Prefs().initPrefs();
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize =
      desktop ? const Size(1100, 700) : const Size(360, 720);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      navigatorKey: navigatorKey,
      theme: ThemeData(
          brightness: desktop ? Brightness.dark : Brightness.light,
          platform: desktop ? TargetPlatform.windows : TargetPlatform.android),
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      builder: (context, child) =>
          ReaderComponentTheme(motion: true, child: child!),
      home: Scaffold(body: body),
    ),
  ));
  await tester.pumpAndSettle();
  return L10n.of(tester.element(find.byType(Scaffold)));
}

void main() {
  for (final desktop in [true, false]) {
    testWidgets('More settings > Reading on ${desktop ? "desktop" : "phone"}',
        (tester) async {
      final l10n = await mount(tester, const MoreSettings(), desktop: desktop);
      await tester.tap(find.text(l10n.settingsMoreSettings));
      await tester.pumpAndSettle();
      expect(find.byType(SubMoreSettings), findsOneWidget);
      final category = find.widgetWithText(ListTile, l10n.settingsReading);
      await tester.tap(category);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final detail = find.byType(ReadingSettings);
      expect(detail, findsOneWidget);
      expect(category, desktop ? findsOneWidget : findsNothing);
      if (desktop) {
        await tester
            .tap(find.widgetWithText(ListTile, l10n.settingsAppearance));
        await tester.pumpAndSettle();
        expect(detail, findsNothing);
        await tester.tap(category);
        await tester.pumpAndSettle();
        expect(detail, findsOneWidget);
        expect(tester.getRect(detail).left,
            greaterThan(tester.getRect(category).right));
      }
      final scroll = find.descendant(
        of: detail,
        matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down),
      );
      expect(scroll, findsOneWidget);
      final vertical = find.text(l10n.readingPageWritingDirectionVertical);
      await tester.tap(vertical);
      await tester.pumpAndSettle();
      expect(Prefs().writingMode.isVertical, isTrue);
      expect(Prefs().bookStyle.maxColumnCount, 1);

      Future<void> reveal(Finder target) async {
        for (var i = 0;
            i < 20 && target.hitTestable().evaluate().isEmpty;
            i++) {
          await tester.drag(scroll, const Offset(0, -240));
          await tester.pumpAndSettle();
        }
        expect(target.hitTestable(), findsOneWidget);
        expect(scroll, findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      Future<void> toggle(String label) async {
        final control = find
            .byWidgetPredicate((w) => w is ui.AnxSwitch && w.label == label);
        await reveal(control);
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      await toggle(l10n.useBookStyles);
      expect(Prefs().useBookStyles, isTrue);
      await toggle(l10n.readingPageSwapPageTurnArea);
      expect(Prefs().swapPageTurnArea, isTrue);
      await reveal(find.text(l10n.pageTurnModeCustom));
      await tester.tap(find.text(l10n.pageTurnModeCustom));
      await tester.pumpAndSettle();
      expect(Prefs().pageTurnMode, 'custom');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'reader settings keep lazy tab lists, scroll positions and saved CSS',
      (tester) async {
    final l10n = await mount(tester, _TestReader());
    final button = find.byType(IconButton);
    await tester.tap(button);
    await tester.pumpAndSettle();

    Future<void> tab(String label) async {
      await tester.tap(find.descendant(
          of: find.byType(ui.AnxTabs), matching: find.text(label)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Finder list(String key) => find.descendant(
        of: find.byKey(PageStorageKey(key)), matching: find.byType(ListView));
    double offset(String key) => tester
        .state<ScrollableState>(find
            .descendant(of: list(key), matching: find.byType(Scrollable))
            .first)
        .position
        .pixels;
    Future<double> scrollTab(String key) async {
      expect(list(key), findsOneWidget);
      expect(tester.widget<ListView>(list(key)).shrinkWrap, isFalse);
      await tester.drag(list(key), const Offset(0, -210));
      await tester.pumpAndSettle();
      expect(offset(key), greaterThan(0));
      return offset(key);
    }

    final readingOffset = await scrollTab('reading');
    await tab(l10n.readingPageStyle);
    final cssSwitch = find.byWidgetPredicate(
        (w) => w is ui.AnxSwitch && w.label == l10n.customCssEnabled);
    await tester.ensureVisible(cssSwitch);
    await tester.pumpAndSettle();
    await tester.tap(cssSwitch);
    await tester.pumpAndSettle();
    const css = 'p { line-height: 1.7; }';
    await tester.enterText(find.byType(EditableText), css);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final save = find.text(l10n.cssSaveAndApply);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(Prefs().customCSS, css);
    await tab(l10n.readingPageOther);
    final otherOffset = await scrollTab('other');
    await tab(l10n.readingPageReading);
    expect(offset('reading'), closeTo(readingOffset, 1));
    await tab(l10n.readingPageOther);
    expect(offset('other'), closeTo(otherOffset, 1));
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(panel.ReadingSettingsPanel), findsNothing);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tab(l10n.readingPageStyle);
    expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        css);
    expect(tester.takeException(), isNull);
  });
}
