import 'package:anx_reader/page/home_page/ai_page.dart';
import 'dart:io';
import 'dart:ui' as dart_ui;

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart' show navigatorKey;
import 'package:anx_reader/models/ai_provider.dart';
import 'package:anx_reader/providers/ai_chat.dart';
import 'package:anx_reader/providers/ai_providers.dart';
import 'package:anx_reader/utils/ai_reasoning_parser.dart';
import 'package:anx_reader/widgets/ai/ai_chat_stream.dart';
import 'package:anx_reader/widgets/ai/chat_controls.dart';
import 'package:anx_reader/widgets/common/reader_sheet.dart';
import 'package:anx_reader_ui/anx_ui.dart' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:langchain_core/chat_models.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SyntheticChat extends AiChat {
  @override
  Future<List<ChatMessage>> build() async => [
        ChatMessage.humanText('Summarize the chapter in two sentences.'),
        ChatMessage.ai(
            'The author describes how careful observation can change our understanding of familiar places. It is a reflection on curiosity and attention.'),
      ];
}

class _SyntheticProviders extends AiProviders {
  @override
  List<AiProvider> build() => [
        const AiProvider(
            id: 'sample',
            title: 'Sample provider',
            url: 'https://example.invalid',
            protocol: AiProtocol.openai,
            model: 'example-model'),
      ];
}

class _TempPaths extends PathProviderPlatform {
  _TempPaths(this.root);
  final String root;
  @override
  Future<String> getApplicationCachePath() async => root;
}

