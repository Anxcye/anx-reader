import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/page/settings_page/appearance.dart';
import 'package:anx_reader_ui/anx_ui.dart' show AnxChoiceRow;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the real language picker can select Persian', (tester) async {
    SharedPreferences.setMockInitialValues({'locale': 'en'});
    final prefs = Prefs();
    await prefs.initPrefs();
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(ListenableBuilder(
      listenable: prefs,
      builder: (_, __) => MaterialApp(
        navigatorKey: navigatorKey,
        locale: prefs.locale,
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: L10n.localizationsDelegates,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showLanguagePickerDialog(context),
              child: Text(L10n.of(context).settingsAppearanceLanguage),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AnxChoiceRow, 'Tiếng Việt'), findsOneWidget);
    final persian = find.widgetWithText(AnxChoiceRow, 'فارسی');
    await tester.ensureVisible(persian);
    await tester.tap(persian);
    await tester.pumpAndSettle();

    expect(prefs.locale, const Locale('fa'));
    expect(prefs.prefs.getString('locale'), 'fa');
    expect(find.text('زبان'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('زبان'))),
        TextDirection.rtl);

    final l10n = L10n.of(tester.element(find.text('زبان')));
    expect(l10n.statisticYesterday(1), 'دیروز');
    expect(l10n.statisticYesterday(0), isNot('دیروز'));

    await prefs.initPrefs();
    await tester.pumpAndSettle();
    expect(prefs.locale, const Locale('fa'));
  });
}
