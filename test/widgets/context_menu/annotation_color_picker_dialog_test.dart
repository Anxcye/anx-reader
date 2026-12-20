import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/constants/note_annotations.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/widgets/context_menu/annotation_color_picker_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'annotation palette accepts valid hex, saves or cancels without changing other presets',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    AnnotationColorPickerResult? result;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showAnnotationColorPickerDialog(
                context: context,
                initialColor: annotationHexToColor(Prefs().annotationColor),
              );
              if (result?.saveAsPreset ?? false) {
                Prefs().addAnnotationColor(result!.hexColor);
              }
            },
            child: const Text('Open test palette'),
          ),
        ),
      ),
    ));

    await tester.pumpAndSettle();

    Future<void> open() async {
      await tester.tap(find.text('Open test palette'));
      await tester.pumpAndSettle();
      expect(find.text('Annotation Color'), findsOneWidget);
    }

    Future<void> typeHex(String value) async {
      final input = find.byType(TextField);
      expect(input, findsOneWidget);
      await tester.ensureVisible(input);
      await tester.enterText(input, value);
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.text('Save Preset'), findsNothing);
    await typeHex('123456');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(Prefs().annotationColors, isNot(contains('123456')));

    await open();
    await typeHex('A1b2C3');
    expect(find.text('Save Preset'), findsOneWidget);
    await tester.tap(find.text('Save Preset'));
    await tester.pumpAndSettle();
    expect(result?.hexColor, 'A1B2C3');
    expect(result?.saveAsPreset, isTrue);
    expect(Prefs().annotationColors, contains('A1B2C3'));

    await open();
    await typeHex('FEDCBA');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(result?.hexColor, 'FEDCBA');
    expect(result?.saveAsPreset, isFalse);
    expect(Prefs().annotationColors, isNot(contains('FEDCBA')));
    expect(tester.takeException(), isNull);
  });
}
