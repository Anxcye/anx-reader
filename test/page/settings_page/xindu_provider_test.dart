import 'dart:convert';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/models/ai_provider.dart';
import 'package:anx_reader/page/settings_page/ai_provider_list_page.dart';
import 'package:anx_reader/providers/ai_providers.dart';
import 'package:anx_reader/service/ai/langchain_ai_config.dart';
import 'package:anx_reader/service/ai/langchain_registry.dart';
import 'package:anx_reader/widgets/common/reader_component_theme.dart';
import 'package:anx_reader/widgets/common/reader_dropdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:langchain_core/chat_models.dart';
import 'package:langchain_core/prompts.dart';
import 'package:langchain_openai/langchain_openai.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const endpoint = 'https://xindu.xyz/v1/chat/completions';
  const registry = LangchainAiRegistry(null);
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  test('Xindu starts unconfigured and uses the OpenAI chat pipeline', () async {
    final providers = container.read(aiProvidersProvider);
    final xindu = providers.singleWhere((p) => p.id == 'xindu');
    expect(Prefs().selectedAiService, 'openai');
    expect(xindu.isBuiltin, isTrue);
    expect(xindu.hasValidKey, isFalse);
    expect(xindu.protocol, AiProtocol.openai);
    expect(xindu.url, endpoint);
    expect(xindu.model, 'gpt-6.3-astra');
    expect((await rootBundle.load(xindu.logoAsset!)).lengthInBytes, isPositive);

    final config = LangchainAiConfig.fromProvider(
      providerId: xindu.id,
      model: xindu.model,
      apiKey: 'test-key',
      url: xindu.url,
    );
    expect(config.baseUrl, 'https://xindu.xyz/v1');
    final pipeline = registry.resolveByProtocol(xindu.protocol, config);
    expect(pipeline.model, isA<ChatOpenAI>());
    expect(pipeline.model.defaultOptions.model, xindu.model);
  });

  test('both URL forms send the same authenticated chat request', () async {
    for (final url in ['https://xindu.xyz/v1', endpoint]) {
      final config = LangchainAiConfig.fromProvider(
          providerId: 'xindu',
          model: 'gpt-6.3-astra',
          apiKey: 'test-key',
          url: url);
      final result = await http.runWithClient(
        () => registry.resolve(config).model.invoke(
              PromptValue.chat([ChatMessage.humanText('Hello')]),
            ),
        () => MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.toString(), endpoint);
          expect(request.headers['Authorization'], 'Bearer test-key');
          expect(jsonDecode(request.body)['model'], 'gpt-6.3-astra');
          return http.Response(
              '{"id":"test","object":"chat.completion","created":1,'
              '"model":"gpt-6.3-astra","choices":[{"index":0,'
              '"message":{"role":"assistant","content":"OK"},"finish_reason":"stop"}]}',
              200,
              headers: {'content-type': 'application/json'});
        }),
      );
      expect(result.output.content, 'OK');
    }
  });

  test('existing provider lists and selections are left alone', () {
    const saved = AiProvider(
      id: 'custom',
      title: 'Local',
      url: 'http://localhost/v1',
      protocol: AiProtocol.openai,
    );
    Prefs().saveAiProviders([saved]);
    Prefs().selectedAiService = saved.id;
    expect(container.read(aiProvidersProvider), [saved]);
    expect(Prefs().selectedAiService, saved.id);
  });

  test('legacy Xindu settings require a non-blank API key', () {
    for (final key in ['', '   ']) {
      final config = LangchainAiConfig.fromPrefs(
          'xindu', {'url': endpoint, 'api_key': key, 'model': 'gpt-6.3-astra'});
      expect(() => registry.resolve(config), throwsArgumentError);
    }
  });

  testWidgets('the key link opens only Xindu and saving retains its logo',
      (tester) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final launched = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'launch');
      launched.add(call.arguments['url'] as String);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => ReaderComponentTheme(child: child!),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const AiProviderListPage(),
      ),
    ));
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(ListTile, 'Xindu');
    await tester.ensureVisible(tile);
    expect(
        find.descendant(of: tile, matching: find.byTooltip('Set as Default')),
        findsOneWidget);
    await tester.tap(find.descendant(of: tile, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xindu'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderDropdown<AiProtocol>), findsOneWidget);
    expect(launched, isEmpty);
    await tester.tap(find.text('Get API Key'));
    await tester.pumpAndSettle();
    expect(launched, ['https://xindu.xyz']);

    await tester.enterText(
        find.widgetWithText(TextField, endpoint), 'https://example.org/v1');
    await tester.pump();
    expect(find.text('Get API Key'), findsNothing);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved =
        container.read(aiProvidersProvider).singleWhere((p) => p.id == 'xindu');
    expect(saved.url, 'https://example.org/v1');
    expect(saved.logoAsset, 'assets/images/xindu.png');
    expect(saved.enabled, isFalse);
    expect(Prefs().selectedAiService, 'openai');
  });
}
