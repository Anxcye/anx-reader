import 'dart:convert';
import 'dart:typed_data';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

/// Generic Legado / MultiTTS-style Custom HTTP TTS provider.
/// Supports arbitrary URL, Method, Headers JSON, and Body templates with
/// placeholders: `{{text}}`, `{{text_json}}`, `{{text_encoded}}`,
/// `{{voice}}`, `{{rate}}`, `{{pitch}}`.
class CustomHttpTtsProvider extends TtsServiceProvider {
  static final CustomHttpTtsProvider _instance =
      CustomHttpTtsProvider._internal();

  factory CustomHttpTtsProvider() => _instance;

  CustomHttpTtsProvider._internal();

  static const String _defaultVoice = 'default';

  @override
  TtsService get service => TtsService.customHttp;

  @override
  TtsProviderCategory get category => TtsProviderCategory.custom;

  @override
  String get tagline => '通用规则插槽 · 兼容 Legado / GPT-SoVITS / 任意接口';

  @override
  bool get isConfigured {
    final url = getConfig()['url']?.toString().trim() ?? '';
    return url.isNotEmpty;
  }

  @override
  String getLabel(BuildContext context) => '自定义 HTTP TTS';

  @override
  List<ConfigItem> getConfigItems(BuildContext context) => [
        ConfigItem(
          key: 'tip',
          label: '模板变量说明',
          type: ConfigItemType.tip,
          defaultValue:
              'URL 与 Body 支持变量：{{text}}、{{text_json}}（JSON 安全转义）、{{text_encoded}}（URL 编码）、{{voice}}、{{rate}}、{{pitch}}。返回音频二进制或通过 JSON 音频路径提取 Base64。',
        ),
        ConfigItem(
          key: 'url',
          label: 'Request URL',
          description: '例如 http://127.0.0.1:9880/tts?text={{text_encoded}}',
          type: ConfigItemType.text,
          defaultValue: '',
        ),
        ConfigItem(
          key: 'method',
          label: 'HTTP Method',
          type: ConfigItemType.select,
          defaultValue: 'POST',
          options: const [
            {'label': 'POST', 'value': 'POST'},
            {'label': 'GET', 'value': 'GET'},
          ],
        ),
        ConfigItem(
          key: 'headers',
          label: 'Headers (JSON)',
          description: '例如 {"Content-Type": "application/json", "Authorization": "Bearer xxx"}',
          type: ConfigItemType.text,
          defaultValue: '{"Content-Type": "application/json"}',
        ),
        ConfigItem(
          key: 'body',
          label: 'Body 模板（POST 时生效）',
          description: '例如 {"text": {{text_json}}, "voice": "{{voice}}", "speed": {{rate}}}',
          type: ConfigItemType.text,
          defaultValue:
              '{"text": {{text_json}}, "voice": "{{voice}}", "speed": {{rate}}}',
        ),
        ConfigItem(
          key: 'voices',
          label: '自定义音色列表（逗号分隔，支持 id:显示名）',
          description: '例如 narrator:默认播讲,female1:温柔女声',
          type: ConfigItemType.text,
          defaultValue: 'default:默认音色',
        ),
        ConfigItem(
          key: 'responseAudioPath',
          label: 'JSON Base64 音频字段路径（可选）',
          description: '直接返回音频二进制请留空；若返回 JSON 如 {"data":{"audio":"..."}} 则填 data.audio',
          type: ConfigItemType.text,
          defaultValue: '',
        ),
      ];

  @override
  Map<String, dynamic> getConfig() {
    final cfg = Prefs().getOnlineTtsConfig(serviceId);
    return {
      'url': cfg['url'] ?? '',
      'method': cfg['method'] ?? 'POST',
      'headers': cfg['headers'] ?? '{"Content-Type": "application/json"}',
      'body': cfg['body'] ??
          '{"text": {{text_json}}, "voice": "{{voice}}", "speed": {{rate}}}',
      'voices': cfg['voices'] ?? 'default:默认音色',
      'responseAudioPath': cfg['responseAudioPath'] ?? '',
      'voice': cfg['voice'] ?? _defaultVoice,
    };
  }

  @override
  void saveConfig(Map<String, dynamic> config) {
    Prefs().saveOnlineTtsConfig(serviceId, config);
  }

  static String renderTemplate(
    String template, {
    required String text,
    required String voice,
    required double rate,
    required double pitch,
  }) {
    return template
        .replaceAll('{{text_json}}', jsonEncode(text))
        .replaceAll('{{text_encoded}}', Uri.encodeQueryComponent(text))
        .replaceAll('{{text}}', text)
        .replaceAll('{{voice}}', voice)
        .replaceAll('{{rate}}', rate.toStringAsFixed(2))
        .replaceAll('{{pitch}}', pitch.toStringAsFixed(2));
  }

