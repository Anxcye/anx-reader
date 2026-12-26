import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/page/settings_page/search_engines.dart';
import 'package:anx_reader/enums/search_display_mode.dart';
import 'package:anx_reader/page/settings_page/appearance.dart';
import 'package:anx_reader/page/settings_page/narrate.dart';
import 'package:anx_reader/service/config/config_item.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_dialog.dart';
import 'package:anx_reader/widgets/common/reader_dropdown.dart';
import 'package:anx_reader/widgets/settings/service_config_form.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> host(
  WidgetTester t,
  Widget child, {
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  bool resizeToAvoidBottomInset = true,
  bool rtl = false,
  bool ink = false,
  bool highMaterial = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  await Prefs().initPrefs();
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: L10n.supportedLocales,
    localizationsDelegates: L10n.localizationsDelegates,
    theme: ThemeData(brightness: brightness),
    builder: (context, child) => ProviderScope(
      child: MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: ReaderComponentTheme(
          ink: ink,
          highMaterial: highMaterial,
          motion: false,
          child: rtl
              ? Directionality(textDirection: TextDirection.rtl, child: child!)
              : child!,
        ),
      ),
    ),
    home: Scaffold(
        resizeToAvoidBottomInset: resizeToAvoidBottomInset, body: child),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Narrate entry renders original dropdown in dark material',
      (t) async {
    await host(t, const NarrateSettings());
    final context = t.element(find.byType(NarrateSettings));
    final l10n = L10n.of(context);
    final picker = find.byType(ReaderDropdown<String>);
    expect(picker, findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    final trigger =
        find.descendant(of: picker, matching: find.byType(ui.AnxPress));
    await t.tap(trigger);
    await t.pumpAndSettle();
    for (final name in [
      l10n.settingsNarrateSystemTts,
      l10n.settingsNarrateAliyunTts,
      l10n.settingsNarrateAzureTts,
      l10n.settingsNarrateOpenAiTts,
    ]) {
      expect(
          find.byWidgetPredicate(
              (w) => w is ui.AnxChoiceRow && w.label == name),
          findsOneWidget);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(ui.AnxChoiceRow), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'service configuration selection preserves value, helper and callbacks',
      (t) async {
    Map<String, dynamic>? saved;
    await host(
      t,
      Padding(
        padding: const EdgeInsets.all(16),
        child: ServiceConfigForm(
          initialConfig: const {'mode': 'a'},
          configItems: [
            ConfigItem(
              key: 'mode',
              label: 'Service mode',
              description: 'Description retained',
              type: ConfigItemType.select,
              options: [
                {'value': 'a', 'label': 'First'},
                {'value': 'b', 'label': 'Second'},
              ],
            ),
          ],
          onConfigChanged: (value) => saved = Map.of(value),
        ),
      ),
      size: const Size(320, 568),
      textScale: 1.8,
      rtl: true,
      ink: true,
    );
    expect(find.text('Description retained'), findsOneWidget);
    expect(find.text('First'), findsOneWidget);
    final picker = find.byType(ui.AnxDropdown<String>);
    await t
        .tap(find.descendant(of: picker, matching: find.byType(ui.AnxPress)));
    await t.pumpAndSettle();
    await t.tap(find.text('Second'));
    await t.pumpAndSettle();
    expect(saved, {'mode': 'b'});
    expect(find.text('Second'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'long language list leaves outside dismissal space, explicit close and scroll',
      (t) async {
    await host(
      t,
      Builder(
          builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showLanguagePickerDialog(context),
                  child: const Text('Open'),
                ),
              )),
      size: const Size(320, 568),
      textScale: 1.6,
      rtl: true,
      highMaterial: false,
    );
    final context = t.element(find.byType(Scaffold));
    final cancelText = L10n.of(context).commonCancel;
    Future<void> open() async {
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
    }

    await open();
    final panel = find.byType(ReaderDialog);
    final before = t.getRect(panel);
    expect(before.top, greaterThan(32));
    expect(before.bottom, lessThan(536));
    expect(find.text(cancelText).hitTestable(), findsOneWidget);
    final last = find.text('فارسی');
    expect(last.hitTestable(), findsNothing);
    await t.drag(
        find.byType(SingleChildScrollView).last, const Offset(0, -1000));
    await t.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
    expect(find.text(cancelText).hitTestable(), findsOneWidget);
    await t.tap(find.text(cancelText));
    await t.pumpAndSettle();
    expect(panel, findsNothing);
    expect(Prefs().locale, isNull);
    await open();
    await t.tapAt(Offset(before.center.dx, before.top / 2));
    await t.pumpAndSettle();
    expect(panel, findsNothing);
    expect(Prefs().locale, isNull);
    await open();
    await t.drag(
        find.byType(SingleChildScrollView).last, const Offset(0, -1000));
    await t.pumpAndSettle();
    await t.tap(last);
    await t.pumpAndSettle();
    expect(Prefs().locale?.languageCode, 'fa');
    expect(t.takeException(), isNull);
  });

  testWidgets('disabled and keyboard navigation preserve controlled selection',
      (t) async {
    String? selected;
    await host(
        t,
        Center(
            child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const ReaderDropdown<String>(
              label: 'Disabled field',
              value: 'a',
              options: {'a': 'Unavailable'},
              onChanged: null,
            ),
            ReaderDropdown<String>(
              label: 'Active field',
              value: 'a',
              options: const {'a': 'Alpha', 'b': 'Bravo'},
              onChanged: (value) => selected = value,
            ),
          ]),
        )));
    final disabled = find.byType(ui.AnxDropdown<String>).first;
    await t
        .tap(find.descendant(of: disabled, matching: find.byType(ui.AnxPress)));
    await t.pumpAndSettle();
    expect(find.byType(ui.AnxChoiceRow), findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(find.byType(ui.AnxChoiceRow), findsNWidgets(2));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(selected, 'b');
    expect(find.byType(ui.AnxChoiceRow), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('RTL dropdown repositioned above an occluding keyboard',
      (t) async {
    String? picked;
    await host(
      t,
      Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ReaderDropdown<String>(
            label: 'Mode',
            value: 'a',
            options: const {'a': 'Alpha', 'b': 'Bravo', 'c': 'Charlie'},
            onChanged: (value) => picked = value,
          ),
        ),
      ),
      size: const Size(320, 450),
      rtl: true,
      resizeToAvoidBottomInset: false,
    );
    final context = t.element(find.byType(Scaffold));
    final closeLabel = MaterialLocalizations.of(context).closeButtonTooltip;
    await t.tap(find.descendant(
      of: find.byType(ui.AnxDropdown<String>),
      matching: find.byType(ui.AnxPress),
    ));
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 270);
    await t.pumpAndSettle();
    final closeButton = find.byWidgetPredicate(
      (w) => w is ui.AnxPress && w.label == closeLabel,
    );
    expect(closeButton.hitTestable(), findsOneWidget);
    expect(t.getRect(closeButton).bottom, lessThanOrEqualTo(450 - 270));
    await t.tap(closeButton);
    await t.pumpAndSettle();
    expect(picked, isNull);
    expect(find.byType(ui.AnxChoiceRow), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('search engine settings use new choices and persist both fields',
      (t) async {
    await host(t, const SearchEnginesSetting());
    final picker = find.byType(ReaderDropdown<String>);
    expect(picker, findsOneWidget);
    final choices =
        find.byWidgetPredicate((w) => w is ui.AnxChoiceRow && w.radio);
    expect(choices, findsNWidgets(SearchDisplayMode.values.length));
    final alternate = SearchDisplayMode.values
        .firstWhere((mode) => mode != Prefs().searchDisplayMode);
    final alternateIndex = SearchDisplayMode.values.indexOf(alternate);
    await t.tap(choices.at(alternateIndex));
    await t.pumpAndSettle();
    expect(Prefs().searchDisplayMode, alternate);
    await t
        .tap(find.descendant(of: picker, matching: find.byType(ui.AnxPress)));
    await t.pumpAndSettle();
    await t.tap(find.text('Google'));
    await t.pumpAndSettle();
    expect(Prefs().selectedSearchEngineId, 'google');
    expect(t.takeException(), isNull);
  });

  testWidgets('generic radio, checkbox and switch retain original config types',
      (t) async {
    Map<String, dynamic>? saved;
    await host(
        t,
        Padding(
          padding: const EdgeInsets.all(16),
          child: ServiceConfigForm(
            initialConfig: const {'radio': 1, 'check': false, 'toggle': false},
            configItems: [
              ConfigItem(
                  key: 'radio',
                  label: 'Radio',
                  type: ConfigItemType.radio,
                  options: [
                    {'label': 'One', 'value': 1},
                    {'label': 'Two', 'value': 2}
                  ]),
              ConfigItem(
                  key: 'check',
                  label: 'Checkbox',
                  description: 'A checkbox option',
                  type: ConfigItemType.checkbox),
              ConfigItem(
                  key: 'toggle',
                  label: 'Toggle',
                  description: 'A switch option',
                  type: ConfigItemType.toggle),
            ],
            onConfigChanged: (config) => saved = Map.of(config),
          ),
        ));
    await t.tap(find.text('Two'));
    await t.pumpAndSettle();
    await t.tap(find.text('Checkbox'));
    await t.pumpAndSettle();
    await t.tap(find.byType(ui.AnxSwitch));
    await t.pumpAndSettle();
    expect(saved, {'radio': 2, 'check': true, 'toggle': true});
    expect(find.text('A checkbox option'), findsOneWidget);
    expect(find.text('A switch option'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
