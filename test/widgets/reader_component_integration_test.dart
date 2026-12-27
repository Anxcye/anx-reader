import 'dart:ui' show ImageFilter;

import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/common/anx_segmented_button.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader/widgets/common/reader_slider.dart';
import 'package:anx_reader/widgets/settings/settings_tile.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:anx_reader_ui/widgets/tab_lens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget body, {bool ink = false}) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      builder: (_, child) => ReaderComponentTheme(
        ink: ink,
        radius: 8,
        child: child!,
      ),
      home: Scaffold(body: body),
    );

void main() {
  testWidgets('reader bundles the tab lens and keeps AI as an action',
      (tester) async {
    final selected = <int>[];
    final supported = ImageFilter.isShaderFilterSupported;
    if (supported) {
      final programs = await tester.runAsync(() => TabLensPrograms.supported!);
      expect(programs, isNotNull);
    }
    await tester.pumpWidget(host(Center(
      child: SizedBox(
        width: 330,
        child: ui.AnxNavigation(
          items: const [
            ('shelf', 'Books', ui.AnxGlyph.shelf),
            ('ai', 'AI', ui.AnxGlyph.spark),
            ('notes', 'Notes', ui.AnxGlyph.note),
          ],
          current: 0,
          onSelect: selected.add,
        ),
      ),
    )));
    await tester.pumpAndSettle();
    final ai = find.byKey(const ValueKey('tab-ai'));
    final finger = await tester.startGesture(tester.getCenter(ai));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(selected, isEmpty);
    expect(find.byType(TabLensBackdrop),
        supported ? findsOneWidget : findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
    expect(selected, [1]);
    expect(find.byType(TabLensBackdrop), findsNothing);
    expect(
      tester
          .widget<ui.AnxPress>(find.byKey(const ValueKey('tab-shelf')))
          .selected,
      isTrue,
    );
  });

  testWidgets('advanced controls commit once after dragging in the reader',
      (tester) async {
    final switches = <bool>[];
    final selections = <Set<int>>[];
    final seeks = <double>[];
    await tester.pumpWidget(host(Column(
      children: [
        SettingsTile.switchTile(
          initialValue: false,
          onToggle: switches.add,
          title: const Text('Sync'),
        ),
        AnxSegmentedButton<int>(
          segments: const [
            SegmentButtonItem(value: 10, label: 'A'),
            SegmentButtonItem(value: 20, label: 'B'),
            SegmentButtonItem(value: 30, label: 'C'),
          ],
          selected: const {10},
          onSelectionChanged: selections.add,
        ),
        ReaderSlider(
          label: 'Seek',
          value: 15,
          max: 60,
          divisions: 60,
          onChangeEnd: seeks.add,
        ),
      ],
    )));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ui.AnxSwitch), const Offset(16, 0));
    await tester.pumpAndSettle();
    expect(switches, [true]);

    final drag = await tester.startGesture(tester.getCenter(find.text('A')));
    await drag.moveTo(tester.getCenter(find.text('B')));
    await tester.pump();
    await drag.moveTo(tester.getCenter(find.text('C')));
    await tester.pump();
    expect(selections, isEmpty);
    await drag.up();
    await tester.pumpAndSettle();
    expect(selections, [
      {30}
    ]);

    final slider = tester.getRect(find.byType(ui.AnxContinuousSlider));
    final seek = await tester.startGesture(slider.centerLeft);
    await seek.moveTo(slider.center);
    await tester.pump();
    expect(seeks, isEmpty);
    expect(find.byKey(const ValueKey('sliderStepper')), findsOneWidget);
    await seek.up();
    await tester.pumpAndSettle();
    expect(seeks, [30]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('host controls forward existing callbacks in ink mode',
      (tester) async {
    var switched = false;
    Set<int>? selection;
    double? value;
    await tester.pumpWidget(host(
      Column(
        children: [
          SettingsTile.switchTile(
            initialValue: false,
            onToggle: (v) => switched = v,
            title: const Text('Sync'),
          ),
          AnxSegmentedButton<int>(
            segments: const [
              SegmentButtonItem(value: 0, label: 'A'),
              SegmentButtonItem(value: 1, label: 'B'),
            ],
            selected: const {0},
            onSelectionChanged: (v) => selection = v,
          ),
          ReaderSlider(
            label: 'Cover width',
            value: 85,
            min: 80,
            max: 260,
            divisions: 18,
            onChanged: (v) => value = v,
          ),
        ],
      ),
      ink: true,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ui.AnxSwitch));
    expect(switched, isTrue);
    await tester.tap(find.text('B'));
    expect(selection, {1});
    final rect = tester.getRect(find.byType(ui.AnxSlider));
    await tester.tapAt(rect.centerRight - const Offset(2, 0));
    expect(value, 260);
    final context = tester.element(find.byType(ui.AnxSlider));
    expect(ui.AnxTheme.of(context).motion, isFalse);
    expect(ui.AnxTheme.of(context).corners(32), BorderRadius.circular(8));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('production sheet expands and returns the original route result',
      (tester) async {
    String? result;
    await tester.pumpWidget(host(Builder(builder: (context) {
      return TextButton(
        child: const Text('Open'),
        onPressed: () async {
          result = await showReaderSheet<String>(
            context: context,
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).pop('selected'),
              child: const Text('Select'),
            ),
          );
        },
      );
    })));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const ValueKey('sheetBody'));
    final initial = tester.getSize(sheet).height;
    await tester.tap(find.byKey(const ValueKey('sheetGrip')));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, greaterThan(initial * 1.6));
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(result, 'selected');
    expect(sheet, findsNothing);
  });
}
