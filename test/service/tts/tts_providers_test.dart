import 'dart:typed_data';

import 'package:anx_reader/service/tts/local/tts_model_registry.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/openai_tts_backend.dart';
import 'package:anx_reader/service/tts/providers/custom_http_tts_backend.dart';
import 'package:anx_reader/service/tts/providers/edge_tts_backend.dart';
import 'package:anx_reader/service/tts/providers/minimax_tts_backend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TtsAudioChunk', () {
    test('encodes Float32 PCM into valid RIFF WAV with exact duration', () {
      final samples = Float32List(24000); // 1.0s at 24kHz
      samples[0] = 0.5;
      samples[1] = -0.5;
      final chunk = TtsAudioChunk.fromFloat32Pcm(
        samples: samples,
        sampleRate: 24000,
      );

      expect(chunk.mimeType, 'audio/wav');
      expect(chunk.duration, const Duration(milliseconds: 1000));
      expect(chunk.bytes.length, 44 + 24000 * 2);
      // RIFF header
      expect(String.fromCharCodes(chunk.bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(chunk.bytes.sublist(8, 12)), 'WAVE');
      expect(TtsAudioChunk.detectMimeType(chunk.bytes), 'audio/wav');
    });

    test('detects OGG, FLAC, and MP3 headers accurately', () {
      expect(
        TtsAudioChunk.detectMimeType(Uint8List.fromList([0x4F, 0x67, 0x67, 0x53])),
        'audio/ogg',
      );
      expect(
        TtsAudioChunk.detectMimeType(Uint8List.fromList([0x66, 0x4C, 0x61, 0x43])),
        'audio/flac',
      );
      expect(
        TtsAudioChunk.detectMimeType(Uint8List.fromList([0x49, 0x44, 0x33, 0x03])),
        'audio/mpeg',
      );
    });
  });

  group('OpenAiTtsProvider', () {
    test('includes standard speed and omits empty instructions', () {
      final payload = OpenAiTtsProvider.buildRequestPayload(
        model: 'kokoro',
        voice: 'zf_xiaoxiao',
        text: '测试朗读',
        speed: 1.25,
        instructions: '   ',
      );

      expect(payload['model'], 'kokoro');
      expect(payload['voice'], 'zf_xiaoxiao');
      expect(payload['speed'], 1.25);
      expect(payload.containsKey('instructions'), isFalse);
    });

    test('parses Kokoro-FastAPI string list and object voice responses', () {
      final listVoices = OpenAiTtsProvider.parseDynamicVoicesJson(
        '{"voices": ["zf_xiaoxiao", "zm_yunxi", "af_heart"]}',
      );
      expect(listVoices.length, 3);
      expect(listVoices[0].locale, 'zh-CN');
      expect(listVoices[0].gender, 'Female');
      expect(listVoices[1].gender, 'Male');
      expect(listVoices[2].locale, 'en-US');

      final objVoices = OpenAiTtsProvider.parseDynamicVoicesJson(
        '[{"id":"v1","name":"Narrator","locale":"zh-CN","gender":"Male"}]',
      );
      expect(objVoices.length, 1);
      expect(objVoices.first.name, 'Narrator');
    });
  });

  group('MiniMax & Custom HTTP & Edge helpers', () {
    test('MiniMax decodes hex audio cleanly', () {
      final bytes = MiniMaxTtsProvider.decodeHexAudio('4944330300');
      expect(bytes, Uint8List.fromList([0x49, 0x44, 0x33, 0x03, 0x00]));
    });

    test('Custom HTTP renders JSON-safe and URL-encoded template variables', () {
      final rendered = CustomHttpTtsProvider.renderTemplate(
        '{"text": {{text_json}}, "voice": "{{voice}}", "rate": {{rate}}}',
        text: '他说："你好"',
        voice: 'narrator',
        rate: 1.2,
        pitch: 1.0,
      );
      expect(rendered, r'{"text": "他说：\"你好\"", "voice": "narrator", "rate": 1.20}');
    });

    test('Edge Sec-MS-GEC token is 64-char uppercase SHA-256 hex', () {
      final token = EdgeTtsProvider.generateSecMsGec(
        nowUtc: DateTime.utc(2026, 6, 1, 12, 0, 0),
      );
      expect(token.length, 64);
      expect(RegExp(r'^[0-9A-F]{64}$').hasMatch(token), isTrue);
    });

    test('Kokoro v1.1 INT8 speaker IDs match k2-fsa verified indices', () {
      final spec = LocalTtsModelRegistry.byId(
        LocalTtsModelRegistry.kokoroMultiLangInt8Id,
      );
      final byName = {for (final v in spec.voices) v.name: v.shortName};
      expect(byName['Kokoro 温柔女声 (zf_001)'], '3');
      expect(byName['Kokoro 沉稳男声 (zm_009)'], '58');
      expect(byName['Kokoro Maple (EN-US)'], '0');
      expect(byName['Kokoro Vale (EN-GB)'], '2');
    });
  });
}
