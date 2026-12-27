import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/settings_page/appearance.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixtures = [
    (
      locale: const Locale('ar'),
      direction: TextDirection.rtl,
      appearance: 'الواجهة',
      stroke: 'سماكة خطوط الأيقونات',
      loading: 'جارٍ التحميل',
      send: 'إرسال الرسالة',
    ),
    (
      locale: const Locale('pt'),
      direction: TextDirection.ltr,
      appearance: 'Interface',
      stroke: 'Espessura do traço dos ícones',
      loading: 'Carregando',
      send: 'Enviar mensagem',
    ),
  ];
  setUpAll(() async {
    for (final fixture in fixtures) {
      await L10n.delegate.load(fixture.locale);
    }
  });
  for (final fixture in fixtures) {
    testWidgets('real Appearance settings use ${fixture.locale} localization',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = Prefs();
      await prefs.initPrefs();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        locale: fixture.locale,
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        builder: (_, child) => ReaderComponentTheme(
          ink: false,
          highMaterial: true,
          motion: true,
          radius: prefs.componentRadius,
          iconStrokeWidth: prefs.componentIconStrokeWidth,
          child: child!,
        ),
        home: const Scaffold(body: AppearanceSetting()),
      ));
      await tester.pumpAndSettle();
      expect(find.text(fixture.appearance), findsOneWidget);
      final slider = find.byKey(const ValueKey('component-icon-stroke-slider'));
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      expect(find.text(fixture.stroke), findsOneWidget);
      final element = tester.element(slider);
      expect(Directionality.of(element), fixture.direction);
      final l10n = L10n.of(element);
      expect(l10n.componentLoading, fixture.loading);
      expect(l10n.aiSendMessage, fixture.send);
      expect(tester.takeException(), isNull);
    });
  }
}
