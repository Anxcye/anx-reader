import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/onboarding_screen.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:introduction_screen/introduction_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('store build gates onboarding on the existing privacy agreement',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.runAsync(() => L10n.delegate.load(const Locale('zh', 'CN')));
    var completed = false;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: Prefs(),
      child: MaterialApp(
        locale: const Locale('zh', 'CN'),
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: L10n.localizationsDelegates,
        builder: (context, child) => ReaderComponentTheme(child: child!),
        home: Scaffold(
          body: OnboardingScreen(onComplete: () => completed = true),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final intro = find.byType(IntroductionScreen);
    final config = tester.widget<IntroductionScreen>(intro);
    expect(config.pages!.length, EnvVar.isOhosStore ? 4 : 5);
    if (!EnvVar.isOhosStore) {
      expect(config.globalHeader, isNotNull);
      expect(find.text('同意'), findsNothing);
      return;
    }
    expect(config.globalHeader, isNull);
    expect(config.isProgressTap, isFalse);
    expect(config.scrollPhysics, isA<NeverScrollableScrollPhysics>());
    expect(find.text('用户协议').hitTestable(), findsOneWidget);
    expect(find.text('隐私政策').hitTestable(), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(tester.state<IntroductionScreenState>(intro).getCurrentPage(), 0);
    expect(completed, isFalse);
    await tester.tap(find.text('同意'));
    await tester.pumpAndSettle();
    expect(tester.state<IntroductionScreenState>(intro).getCurrentPage(), 1);
    expect(tester.widget<IntroductionScreen>(intro).isProgressTap, isTrue);
    expect(tester.takeException(), isNull);
  });
}
