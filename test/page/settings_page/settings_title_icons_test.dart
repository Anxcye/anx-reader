import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/page/settings_page/appearance.dart';
import 'package:anx_reader/page/settings_page/more_settings_page.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder _glyph(ui.AnxGlyph glyph) => find.byWidgetPredicate(
    (widget) => widget is ui.AnxLineIcon && widget.glyph == glyph);

void main() {
  testWidgets('settings category icons and navigation in English and Arabic',
      (tester) async {
    for (final locale in [const Locale('en'), const Locale('ar')]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      SharedPreferences.setMockInitialValues(
          {'developerOptionsEnabled': false});
      await Prefs().initPrefs();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          navigatorKey: navigatorKey,
          locale: locale,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          builder: (context, child) =>
              ReaderComponentTheme(motion: false, child: child!),
          home: const Scaffold(body: MoreSettings()),
        ),
      ));
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(MoreSettings));
      final l10n = L10n.of(context);
      final chevron =
          locale.languageCode == 'ar' ? ui.AnxGlyph.left : ui.AnxGlyph.right;
      expect(_glyph(ui.AnxGlyph.settings), findsOneWidget);
      expect(_glyph(chevron), findsOneWidget);
      await tester.tap(find.text(l10n.settingsMoreSettings));
      await tester.pumpAndSettle();

      final categories = <String, ui.AnxGlyph>{
        l10n.settingsAppearance: ui.AnxGlyph.palette,
        l10n.settingsReading: ui.AnxGlyph.book,
        l10n.settingsSync: ui.AnxGlyph.sync,
        l10n.settingsNarrate: ui.AnxGlyph.headphones,
        l10n.settingsTranslate: ui.AnxGlyph.translate,
        l10n.settingsAi: ui.AnxGlyph.spark,
        l10n.storage: ui.AnxGlyph.database,
        l10n.settingsAdvanced: ui.AnxGlyph.shield,
        l10n.appAbout: ui.AnxGlyph.info,
      };
      for (final entry in categories.entries) {
        final tile = find.byWidgetPredicate((w) =>
            w is ListTile &&
            w.title is Text &&
            (w.title as Text).data == entry.key);
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        expect(find.descendant(of: tile, matching: _glyph(entry.value)),
            findsOneWidget);
        if (entry.key != l10n.appAbout) {
          expect(find.descendant(of: tile, matching: _glyph(chevron)),
              findsOneWidget);
        }
      }

      final appearance = find.byWidgetPredicate((w) =>
          w is ListTile &&
          w.title is Text &&
          (w.title as Text).data == l10n.settingsAppearance);
      await tester.ensureVisible(appearance);
      await tester.pumpAndSettle();
      await tester.tap(appearance);
      await tester.pumpAndSettle();
      expect(find.byType(AppearanceSetting), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(SubMoreSettings), findsOneWidget);

      await tester.tap(_glyph(ui.AnxGlyph.back));
      await tester.pumpAndSettle();
      expect(find.byType(MoreSettings), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });
}