  static dynamic _readJsonPath(dynamic root, String dotPath) {
    var current = root;
    for (final segment in dotPath.split('.')) {
      if (segment.isEmpty) continue;
      if (current is Map && current.containsKey(segment)) {
        current = current[segment];
      } else {
        return null;
      }
    }
    return current;
  }

  @override
  Future<TtsAudioChunk> synthesize(
    String text,
    String? voice,
    double rate,
    double pitch,
  ) async {
    final cfg = getConfig();
    final urlTemplate = cfg['url']?.toString().trim() ?? '';
    if (urlTemplate.isEmpty) {
      throw Exception('自定义 HTTP TTS config missing (URL)');
    }

    final resolvedVoice = resolveVoice(voice);
    final method = (cfg['method']?.toString().trim().toUpperCase() ?? 'POST');
    final renderedUrl = renderTemplate(
      urlTemplate,
      text: text,
      voice: resolvedVoice,
      rate: rate,
      pitch: pitch,
    );

    final headers = <String, String>{};
    final rawHeaders = cfg['headers']?.toString().trim() ?? '';
    if (rawHeaders.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawHeaders);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            headers[entry.key.toString()] = entry.value.toString();
          }
        }
      } catch (e) {
        throw Exception('Headers JSON 格式错误: $e');
      }
    }

    final uri = Uri.parse(renderedUrl);
    final http.Response response;
    if (method == 'GET') {
      response = await http.get(uri, headers: headers);
    } else {
      final bodyTemplate = cfg['body']?.toString() ?? '';
      final renderedBody = renderTemplate(
        bodyTemplate,
        text: text,
        voice: resolvedVoice,
        rate: rate,
        pitch: pitch,
      );
      response = await http.post(uri, headers: headers, body: renderedBody);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
          'Custom HTTP TTS failed: ${response.statusCode} ${response.body}');
    }

    final audioPath = cfg['responseAudioPath']?.toString().trim() ?? '';
    if (audioPath.isNotEmpty) {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final value = _readJsonPath(decoded, audioPath)?.toString() ?? '';
      if (value.isEmpty) {
        throw Exception('Custom HTTP TTS JSON 路径 "$audioPath" 未找到音频数据');
      }
      final cleaned =
          value.contains(',') ? value.substring(value.indexOf(',') + 1) : value;
      final bytes = base64Decode(cleaned.trim());
      return TtsAudioChunk(
        bytes: bytes,
        mimeType: TtsAudioChunk.detectMimeType(bytes),
      );
    }

    final bytes = response.bodyBytes;
    return TtsAudioChunk(
      bytes: bytes,
      mimeType: TtsAudioChunk.detectMimeType(
        bytes,
        headerContentType: response.headers['content-type'],
      ),
    );
  }

  @override
  Future<Uint8List> speak(
          String text, String? voice, double rate, double pitch) async =>
      (await synthesize(text, voice, rate, pitch)).bytes;

  @override
  Future<List<TtsVoice>> getVoices() async {
    final raw = getConfig()['voices']?.toString().trim() ?? '';
    if (raw.isEmpty) {
      return const [
        TtsVoice(
          shortName: _defaultVoice,
          name: '默认音色',
          locale: 'zh-CN',
        ),
      ];
    }

    final tokens = raw
        .split(RegExp(r'[,;\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    final result = <TtsVoice>[];
    for (final token in tokens) {
      final idx = token.indexOf(':');
      if (idx > 0 && idx < token.length - 1) {
        result.add(TtsVoice(
          shortName: token.substring(0, idx).trim(),
          name: token.substring(idx + 1).trim(),
          locale: 'zh-CN',
        ));
      } else {
        result.add(TtsVoice(
          shortName: token,
          name: token,
          locale: 'zh-CN',
        ));
      }
    }
    return result.isEmpty
        ? const [
            TtsVoice(
              shortName: _defaultVoice,
              name: '默认音色',
              locale: 'zh-CN',
            ),
          ]
        : result;
  }

  @override
  TtsVoice convertVoiceModel(dynamic voiceData) {
    if (voiceData is TtsVoice) return voiceData;
    if (voiceData is Map<String, dynamic>) return TtsVoice.fromMap(voiceData);
    return const TtsVoice(shortName: '', name: '', locale: '');
  }

  @override
  String getSelectedVoice() {
    final voice = getConfig()['voice']?.toString() ?? '';
    return voice.isNotEmpty ? voice : _defaultVoice;
  }

  @override
  void setSelectedVoice(String voice) {
    final cfg = getConfig();
    cfg['voice'] = voice;
    saveConfig(cfg);
  }
}
