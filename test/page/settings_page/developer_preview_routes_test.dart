import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/settings_page/developer/developer_options_page.dart';
import 'package:anx_reader_ui/layout_preview.dart';
import 'package:anx_reader_ui/line_icon_gallery.dart';
import 'package:anx_reader_ui/preview.dart';
import 'package:anx_reader_ui/settings_preview.dart';
import 'package:anx_reader_ui/widgets/line_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget developerApp() => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: L10n.localizationsDelegates,
  supportedLocales: L10n.supportedLocales,
  home: const DeveloperOptionsPage(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Settings and icon previews are separate developer routes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'developerOptionsEnabled': true,
      'eInkMode': false,
    });
    await Prefs().initPrefs();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(developerApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Shelf layout preview'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ShelfLayoutPreview>(find.byType(ShelfLayoutPreview)).ink,
      isFalse,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings design preview'));
    await tester.pumpAndSettle();
    expect(find.byType(AnxSettingsPreview), findsOneWidget);
    expect(find.byType(LineIconGallery), findsNothing);
    final paper = find.text('Paper');
    await tester.ensureVisible(paper);
    final paperRow = find.ancestor(
      of: paper,
      matching: find.byType(SwitchListTile),
    );
    final toggle = find.descendant(of: paperRow, matching: find.byType(Switch));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(Prefs().eInkMode, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Line icon gallery'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Line icon gallery'));
    await tester.pumpAndSettle();
    expect(find.byType(LineIconGallery), findsOneWidget);
    const width = 2.25;
    final control = find.byKey(const ValueKey('stroke-2.25'));
    await tester.ensureVisible(control);
    await tester.tap(control);
    await tester.pumpAndSettle();
    final drawings = find.descendant(
      of: find.byType(LineIconGallery),
      matching: find.byType(AnxLineIcon),
    );
    expect(drawings, findsWidgets);
    expect(
      tester
          .widgetList<AnxLineIcon>(drawings)
          .every((icon) => icon.strokeWidth == width),
      isTrue,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Anx UI preview'));
    await tester.pumpAndSettle();
    expect(find.byType(PreviewPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Settings preview honors but does not change the host paper preference',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'developerOptionsEnabled': true,
        'eInkMode': true,
      });
      await Prefs().initPrefs();
      await tester.pumpWidget(developerApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings design preview'));
      await tester.pumpAndSettle();
      final page = tester.widget<AnxSettingsPreview>(
        find.byType(AnxSettingsPreview),
      );
      expect(page.ink, isTrue);
      expect(Prefs().eInkMode, isTrue);
    },
  );
}
