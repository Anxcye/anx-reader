import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/external_dictionary.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/page/settings_page/translate.dart';
import 'package:anx_reader/service/dictionary/external_dictionary_service.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_dropdown.dart';
import 'package:anx_reader/widgets/context_menu/excerpt_menu.dart';
import 'package:anx_reader/widgets/icon_and_text.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Launcher {
  final queried = <String>[];
  final launched = <String>[];

  /// Deliberately false: on some Android-based ROMs canLaunchUrl() reports
  /// false for custom schemes even when the app is installed. lookups must
  /// launch without asking it.
  bool can = false;
  bool canThrow = false;
  bool success = true;
  bool throwOnLaunch = false;

  static const channel = MethodChannel('plugins.flutter.io/url_launcher');

  Future<Object?> handle(MethodCall call) async {
    final url = call.arguments['url'] as String;
    switch (call.method) {
      case 'canLaunch':
        queried.add(url);
        if (canThrow) throw PlatformException(code: 'synthetic');
        return can;
      case 'launch':
        launched.add(url);
        expect(call.arguments['useSafariVC'], isFalse);
        expect(call.arguments['useWebView'], isFalse);
        if (throwOnLaunch) throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
        return success;
      default:
        fail('Unexpected launcher channel method: ${call.method}');
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Launcher launcher;
  final copied = <String>[];
  var failClipboard = false;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    launcher = _Launcher();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_Launcher.channel, launcher.handle);
    copied.clear();
    failClipboard = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        if (failClipboard) throw PlatformException(code: 'synthetic clipboard');
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_Launcher.channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
  setUpAll(() async {
    await L10n.delegate.load(const Locale('en'));
  });

  test(
    'disabled or blank selection does not launch or touch clipboard',
    () async {
      expect(Prefs().externalDictionary, ExternalDictionary.none);
      expect(await ExternalDictionaryService.lookup('synthetic'), isFalse);
      Prefs().externalDictionary = ExternalDictionary.eudic;
      expect(await ExternalDictionaryService.lookup('   '), isFalse);
      expect(launcher.queried, isEmpty);
      expect(launcher.launched, isEmpty);
      expect(copied, isEmpty);
    },
  );

  test(
    'launch uses the configured allowlisted scheme and only selected text',
    () async {
      Prefs().externalDictionary = ExternalDictionary.eudicDe;
      const text = '  Wörter/词?x#%  ';
      expect(await ExternalDictionaryService.lookup(text), isTrue);
      expect(launcher.launched, hasLength(1));
      final uri = Uri.parse(launcher.launched.single);
      expect(uri.scheme, 'eudic-de');
      expect(uri.pathSegments, [text.trim()]);
      expect(uri.hasQuery, isFalse);
      expect(uri.hasFragment, isFalse);
      expect(copied, isEmpty);
    },
  );

  test('launches even when canLaunchUrl reports false', () async {
    Prefs().externalDictionary = ExternalDictionary.eudic;
    // A false canLaunch result must not block the actual launch attempt:
    // on some Android-based ROMs resolveActivity() cannot see installed
    // dictionary apps with custom schemes.
    launcher.can = false;
    expect(await ExternalDictionaryService.lookup('  eudic  '), isTrue);
    expect(launcher.queried, isEmpty);
    expect(launcher.launched, hasLength(1));
    final uri = Uri.parse(launcher.launched.single);
    expect(uri.scheme, 'eudic');
    // Tests run on the host (Linux), where AnxPlatform.isAndroid is false and
    // the full dictionary UI is requested. On Android the same code uses
    // /peek/ for the floating window.
    expect(uri.pathSegments, ['eudic']);
    expect(uri.host, anyOf('dict', 'peek'));
    expect(copied, isEmpty);
  });

  test('only a failed launch falls back to copying the text once', () async {
    Prefs().externalDictionary = ExternalDictionary.eudic;
    expect(await ExternalDictionaryService.lookup('  one  '), isTrue);
    expect(launcher.launched, hasLength(1));
    expect(copied, isEmpty);

    launcher.success = false;
    expect(await ExternalDictionaryService.lookup('two'), isFalse);
    expect(copied, ['two']);

    launcher.success = true;
    launcher.throwOnLaunch = true;
    expect(await ExternalDictionaryService.lookup('three'), isFalse);
    expect(copied, ['two', 'three']);

    launcher.throwOnLaunch = false;
    expect(await ExternalDictionaryService.lookup('..'), isFalse);
    expect(copied, ['two', 'three', '..']);
    expect(launcher.queried, isEmpty);

    launcher.success = false;
    failClipboard = true;
    expect(await ExternalDictionaryService.lookup('four'), isFalse);
    expect(copied, ['two', 'three', '..']);
  });

  Widget host(Widget child, {bool rtl = false, bool ink = false}) =>
      MaterialApp(
        navigatorKey: navigatorKey,
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: ThemeData.dark(),
        builder: (context, child) => ReaderComponentTheme(
          ink: ink,
          motion: false,
          child: AnxToast.wrap(
            context,
            rtl
                ? Directionality(
                    textDirection: TextDirection.rtl,
                    child: child!,
                  )
                : child!,
          ),
        ),
        home: Scaffold(body: child),
      );

  testWidgets(
    'actual translation settings persist choice in narrow dark RTL and ink',
    (tester) async {
      tester.view.physicalSize = const Size(350, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(const TranslateSetting(), rtl: true, ink: true),
      );
      await tester.pumpAndSettle();
      final picker = find.byType(ReaderDropdown<ExternalDictionary>);
      await tester.scrollUntilVisible(
        picker,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<ReaderDropdown<ExternalDictionary>>(picker).value,
        ExternalDictionary.none,
      );
      final press = find.descendant(
        of: picker,
        matching: find.byType(ui.AnxPress),
      );
      expect(press, findsOneWidget);
      expect(tester.getSemantics(press).label, contains('External Dictionary'));
      semantics.dispose();
      await tester.tap(press);
      await tester.pumpAndSettle();
      final choice = find.byWidgetPredicate(
        (w) => w is ui.AnxChoiceRow && w.label == 'German Assistant',
      );
      expect(choice, findsOneWidget);
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(Prefs().externalDictionary, ExternalDictionary.eudicDe);
      expect(
        (await SharedPreferences.getInstance()).getString('externalDictionary'),
        'eudicDe',
      );
      expect(launcher.queried, isEmpty);
      expect(copied, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('actual selection menu offers own glyph only when user opts in', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var closes = 0;
    Widget menu() => Column(
          children: [
            ExcerptMenu(
              annoCfi: 'synthetic',
              annoContent: 'synthetic selection',
              onClose: () => closes++,
              footnote: false,
              decoration: const BoxDecoration(),
              toggleTranslationMenu: () {},
              toggleReaderNoteMenu: ({bool? show}) {},
              toggleSearchMenu: ({bool? show, String? query}) {},
              openReaderNoteMenu: (_) async {},
              onNoteCreated: (_) {},
              axis: Axis.horizontal,
              reverse: false,
            ),
          ],
        );
    await tester.pumpWidget(host(menu()));
    await tester.pumpAndSettle();
    final action = find.byWidgetPredicate(
      (w) => w is IconAndText && w.text == 'Dictionary',
    );
    expect(action, findsNothing);
    Prefs().externalDictionary = ExternalDictionary.eudic;
    await tester.pumpWidget(host(menu()));
    await tester.pumpAndSettle();
    expect(action, findsOneWidget);
    final icon = tester.widget<IconAndText>(action).icon as ui.AnxLineIcon;
    expect(icon.glyph, ui.AnxGlyph.book);
    expect(launcher.launched, isEmpty);
    expect(copied, isEmpty);
    launcher.success = false;
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(closes, 1);
    expect(copied, ['synthetic selection']);
    expect(
      find.text('Could not open the dictionary app. Text copied to clipboard.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
