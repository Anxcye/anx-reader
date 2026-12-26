import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/reading_page/style_widget.dart';
import 'package:anx_reader/widgets/common/reader_dropdown.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'reads historical names, and defaults absent or unknown values to slide',
    () async {
      SharedPreferences.setMockInitialValues({});
      await Prefs().initPrefs();
      final prefs = await SharedPreferences.getInstance();
      expect(Prefs().pageTurnStyle, PageTurn.slide);
      for (final style in [
        PageTurn.noAnimation,
        PageTurn.slide,
        PageTurn.scroll,
        PageTurn.curl,
      ]) {
        await prefs.setString('pageTurnStyle', style.name);
        expect(Prefs().pageTurnStyle, style);
      }
      await prefs.setString('pageTurnStyle', 'unrecognized');
      expect(Prefs().pageTurnStyle, PageTurn.slide);
    },
  );

  for (final entry in {
    const Locale('en'): 'Cover',
    const Locale('zh', 'CN'): '覆盖翻页',
    const Locale('zh', 'TW'): '覆蓋翻頁',
    const Locale('fr'): 'Cover',
  }.entries) {
    testWidgets(
      'shows the Cover menu entry in ${entry.key} and saves selection',
      (tester) async {
        SharedPreferences.setMockInitialValues({'pageTurnStyle': 'slide'});
        await Prefs().initPrefs();
        await tester.runAsync(() => L10n.delegate.load(entry.key));
        PageTurn? chosen;
        await tester.pumpWidget(
          MaterialApp(
            locale: entry.key,
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: PageTurnStyleMenu(onSelected: (style) => chosen = style),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final picker = find.byType(ReaderDropdown<PageTurn>);
        expect(picker, findsOneWidget);
        await tester.tap(
          find.descendant(of: picker, matching: find.byType(ui.AnxPress)),
        );
        await tester.pumpAndSettle();
        final cover = find.byWidgetPredicate(
          (widget) => widget is ui.AnxChoiceRow && widget.label == entry.value,
        );
        expect(cover, findsOneWidget);
        await tester.ensureVisible(cover);
        await tester.tap(cover);
        await tester.pumpAndSettle();
        expect(chosen, PageTurn.cover);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('pageTurnStyle'), 'cover');
        await Prefs().initPrefs();
        expect(Prefs().pageTurnStyle, PageTurn.cover);
      },
    );
  }
}
