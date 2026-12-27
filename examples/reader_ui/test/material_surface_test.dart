import 'dart:ui' show ImageFilter;

import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/widgets/liquid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_shader/liquid_glass_shader.dart';

Widget scene(
  Widget child, {
  Display display = Display.liquid,
  bool dark = false,
  bool motion = true,
  bool contrast = false,
  bool reduced = false,
  bool sample = true,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(highContrast: contrast, disableAnimations: reduced),
    child: AnxTheme(
      display: display,
      dark: dark,
      motion: motion,
      child: AnxBackdropScope(
        canSample: sample,
        child: Center(child: SizedBox(width: 280, child: child)),
      ),
    ),
  ),
);

void main() {
  test('capability distinguishes frosted, refracted, and solid', () {
    for (final shader in [false, true]) {
      for (final display in Display.values) {
        for (final contrast in [false, true]) {
          for (final sample in [false, true]) {
            final expected = display != Display.liquid || contrast || !sample
                ? AnxOptics.solid
                : shader
                ? AnxOptics.refracted
                : AnxOptics.frosted;
            expect(
              AnxMaterial.choose(
                display: display,
                highContrast: contrast,
                canSample: sample,
                supportsShader: shader,
              ),
              expected,
            );
          }
        }
      }
    }
  });

  testWidgets('only the floating panel requests a clipped backdrop', (t) async {
    final view = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var n = 0; n < 2; n++) AnxPanel(child: Text('Card $n')),
        const AnxPanel(overlay: true, child: Text('Dialog')),
      ],
    );
    await t.pumpWidget(scene(view));
    await t.pumpAndSettle();
    expect(find.byType(GlassBackdrop), findsOneWidget);
    final filter = t.widget<GlassBackdrop>(find.byType(GlassBackdrop));
    expect(filter.refract, ImageFilter.isShaderFilterSupported);
    expect(filter.fallback, isNotNull);
    expect(
      find.ancestor(
        of: find.byType(GlassBackdrop),
        matching: find.byType(ClipRRect),
      ),
      findsWidgets,
    );

    for (final dark in [false, true]) {
      for (final mode in [Display.soft, Display.ink, Display.liquid]) {
        await t.pumpWidget(
          scene(view, display: mode, dark: dark, sample: false),
        );
        await t.pumpAndSettle();
        expect(find.byType(GlassBackdrop), findsNothing);
        expect(find.text('Dialog'), findsOneWidget);
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(scene(view, contrast: true, dark: dark));
      await t.pumpAndSettle();
      expect(find.byType(GlassBackdrop), findsNothing);
    }
  });

  testWidgets(
    'no lens capture over external platform surfaces or high contrast',
    (t) async {
      final calls = <int>[];
      final nav = AnxNavigation(
        items: const [
          ('books', 'Books', AnxGlyph.shelf),
          ('notes', 'Notes', AnxGlyph.note),
        ],
        current: 0,
        onSelect: calls.add,
      );
      for (final contrast in [false, true]) {
        await t.pumpWidget(scene(nav, sample: contrast, contrast: contrast));
        await t.pumpAndSettle();
        final finger = await t.startGesture(t.getCenter(find.text('Books')));
        await t.pump(const Duration(milliseconds: 200));
        await finger.moveTo(t.getCenter(find.text('Notes')));
        await t.pump(const Duration(milliseconds: 200));
        expect(find.byType(GlassBackdrop), findsNothing);
        expect(find.byType(BackdropFilter), findsNothing);
        await finger.up();
        await t.pumpAndSettle();
      }
      expect(calls, [1, 1]);
    },
  );

  testWidgets(
    'system reduced motion avoids optical lift but retains gestures',
    (t) async {
      var selected = 0;
      await t.pumpWidget(
        scene(
          AnxSegments(
            selected: 0,
            options: const [
              (label: 'A', child: Text('A')),
              (label: 'B', child: Text('B')),
            ],
            onChanged: (i) => selected = i,
          ),
          reduced: true,
        ),
      );
      final finger = await t.startGesture(t.getCenter(find.text('A')));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.byType(GlassBackdrop), findsNothing);
      await finger.moveTo(t.getCenter(find.text('B')));
      await finger.up();
      await t.pumpAndSettle();
      expect(selected, 1);
      expect(t.binding.transientCallbackCount, 0);
    },
  );
}