const _captureDirectory = String.fromEnvironment('ANX_AI_CAPTURE_DIR');
bool _fontsLoaded = false;

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  if (_captureDirectory.isEmpty) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = await image.toByteData(format: dart_ui.ImageByteFormat.png);
      Directory(_captureDirectory).createSync(recursive: true);
      File('$_captureDirectory/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  for (final (display, dark) in [
    (ui.Display.liquid, false),
    (ui.Display.liquid, true),
    (ui.Display.soft, false),
    (ui.Display.soft, true),
    (ui.Display.ink, false),
    (ui.Display.ink, true),
  ]) {
    testWidgets('reader chat surface follows $display dark=$dark',
        (tester) async {
      if (_captureDirectory.isNotEmpty && !_fontsLoaded) {
        await tester.runAsync(() async {
          for (final family in [
            'AnxTestSans',
            'AnxSans',
            'packages/anx_reader_ui/AnxSans'
          ]) {
            final loader = FontLoader(family)
              ..addFont(
                  rootBundle.load('packages/anx_reader_ui/assets/Sans.ttf'));
            await loader.load();
          }
        });
        _fontsLoaded = true;
      }
      final root = Directory.systemTemp.createTempSync('anx-ai-material');
      final savedPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TempPaths(root.path);
      addTearDown(() {
        PathProviderPlatform.instance = savedPaths;
        root.deleteSync(recursive: true);
        tester.view.reset();
      });
      SharedPreferences.setMockInitialValues({});
      await Prefs().initPrefs();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      final capture = GlobalKey();
      final theme = ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        fontFamily: _captureDirectory.isEmpty ? null : 'AnxTestSans',
      );
      await tester.pumpWidget(RepaintBoundary(
        key: capture,
        child: ProviderScope(
          overrides: [
            aiChatProvider.overrideWith(_SyntheticChat.new),
            aiProvidersProvider.overrideWith(_SyntheticProviders.new),
          ],
          child: MaterialApp(
            navigatorKey: navigatorKey,
            debugShowCheckedModeBanner: false,
            theme: theme,
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            builder: (context, child) => ui.AnxTheme(
              display: display,
              dark: dark,
              motion: false,
              accentColor:
                  dark ? const Color(0xff9cafff) : const Color(0xff344cec),
              child: child!,
            ),
            home: Scaffold(
              body: ColoredBox(
                color: const Color(0xffe6d8bd),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      Builder(builder: (context) {
                        return TextButton(
                          onPressed: () => showReaderSheet<void>(
                            context: context,
                            initialHeight: .8,
                            liquidScrimOpacity: .15,
                            fill: true,
                            minFillHeight: 160,
                            builder: (_) => const AiChatStream(onSheet: true),
                          ),
                          child: const Text('Open AI'),
                        );
                      }),
                      Expanded(
                        child: Text(
                          List.filled(15,
                                  'A passage from a fictional book, for testing only. ')
                              .join(),
                          style: const TextStyle(
                              color: Color(0xff40392c),
                              fontSize: 16,
                              height: 1.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open AI'));
      await tester.pumpAndSettle();

      final chat = find.byType(AiChatStream);
      final chatContext = tester.element(chat);
      final s = ui.AnxTheme.of(chatContext);
      final scaffold = tester.widget<Scaffold>(
          find.descendant(of: chat, matching: find.byType(Scaffold)).first);
      expect(scaffold.backgroundColor, Colors.transparent);
      expect(s.dark, dark && display != ui.Display.ink);
      final surfaces = find.byType(ui.AnxOverlaySurface);
      expect(surfaces, findsOneWidget);
      final material = find
          .descendant(
              of: surfaces, matching: find.byType(ui.AnxMaterialBackdrop))
          .first;
      expect(ui.AnxMaterial.of(tester.element(material)) == ui.AnxOptics.solid,
          display != ui.Display.liquid);

      final surfaceContainer =
          find.descendant(of: surfaces, matching: find.byType(Container)).first;
      final decoration = tester.widget<Container>(surfaceContainer).decoration!
          as BoxDecoration;
      if (s.liquid) {
        expect(decoration.color, isNull);
        expect(
            (decoration.gradient! as LinearGradient)
                .colors
                .every((c) => c.a < 1),
            isTrue);
      } else {
        expect(decoration.color, s.panel);
        expect(decoration.gradient, isNull);
      }

      final scrim = tester.widget<ModalBarrier>(find
          .descendant(
              of: find.byType(ui.AnxSheetLayer),
              matching: find.byType(ModalBarrier))
          .first);
      expect(
          scrim.color!.a,
          closeTo(
              s.ink
                  ? 0x24 / 255
                  : s.liquid
                      ? .15
                      : .34,
              .01));

      for (final (key, isUser) in [
        ('aiChatBubble-0', true),
        ('aiChatBubble-1', false),
        ('aiChatComposer', false),
      ]) {
        final box = tester.widget<Container>(find.byKey(ValueKey(key)));
        final style = box.decoration! as BoxDecoration;
        expect(style.color, chatCardColor(s, isUser: isUser));
        expect(style.border, Border.all(color: s.line));
        expect(style.color!.a, s.liquid ? lessThan(1) : 1);
      }
      final composerContext =
          tester.element(find.byKey(const ValueKey('aiChatComposer')));
      expect(Theme.of(composerContext).colorScheme.onSurface, s.text);
      expect(tester.takeException(), isNull);
      await _capture(
          tester, capture, '${display.name}-${dark ? 'dark' : 'light'}');

      final copyAction = find.ancestor(
          of: find.text('Copy'), matching: find.byType(TextButton));
      final button = tester.widget<TextButton>(copyAction);
      final buttonContext = tester.element(copyAction);
      final foreground = TextButtonTheme.of(buttonContext)
              .style
              ?.foregroundColor
              ?.resolve({}) ??
          button.defaultStyleOf(buttonContext).foregroundColor!.resolve({});
      expect(foreground, s.accent);

      // The production service maps request errors into ordinary assistant
      // messages. Render that exact message path without calling a provider.
      final container = ProviderScope.containerOf(chatContext);
      container.read(aiChatProvider.notifier).restore([
        ChatMessage.humanText('Summarize the chapter in two sentences.'),
        assistantMessageFromDisplayContent(
            'Error: 503 Service unavailable (simulated).'),
      ]);
      await tester.pumpAndSettle();
      final errorBubble = find.byKey(const ValueKey('aiChatBubble-1'));
      expect(
          (tester.widget<Container>(errorBubble).decoration! as BoxDecoration)
              .color,
          chatCardColor(s));
      expect(find.textContaining('503', findRichText: true), findsWidgets);
      expect(tester.takeException(), isNull);
      if (display == ui.Display.liquid && !dark) {
        await _capture(tester, capture, 'liquid-light-synthetic-error');
      }
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(chat, findsNothing);

      tester.view.padding = const FakeViewPadding(bottom: 34);
      showHomeAiSheet(navigatorKey.currentContext!);
      await tester.pumpAndSettle();
      expect(surfaces, findsOneWidget);
      final homeChat = tester.widget<Scaffold>(
          find.descendant(of: chat, matching: find.byType(Scaffold)).first);
      expect(homeChat.backgroundColor, Colors.transparent);
      await _capture(
          tester, capture, 'home-${display.name}-${dark ? 'dark' : 'light'}');
      expect(tester.getBottomLeft(find.byType(ChatComposer)).dy,
          lessThanOrEqualTo(810));
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(chat, findsNothing);

      // The same chat used by the navigation rail and split view paints its own
      // opaque canvas rather than showing the reader through a bare Scaffold.
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const AiChatStream()),
      );
      await tester.pumpAndSettle();
      final standalone = tester.widget<Scaffold>(
          find.descendant(of: chat, matching: find.byType(Scaffold)).first);
      expect(standalone.backgroundColor,
          ui.AnxTheme.of(tester.element(chat)).canvas);
      expect(standalone.backgroundColor!.a, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
