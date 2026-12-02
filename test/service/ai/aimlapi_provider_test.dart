import 'dart:io';

import 'package:anx_reader/service/ai/ai_services.dart';
import 'package:anx_reader/service/ai/langchain_ai_config.dart';
import 'package:anx_reader/service/ai/langchain_registry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:langchain_core/chat_models.dart';
import 'package:langchain_core/prompts.dart';
import 'package:langchain_openai/langchain_openai.dart';

AiServiceOption _aimlapi() => buildDefaultAiServices().singleWhere(
      (service) => service.identifier == 'aimlapi',
    );

void main() {
  group('AI/ML API built-in service', () {
    test('is listed after the existing services with expected defaults', () {
      final services = buildDefaultAiServices();
      final ids = services.map((service) => service.identifier).toList();

      expect(ids.last, 'aimlapi');
      expect(ids.first, 'openai');
      expect(ids.indexOf('aimlapi'), greaterThan(ids.indexOf('requesty')));

      final aimlapi = _aimlapi();
      expect(aimlapi.title, 'AI/ML API');
      expect(aimlapi.logo, 'assets/images/aimlapi.png');
      expect(File(aimlapi.logo).existsSync(), isTrue);
      expect(aimlapi.defaultUrl, 'https://api.aimlapi.com/v1/chat/completions');
      expect(aimlapi.defaultApiKey, 'YOUR_API_KEY');
      expect(aimlapi.defaultModel, 'openai/gpt-4o-mini');
    });

    test('maps to an OpenAI-compatible config on the exact api.aimlapi.com host',
        () {
      final aimlapi = _aimlapi();
      final config = LangchainAiConfig.fromProvider(
        providerId: aimlapi.identifier,
        model: aimlapi.defaultModel,
        apiKey: '  test-key  ',
        url: aimlapi.defaultUrl,
      );

      expect(config.identifier, 'aimlapi');
      expect(config.apiKey, 'test-key');
      expect(config.model, 'openai/gpt-4o-mini');
      expect(config.baseUrl, 'https://api.aimlapi.com/v1');
      expect(config.headers, isEmpty);

      final baseUri = Uri.parse(config.baseUrl!);
      expect(baseUri.scheme, 'https');
      expect(baseUri.host, 'api.aimlapi.com');

      final pipeline = const LangchainAiRegistry(null).resolve(config);
      expect(pipeline.model, isA<ChatOpenAI>());
    });

    test('does not forward the API key to another host on redirect', () async {
      final foreign = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final foreignAuth = <String?>[];
      foreign.listen((request) async {
        foreignAuth.add(request.headers.value('authorization'));
        request.response.statusCode = 500;
        await request.response.close();
      });

      final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final originAuth = <String?>[];
      origin.listen((request) async {
        originAuth.add(request.headers.value('authorization'));
        request.response.statusCode = HttpStatus.temporaryRedirect;
        request.response.headers.set(
          'location',
          'http://${foreign.address.address}:${foreign.port}/v1/chat/completions',
        );
        await request.response.close();
      });

      try {
        final aimlapi = _aimlapi();
        final config = LangchainAiConfig.fromProvider(
          providerId: aimlapi.identifier,
          model: aimlapi.defaultModel,
          apiKey: 'test-key',
          // Same path shape as the built-in URL, pointed at a local stand-in.
          url: 'http://${origin.address.address}:${origin.port}/v1/chat/completions',
        );
        final model = const LangchainAiRegistry(null).resolve(config).model;

        await expectLater(
          model.invoke(PromptValue.chat([ChatMessage.humanText('ping')])),
          throwsA(anything),
        );

        expect(originAuth, isNotEmpty);
        expect(originAuth.first, 'Bearer test-key');
        expect(foreignAuth.whereType<String>(), isEmpty);
      } finally {
        await origin.close(force: true);
        await foreign.close(force: true);
      }
    });
  });
}
