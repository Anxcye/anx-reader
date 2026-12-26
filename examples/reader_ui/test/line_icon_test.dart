import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anx_reader_ui/line_icon_gallery.dart';
import 'package:anx_reader_ui/widgets/line_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> raster(
  WidgetTester tester,
  Widget child, {
  TextDirection direction = TextDirection.ltr,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: direction,
      child: Center(
        child: RepaintBoundary(key: key, child: child),
      ),
    ),
  );
  return (await tester.runAsync(() async {
    final box = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await box.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
    return data.buffer.asUint8List();
  }))!;
}

void main() {
  testWidgets(
    'global icon stroke repaints existing icons, preserving local weight',
    (t) async {
      const icon = AnxLineIcon(AnxGlyph.add, size: 24, color: Colors.black);
      const emblem = AnxLineIcon(
        AnxGlyph.add,
        size: 24,
        color: Colors.black,
        strokeWidth: 2.05,
      );
      int total(Uint8List p) => List.generate(
        p.length ~/ 4,
        (i) => p[i * 4 + 3],
      ).reduce((a, b) => a + b);
      final baseline = await raster(t, icon);
      final defaultWeight = await raster(
        t,
        const AnxIconStrokeTheme(
          strokeWidth: AnxIconStrokeTheme.defaultWidth,
          child: icon,
        ),
      );
      expect(defaultWeight, baseline);
      final thin = await raster(
        t,
        const AnxIconStrokeTheme(
          strokeWidth: AnxIconStrokeTheme.minWidth,
          child: icon,
        ),
      );
      final heavy = await raster(
        t,
        const AnxIconStrokeTheme(
          strokeWidth: AnxIconStrokeTheme.maxWidth,
          child: icon,
        ),
      );
      final accentedHeavy = await raster(
        t,
        const AnxIconStrokeTheme(
          strokeWidth: AnxIconStrokeTheme.maxWidth,
          child: emblem,
        ),
      );
      expect(total(thin), lessThan(total(baseline)));
      expect(total(heavy), greaterThan(total(baseline)));
      expect(total(accentedHeavy), greaterThan(total(heavy)));

      // The global scope survives nested route-specific UI themes and never
      // strips filled state: selected bookmarks still have a filled centre.
      final filled = await raster(
        t,
        const AnxIconStrokeTheme(
          strokeWidth: AnxIconStrokeTheme.minWidth,
          child: AnxLineIcon(
            AnxGlyph.bookmarkFilled,
            size: 24,
            color: Colors.black,
          ),
        ),
      );
      expect(filled[4 * (12 * 24 + 12) + 3], 255);
    },
  );

  testWidgets('all icons paint uncut at 16 px, including heavy weight', (
    t,
  ) async {
    for (final glyph in AnxGlyph.values) {
      final pixels = await raster(
        t,
        AnxLineIcon(glyph, size: 16, strokeWidth: 3),
      );
      final alpha = [
        for (var y = 0; y < 16; y++)
          for (var x = 0; x < 16; x++) pixels[(y * 16 + x) * 4 + 3],
      ];
      expect(alpha.any((a) => a > 0), isTrue, reason: glyph.name);
      for (var i = 0; i < 16; i++) {
        expect(alpha[i], lessThan(12), reason: glyph.name);
        expect(alpha[240 + i], lessThan(12), reason: glyph.name);
        expect(alpha[i * 16], lessThan(12), reason: glyph.name);
        expect(alpha[i * 16 + 15], lessThan(12), reason: glyph.name);
      }
    }
  });

  testWidgets('only directional arrows change with RTL', (t) async {
    for (final glyph in AnxGlyph.values) {
      final icon = AnxLineIcon(glyph, size: 24);
      final ltr = await raster(t, icon);
      final rtl = await raster(t, icon, direction: TextDirection.rtl);
      if (glyph == AnxGlyph.back || glyph == AnxGlyph.forward) {
        expect(ltr, isNot(rtl));
        var differing = 0;
        for (var y = 0; y < 24; y++) {
          for (var x = 0; x < 24; x++) {
            if ((ltr[(y * 24 + x) * 4 + 3] - rtl[(y * 24 + 23 - x) * 4 + 3])
                    .abs() >
                16) {
              differing++;
            }
          }
        }
        expect(differing, lessThan(8));
      } else {
        expect(ltr, rtl, reason: glyph.name);
      }
    }
  });

  testWidgets(
    'theme size, weight and color affect rendering; label is opt-in',
    (t) async {
      const key = ValueKey('vector');
      final handle = t.ensureSemantics();
      final thin = await raster(
        t,
        const IconTheme(
          data: IconThemeData(size: 20, color: Colors.red),
          child: AnxLineIcon(AnxGlyph.add, key: key, strokeWidth: 1.25),
        ),
      );
      expect(t.getSize(find.byKey(key)), const Size(20, 20));
      expect(find.bySemanticsLabel('Add'), findsNothing);
      final thick = await raster(
        t,
        const IconTheme(
          data: IconThemeData(size: 20, color: Colors.blue),
          child: AnxLineIcon(
            AnxGlyph.add,
            key: key,
            strokeWidth: 2.75,
            semanticLabel: 'Add',
          ),
        ),
      );
      expect(find.bySemanticsLabel('Add'), findsOneWidget);
      int total(Uint8List p) => List.generate(
        p.length ~/ 4,
        (i) => p[i * 4 + 3],
      ).reduce((a, b) => a + b);
      expect(total(thick), greaterThan(total(thin)));
      expect(thin[4 * (10 * 20 + 10)], greaterThan(0));
      expect(thick[4 * (10 * 20 + 10) + 2], greaterThan(0));
      handle.dispose();
    },
  );

  testWidgets('gallery adjusts every icon and fits 320px with larger text', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: const Scaffold(body: SafeArea(child: LineIconGallery())),
      ),
    );
    expect(find.byType(AnxLineIcon), findsWidgets);
    final heavy = find.byKey(const ValueKey('stroke-2.75'));
    if (heavy.hitTestable().evaluate().isEmpty) await t.ensureVisible(heavy);
    await t.pumpAndSettle();
    await t.tap(heavy);
    await t.pumpAndSettle();
    expect(
      t
          .widgetList<AnxLineIcon>(find.byType(AnxLineIcon))
          .every((icon) => icon.strokeWidth == 2.75),
      isTrue,
    );
    final dark = find.text('Dark');
    if (dark.hitTestable().evaluate().isEmpty) await t.ensureVisible(dark);
    await t.tap(dark);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
