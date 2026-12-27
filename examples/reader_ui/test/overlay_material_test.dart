import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/pages/shelf_components.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_shader/liquid_glass_shader.dart';

Widget host(
  Widget child, {
  Display mode = Display.liquid,
  bool safe = true,
  bool dark = false,
}) => MaterialApp(
  theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
  builder: (context, child) => AnxTheme(
    display: mode,
    motion: false,
    dark: dark,
    child: AnxBackdropScope(canSample: safe, child: child!),
  ),
  home: Scaffold(
    body: Center(child: SizedBox(width: 320, child: child)),
  ),
);

void main() {
  testWidgets(
    'standalone search uses the material once and embedded search avoids double sampling',
    (t) async {
      String input = '';
      var submits = 0;
      final search = AnxSearchField(
        query: '',
        hint: 'Search',
        clearLabel: 'Clear',
        onChanged: (value) => input = value,
        onSubmitted: () => submits++,
      );
      await t.pumpWidget(host(search));
      expect(find.byType(GlassBackdrop), findsOneWidget);
      await t.enterText(find.byType(CupertinoTextField), 'garden');
      await t.testTextInput.receiveAction(TextInputAction.search);
      expect(input, 'garden');
      expect(submits, 1);
      await t.pumpWidget(host(search, mode: Display.ink));
      expect(find.byType(GlassBackdrop), findsNothing);
      await t.pumpWidget(host(search, safe: false));
      expect(find.byType(GlassBackdrop), findsNothing);

      await t.pumpWidget(
        host(
          AnxPanel(
            overlay: true,
            child: AnxSearchField(
              embedded: true,
              query: '',
              hint: 'Search',
              clearLabel: 'Clear',
              onChanged: (_) {},
            ),
          ),
        ),
      );
      expect(find.byType(GlassBackdrop), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'sort menu choice, keyboard dismiss and fallback retain same actions',
    (t) async {
      for (final mode in Display.values) {
        for (final safe in [true, false]) {
          int? selected;
          await t.pumpWidget(
            host(
              SortMenu(
                field: 0,
                ascending: true,
                onField: (i) => selected = i,
                onDirection: (_) {},
                closeOnField: true,
                labels: (
                  title: 'Sort',
                  dismiss: 'Close',
                  fields: ['Title', 'Author', 'Time', 'Progress', 'Added'],
                  ascending: 'Ascending',
                  descending: 'Descending',
                ),
                anchor: (_, show) => AnxPress(
                  label: 'Open sort',
                  onTap: show,
                  child: const Text('Open sort'),
                ),
              ),
              mode: mode,
              safe: safe,
            ),
          );
          await t.tap(find.text('Open sort'));
          await t.pumpAndSettle();
          expect(
            find.byType(GlassBackdrop),
            safe && mode == Display.liquid ? findsOneWidget : findsNothing,
          );
          await t.tap(find.text('Author'));
          await t.pumpAndSettle();
          expect(selected, 1);
          expect(find.text('Author'), findsNothing);
          await t.tap(find.text('Open sort'));
          await t.pumpAndSettle();
          await t.sendKeyEvent(LogicalKeyboardKey.escape);
          await t.pumpAndSettle();
          expect(find.text('Author'), findsNothing);
          expect(t.takeException(), isNull);
        }
      }
    },
  );

  testWidgets('reader-origin dialog and sheet inherit unsafe backdrop scope', (
    t,
  ) async {
    for (final safe in [true, false]) {
      await t.pumpWidget(
        host(
          Builder(
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: () => showAnxDialog<void>(
                    context,
                    closeLabel: 'Close',
                    builder: (_) => const Text('Dialog content'),
                  ),
                  child: const Text('Dialog'),
                ),
                TextButton(
                  onPressed: () => showAnxSheetRoute<void>(
                    context,
                    closeLabel: 'Close',
                    builder: (_) => const AnxSheetSurface(
                      child: SizedBox(
                        height: 128,
                        child: Text('Sheet content'),
                      ),
                    ),
                  ),
                  child: const Text('Sheet'),
                ),
              ],
            ),
          ),
          safe: safe,
        ),
      );
      for (final title in ['Dialog', 'Sheet']) {
        await t.tap(find.text(title));
        await t.pumpAndSettle();
        expect(find.text('$title content'), findsOneWidget);
        expect(
          find.byType(GlassBackdrop),
          safe ? findsOneWidget : findsNothing,
        );
        await t.tapAt(const Offset(12, 12));
        await t.pumpAndSettle();
        expect(find.text('$title content'), findsNothing);
      }
    }
  });
}
