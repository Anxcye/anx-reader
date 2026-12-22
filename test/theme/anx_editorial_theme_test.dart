import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:anx_reader/utils/color_scheme.dart';
import 'package:anx_reader/widgets/settings/apple_settings_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
  });

  Future<AnxEditorialTokens> buildTokens(
    WidgetTester tester, {
    required ThemeMode themeMode,
    bool eInk = false,
    bool trueDark = false,
  }) async {
    Prefs().eInkMode = eInk;
    await Prefs().saveThemeModeToPrefs(themeMode.name);
    Prefs().trueDarkMode = trueDark;

    late AnxEditorialTokens resolved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            final theme = colorSchema(
              Prefs(),
              context,
              themeMode == ThemeMode.dark ? Brightness.dark : Brightness.light,
            );
            return Theme(
              data: theme,
              child: Builder(
                builder: (innerContext) {
                  resolved = AnxEditorialTokens.of(innerContext);
                  return const SizedBox.shrink();
                },
              ),
            );
          },
        ),
      ),
    );
    return resolved;
  }

  testWidgets('Light warm paper tokens match editorial palette', (tester) async {
    final tokens = await buildTokens(tester, themeMode: ThemeMode.light);

    expect(tokens.bgCanvas, const Color(0xFFF6F4EF));
    expect(tokens.bgSurface, const Color(0xFFFFFFFF));
    expect(tokens.bgSubtle, const Color(0xFFEFECE4));
    expect(tokens.textPrimary, const Color(0xFF1B1A18));
    expect(tokens.textSecondary, const Color(0xFF6B6760));
    expect(tokens.accentPrimary, const Color(0xFF2F6FED));
    expect(tokens.cardRadius, 16);
    expect(tokens.sheetRadius, 20);
    expect(tokens.minTapTarget, 48);
    expect(tokens.isEInk, isFalse);
  });

  testWidgets('Dark & OLED tokens resolve warm dark or true black',
      (tester) async {
    final warmDark = await buildTokens(
      tester,
      themeMode: ThemeMode.dark,
      trueDark: false,
    );
    expect(warmDark.bgCanvas, const Color(0xFF121417));
    expect(warmDark.bgSurface, const Color(0xFF1C1F24));
    expect(warmDark.textPrimary, const Color(0xFFE6E8ED));
    expect(warmDark.accentPrimary, const Color(0xFF66A3FF));

    final oledDark = await buildTokens(
      tester,
      themeMode: ThemeMode.dark,
      trueDark: true,
    );
    expect(oledDark.bgCanvas, const Color(0xFF000000));
    expect(oledDark.bgSurface, const Color(0xFF121417));
  });

  testWidgets('E-INK tokens enforce monochrome print geometry and 56dp target',
      (tester) async {
    final tokens = await buildTokens(
      tester,
      themeMode: ThemeMode.dark,
      eInk: true,
    );

    expect(tokens.isEInk, isTrue);
    expect(tokens.bgCanvas, const Color(0xFFFFFFFF));
    expect(tokens.bgSurface, const Color(0xFFFFFFFF));
    expect(tokens.textPrimary, const Color(0xFF000000));
    expect(tokens.borderHairline, const Color(0xFF000000));
    expect(tokens.cardRadius, 0);
    expect(tokens.sheetRadius, 0);
    expect(tokens.bubbleRadius, 0);
    expect(tokens.innerCardRadius, 0);
    expect(tokens.borderWidth, 1.5);
    expect(tokens.minTapTarget, 56);
    expect(tokens.elevation, 0);

    // Apple settings helper functions reflect active editorial tokens.
    late Color bg;
    late Color card;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            final theme = colorSchema(Prefs(), context, Brightness.light);
            return Theme(
              data: theme,
              child: Builder(
                builder: (innerContext) {
                  bg = appleGroupedBackgroundColor(innerContext);
                  card = appleGroupedCardColor(innerContext);
                  return const SizedBox.shrink();
                },
              ),
            );
          },
        ),
      ),
    );
    expect(bg, Colors.white);
    expect(card, Colors.white);
  });

  testWidgets(
      'Custom themeColor propagates to accentPrimary in light/dark but stays black on E-INK',
      (tester) async {
    Future<Color> resolveAccent({
      required Color seed,
      required Brightness brightness,
      bool eInk = false,
    }) async {
      Prefs().eInkMode = eInk;
      await Prefs().saveThemeToPrefs(seed.toARGB32());
      late Color accent;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              final theme = colorSchema(Prefs(), context, brightness);
              return Theme(
                data: theme,
                child: Builder(
                  builder: (innerContext) {
                    accent = AnxEditorialTokens.of(innerContext).accentPrimary;
                    return const SizedBox.shrink();
                  },
                ),
              );
            },
          ),
        ),
      );
      return accent;
    }

    final customSeed = Colors.teal;
    await Prefs().saveThemeModeToPrefs(ThemeMode.light.name);
    final lightAccent = await resolveAccent(
      seed: customSeed,
      brightness: Brightness.light,
    );
    expect(lightAccent, isNot(const Color(0xFF2F6FED)));

    await Prefs().saveThemeModeToPrefs(ThemeMode.dark.name);
    final darkAccent = await resolveAccent(
      seed: customSeed,
      brightness: Brightness.dark,
    );
    expect(darkAccent, isNot(const Color(0xFF66A3FF)));

    final einkAccent = await resolveAccent(
      seed: customSeed,
      brightness: Brightness.light,
      eInk: true,
    );
    expect(einkAccent, Colors.black);
  });
}
