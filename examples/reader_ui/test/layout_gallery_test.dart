import 'package:anx_reader_ui/anx_ui.dart';
import 'package:anx_reader_ui/cover.dart';
import 'package:anx_reader_ui/icon_catalog.dart';
import 'package:anx_reader_ui/icon_sources.dart';
import 'package:anx_reader_ui/l10n/generated/strings.dart';
import 'package:anx_reader_ui/layout_preview.dart';
import 'package:anx_reader_ui/line_icon_gallery.dart';
import 'package:anx_reader_ui/preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Finder named(String label) =>
    find.byWidgetPredicate((w) => w is AnxPress && w.label == label);
Future<void> press(WidgetTester t, String label) async {
  final target = named(label).first;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> demo(
  WidgetTester t,
  Widget page, {
  double width = 390,
  double scale = 1,
  bool zh = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 844);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(
    MaterialApp(
      locale: zh ? const Locale('zh', 'CN') : const Locale('en'),
      localizationsDelegates: Strings.localizationsDelegates,
      supportedLocales: Strings.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: page,
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(
    () => (FontLoader(
      'AnxSans',
    )..addFont(rootBundle.load('assets/Sans.ttf'))).load(),
  );
  for (final width in [320.0, 390.0, 1024.0]) {
    testWidgets('Density, grid, filters, search and progress at $width', (
      t,
    ) async {
      await demo(
        t,
        const ShelfLayoutPreview(),
        width: width,
        scale: width == 320 ? 1.5 : 1,
      );
      final covers = find.byType(SampleCover);
      expect(covers, findsNWidgets(9));
      expect(t.getSize(covers.first).height, 64);
      await press(t, 'Compact');
      expect(t.getSize(covers.first).height, 52);
      await press(t, 'Spacing guides');
      expect(find.textContaining('Margin 12'), findsOneWidget);
      await press(t, 'Grid');
      expect(t.getTopLeft(covers.first).dy, t.getTopLeft(covers.at(1)).dy);
      await press(t, 'Saved');
      expect(covers, findsNWidgets(3));
      await press(t, 'Saved · Tidal Letters');
      expect(covers, findsNWidgets(2));
      await press(t, 'All');
      await press(t, 'Search');
      await t.enterText(find.byType(EditableText), 'not in library');
      await t.pumpAndSettle();
      expect(find.text('No matches'), findsOneWidget);
      await press(t, 'Clear filters');
      await press(t, 'List');
      await press(t, 'Tidal Letters · 64%');
      await press(t, 'Expand sheet');
      await press(t, 'Harbour');
      await press(t, 'Done');
      expect(named('Tidal Letters · 7%'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Grouped inputs stay linked in all three columns', (t) async {
    await demo(t, const PreviewPage(), width: 1120, zh: true);
    await press(t, '列表与输入');
    await press(t, '云端');
    await press(t, '批注');
    expect(find.text('2 / 2'), findsNWidgets(3));
    await press(t, '展开详情');
    await t.enterText(find.byType(EditableText).at(1), '群星');
    await t.pumpAndSettle();
    expect(find.textContaining('群星之间'), findsNWidgets(3));
    await press(t, '清空');
    expect(find.textContaining('潮汐来信'), findsNWidgets(3));
    await press(t, '重置');
    expect(find.text('1 / 2'), findsNWidgets(3));
  });

  testWidgets(
    'Every legacy alias points to one symbol and search opens the inspector',
    (t) async {
      await demo(t, const LineIconGallery(), width: 1080);
      final l = Strings.of(t.element(find.byType(AnxTheme).first));
      final ordered = iconGroups(l).values.expand((g) => g);
      expect(ordered, unorderedEquals(AnxGlyph.values));
      // The stepper minus and shelf list are new controls in the preview.
      expect(
        AnxGlyph.values.where((g) => !legacyNames.containsKey(g)),
        unorderedEquals([AnxGlyph.remove, AnxGlyph.list]),
      );
      expect([
        ...glyphForSource.keys,
        ...brandIcons,
      ], unorderedEquals(sourceIcons.keys));
      expect(sourceFiles.keys, containsAll(sourceIcons.keys));
      expect(sourceFiles.values, everyElement(isNotEmpty));
      expect(
        l.logoNames.split(',').length,
        sourceFiles.length - glyphForSource.length,
      );
      expect(l.glyphNames.split(',').length, AnxGlyph.values.length);
      final names = legacyNames.values.expand((a) => a.split(' '));
      expect(names.toSet().length, names.length);
      await t.enterText(find.byType(EditableText), 'EvaIcons.settings_2');
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('glyph-settings')), findsOneWidget);
      expect(find.byKey(const ValueKey('glyph-book')), findsNothing);
      await press(t, 'Settings');
      expect(
        find.textContaining('EvaIcons.settings_2').evaluate().length,
        greaterThan(1),
      );
      await press(t, '32 px');
      final symbol = find.descendant(
        of: find.byKey(const ValueKey('glyph-settings')),
        matching: find.byType(AnxLineIcon),
      );
      expect(t.widget<AnxLineIcon>(symbol).size, 32);
    },
  );

  for (final width in [320.0, 1050.0]) {
    testWidgets(
      'Compare actual sources, look up paths and preserve logos at $width',
      (t) async {
        await demo(
          t,
          const LineIconGallery(ink: true),
          width: width,
          scale: width < 400 ? 1.6 : 1,
          zh: true,
        );
        await press(t, '原图对照');
        expect(find.text('AntDesign.highlight_outline'), findsOneWidget);
        expect(
          find.byIcon(sourceIcons['AntDesign.highlight_outline']!),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('source-Icons.wifi_find')),
          findsNothing,
        );
        await t.enterText(
          find.byType(EditableText),
          'lib/page/settings_page/sync.dart',
        );
        await t.pumpAndSettle();
        expect(find.text('AntDesign.highlight_outline'), findsNothing);
        await t.enterText(find.byType(EditableText), '搜索网络');
        await t.pumpAndSettle();
        final row = find.byKey(const ValueKey('source-Icons.wifi_find'));
        expect(row, findsOneWidget);
        await t.tap(row);
        await t.pumpAndSettle();
        expect(find.text('AnxGlyph.findWifi'), findsOneWidget);
        expect(find.text('lib/page/settings_page/sync.dart'), findsOneWidget);
        await press(t, '线框图库');
        expect(find.text('findWifi'), findsOneWidget);
        await press(t, '标识');
        expect(find.text('GitHub'), findsOneWidget);
        await t.enterText(find.byType(EditableText), '小红书');
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('source-assets/images/xiaohongshu.png')),
          findsOneWidget,
        );
        expect(find.byType(Image), findsOneWidget);
        await press(t, '原图对照');
        expect(row, findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
