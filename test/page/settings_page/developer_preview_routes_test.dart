import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/settings_page/developer/developer_options_page.dart';
import 'package:anx_reader_ui/advanced_samples.dart';
import 'package:anx_reader_ui/reader_pages.dart';
import 'package:anx_reader_ui/line_icon_gallery.dart';
import 'package:anx_reader_ui/preview.dart';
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

  testWidgets('Page mocks and icon gallery are separate developer routes', (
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

    await tester.tap(find.text('Anx UI · Advanced controls'));
    await tester.pumpAndSettle();
    expect(find.byType(AdvancedSamples), findsOneWidget);
    await tester.tap(find.text('E-Ink'));
    await tester.pumpAndSettle();
    expect(Prefs().eInkMode, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Page design preview'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ReaderPagesPreview>(find.byType(ReaderPagesPreview)).ink,
      isFalse,
    );
    expect(find.byType(LineIconGallery), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tab-statistics')));
    await tester.pumpAndSettle();
    expect(find.text('Active days'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tab-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Anx'), findsOneWidget);
    await tester.tap(find
        .byWidgetPredicate(
            (w) => w is AnxLineIcon && w.glyph == AnxGlyph.palette)
        .first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('E-Ink'));
    await tester.pumpAndSettle();
    expect(Prefs().eInkMode, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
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

    await tester.tap(find.text('Anx UI · Style comparison'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lumen'));
    await tester.pumpAndSettle();
    expect(find.text('Continue reading'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anx UI preview'));
    await tester.pumpAndSettle();
    expect(find.byType(PreviewPage), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Choose books'), findsOneWidget);
    await tester.tap(find.text('Chapters'));
    await tester.pumpAndSettle();
    expect(find.text('Search chapters'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Page preview honors but does not change the host paper preference',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'developerOptionsEnabled': true,
        'eInkMode': true,
      });
      await Prefs().initPrefs();
      await tester.pumpWidget(developerApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Page design preview'));
      await tester.pumpAndSettle();
      final page = tester.widget<ReaderPagesPreview>(
        find.byType(ReaderPagesPreview),
      );
      expect(page.ink, isTrue);
      expect(Prefs().eInkMode, isTrue);
    },
  );
}
