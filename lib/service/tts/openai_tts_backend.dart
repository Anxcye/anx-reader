import 'dart:convert';
import 'dart:typed_data';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

/// Built-in 1-tap presets for popular OpenAI-compatible cloud & self-hosted
/// TTS servers (Kokoro-FastAPI, Speaches, Qwen3-TTS, SiliconFlow, OpenAI).
class OpenAiTtsPreset {
  const OpenAiTtsPreset({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.url,
    required this.model,
    required this.voice,
    this.requiresKey = true,
  });

  final String id;
  final String label;
  final String subtitle;
  final String url;
  final String model;
  final String voice;
  final bool requiresKey;

  static const List<OpenAiTtsPreset> presets = [
    OpenAiTtsPreset(
      id: 'openai',
      label: 'OpenAI 官方',
      subtitle: 'gpt-4o-mini-tts / tts-1',
      url: 'https://api.openai.com/v1/audio/speech',
      model: 'gpt-4o-mini-tts',
      voice: 'coral',
      requiresKey: true,
    ),
    OpenAiTtsPreset(
      id: 'kokoro_local',
      label: 'Kokoro-FastAPI（自建）',
      subtitle: 'CPU 即可高速运行 · 免 Key',
      url: 'http://127.0.0.1:8880/v1/audio/speech',
      model: 'kokoro',
      voice: 'zf_xiaoxiao',
      requiresKey: false,
    ),
    OpenAiTtsPreset(
      id: 'speaches_local',
      label: 'Speaches（自建）',
      subtitle: '本地语音网关 · 免 Key',
      url: 'http://127.0.0.1:8000/v1/audio/speech',
      model: 'speaches-ai/Kokoro-82M-v1.0-ONNX',
      voice: 'af_heart',
      requiresKey: false,
    ),
    OpenAiTtsPreset(
      id: 'siliconflow',
      label: '硅基流动 SiliconFlow',
      subtitle: 'CosyVoice2 / Fish Speech',
      url: 'https://api.siliconflow.cn/v1/audio/speech',
      model: 'FunAudioLLM/CosyVoice2-0.5B',
      voice: 'FunAudioLLM/CosyVoice2-0.5B:alex',
      requiresKey: true,
    ),
    OpenAiTtsPreset(
      id: 'qwen3_local',
      label: 'Qwen3-TTS / vLLM-Omni',
      subtitle: '自建 GPU 开源模型',
      url: 'http://127.0.0.1:8000/v1/audio/speech',
      model: 'Qwen/Qwen3-TTS-12Hz-1.7B-CustomVoice',
      voice: 'Vivian',
      requiresKey: false,
    ),
  ];
}

class OpenAiTtsProvider extends TtsServiceProvider {
  static final OpenAiTtsProvider _instance = OpenAiTtsProvider._internal();

  factory OpenAiTtsProvider() {
    return _instance;
  }

  OpenAiTtsProvider._internal();

  static const String _defaultUrl = 'https://api.openai.com/v1/audio/speech';
  static const String _defaultModel = 'gpt-4o-mini-tts';
  static const String _defaultVoice = 'alloy';

  @override
  TtsService get service => TtsService.openai;

  @override
  TtsProviderCategory get category => TtsProviderCategory.custom;

  @override
  String get tagline => 'OpenAI / Kokoro-FastAPI / Qwen3-TTS / 硅基流动';

  @override
  bool get isConfigured {
    final config = getConfig();
    final url = config['url']?.toString().trim() ?? '';
    final key = config['key']?.toString().trim() ?? '';
    if (url.isEmpty) return false;
    final isOfficialOpenAi = url.contains('api.openai.com');
    return !isOfficialOpenAi || key.isNotEmpty;
  }

  @override
  String getLabel(BuildContext context) =>
      L10n.of(context).settingsNarrateOpenAiTts;

  @override
  List<ConfigItem> getConfigItems(BuildContext context) {
    return [
      ConfigItem(
        key: 'tip',
        label: L10n.of(context).translateTip,
        type: ConfigItemType.tip,
        defaultValue:
            '兼容所有 /v1/audio/speech 接口（OpenAI、Kokoro-FastAPI、Speaches、Qwen3-TTS、Fish Speech、硅基流动等）。自建本地服务 API Key 可留空。',
        link: 'https://anx.anxcye.com/docs/tts/openai',
      ),
      ConfigItem(
        key: 'url',
        label: 'Endpoint URL',
        description: L10n.of(context).settingsNarrateOpenAiUrlDescription,
        type: ConfigItemType.text,
        defaultValue: _defaultUrl,
      ),
      ConfigItem(
        key: 'key',
        label: 'API Key（本地服务可留空）',
        description: L10n.of(context).settingsNarrateOpenAiKeyDescription,
        type: ConfigItemType.password,
        defaultValue: '',
      ),
      ConfigItem(
        key: 'model',
        label: 'Model',
        description: L10n.of(context).settingsNarrateOpenAiModelDescription,
        type: ConfigItemType.text,
        defaultValue: _defaultModel,
      ),
      ConfigItem(
        key: 'voice',
        label: 'Voice',
        description: L10n.of(context).settingsNarrateOpenAiVoiceDescription,
        type: ConfigItemType.text,
        defaultValue: _defaultVoice,
      ),
      ConfigItem(
        key: 'instructions',
        label: 'Instructions（可选，仅支持指令的模型生效）',
        description:
            L10n.of(context).settingsNarrateOpenAiInstructionsDescription,
        type: ConfigItemType.text,
        defaultValue: '',
      ),
    ];
  }

  @override
  Map<String, dynamic> getConfig() {
    final config = Prefs().getOnlineTtsConfig(serviceId);
    if (config.isEmpty) {
      return {
        'url': _defaultUrl,
        'key': '',
        'model': _defaultModel,
        'voice': _defaultVoice,
        'instructions': '',
      };
    }
    return {
      'url': config['url'] ?? _defaultUrl,
      'key': config['key'] ?? '',
      'model': config['model'] ?? _defaultModel,
      'voice': config['voice'] ?? _defaultVoice,
      'instructions': config['instructions'] ?? '',
    };
  }

  @override
  void saveConfig(Map<String, dynamic> config) {
    Prefs().saveOnlineTtsConfig(serviceId, config);
  }

  void applyPreset(OpenAiTtsPreset preset) {
    final current = Map<String, dynamic>.from(getConfig());
    current['url'] = preset.url;
    current['model'] = preset.model;
    current['voice'] = preset.voice;
    saveConfig(current);
    setSelectedVoice(preset.voice);
  }

  /// Pure helper for building the HTTP payload (unit-tested directly).
  static Map<String, dynamic> buildRequestPayload({
    required String model,
    required String voice,
    required String text,
    required double speed,
    String? instructions,
    String responseFormat = 'mp3',
  }) {
    final body = <String, dynamic>{
      'model': model,
      'voice': voice,
      'input': text,
      'speed': double.parse(speed.clamp(0.25, 4.0).toStringAsFixed(2)),
      'response_format': responseFormat,
    };
    final trimmedInstructions = instructions?.trim() ?? '';
    if (trimmedInstructions.isNotEmpty) {
      body['instructions'] = trimmedInstructions;
    }
    return body;
  }

  @override
  Future<TtsAudioChunk> synthesize(
    String text,
    String? voice,
    double rate,
    double pitch,
  ) async {
    final config = getConfig();
    final String url = config['url']?.toString().trim() ?? _defaultUrl;
    final String key = config['key']?.toString().trim() ?? '';
    final String model = config['model']?.toString().trim() ?? _defaultModel;
    final String resolvedVoice = resolveVoice(voice);

    if (url.isEmpty) {
      throw Exception('OpenAI 兼容 TTS 地址未配置');
    }
    if (url.contains('api.openai.com') && key.isEmpty) {
      throw Exception('OpenAI TTS config missing (key)');
    }

    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (key.isNotEmpty) 'Authorization': 'Bearer $key',
    };

    final payload = buildRequestPayload(
      model: model,
      voice: resolvedVoice,
      text: text,
      speed: rate,
      instructions: config['instructions']?.toString(),
    );

    final response = await http.post(
      Uri.parse(url),
      headers: headers,
      body: jsonEncode(payload),
    );

    if (response.statusCode == 200) {
      final bytes = response.bodyBytes;
      final mime = TtsAudioChunk.detectMimeType(
        bytes,
        headerContentType: response.headers['content-type'],
      );
      return TtsAudioChunk(bytes: bytes, mimeType: mime);
    }

    throw Exception(
        'OpenAI TTS failed: ${response.statusCode} ${response.body}');
  }

  @override
  Future<Uint8List> speak(
      String text, String? voice, double rate, double pitch) async {
    return (await synthesize(text, voice, rate, pitch)).bytes;
  }

  /// Attempts dynamic discovery from `/v1/audio/voices` (Kokoro-FastAPI,
  /// Speaches, etc.), falling back to curated default voices.
  @override
  Future<List<TtsVoice>> getVoices() async {
    final config = getConfig();
    final url = config['url']?.toString().trim() ?? _defaultUrl;
    final key = config['key']?.toString().trim() ?? '';

    if (url.isNotEmpty && !url.contains('api.openai.com')) {
      final discovered = await _tryFetchDynamicVoices(url, key);
      if (discovered.isNotEmpty) return discovered;
    }

    final configuredVoice = config['voice']?.toString().trim() ?? '';
    final defaults = <TtsVoice>[
      const TtsVoice(
          shortName: 'alloy',
          name: 'Alloy',
          locale: 'en-US',
          description: '平衡中性'),
      const TtsVoice(
          shortName: 'ash',
          name: 'Ash',
          locale: 'en-US',
          description: '沉稳清澈'),
      const TtsVoice(
          shortName: 'coral',
          name: 'Coral',
          locale: 'en-US',
          description: '温暖自然'),
      const TtsVoice(
          shortName: 'echo',
          name: 'Echo',
          locale: 'en-US',
          gender: 'Male',
          description: '柔和男声'),
      const TtsVoice(
          shortName: 'fable',
          name: 'Fable',
          locale: 'en-GB',
          description: '故事叙事'),
      const TtsVoice(
          shortName: 'nova',
          name: 'Nova',
          locale: 'en-US',
          gender: 'Female',
          description: '明快女声'),
      const TtsVoice(
          shortName: 'onyx',
          name: 'Onyx',
          locale: 'en-US',
          gender: 'Male',
          description: '低沉磁性'),
      const TtsVoice(
          shortName: 'sage',
          name: 'Sage',
          locale: 'en-US',
          gender: 'Female',
          description: '知性播讲'),
      const TtsVoice(
          shortName: 'shimmer',
          name: 'Shimmer',
          locale: 'en-US',
          gender: 'Female',
          description: '轻盈柔和'),
      const TtsVoice(
          shortName: 'zf_xiaoxiao',
          name: 'Kokoro 晓晓 (zf_xiaoxiao)',
          locale: 'zh-CN',
          gender: 'Female',
          description: 'Kokoro-FastAPI 中文女声'),
      const TtsVoice(
          shortName: 'zm_yunxi',
          name: 'Kokoro 云希 (zm_yunxi)',
          locale: 'zh-CN',
          gender: 'Male',
          description: 'Kokoro-FastAPI 中文男声'),
      const TtsVoice(
          shortName: 'af_heart',
          name: 'Kokoro Heart (af_heart)',
          locale: 'en-US',
          gender: 'Female',
          description: 'Kokoro-FastAPI 热门英文女声'),
    ];

    if (configuredVoice.isNotEmpty &&
        defaults.every((v) => v.shortName != configuredVoice)) {
      defaults.insert(
        0,
        TtsVoice(
          shortName: configuredVoice,
          name: configuredVoice,
          locale: 'zh-CN',
          description: '当前配置自定义音色',
        ),
      );
    }
    return defaults;
  }

  Future<List<TtsVoice>> _tryFetchDynamicVoices(
      String speechUrl, String apiKey) async {
    final candidates = <String>[
      if (speechUrl.endsWith('/audio/speech'))
        speechUrl.replaceFirst(RegExp(r'/audio/speech$'), '/audio/voices'),
      if (speechUrl.endsWith('/v1/audio/speech'))
        speechUrl.replaceFirst(RegExp(r'/v1/audio/speech$'), '/v1/voices'),
    ];

    for (final voiceUrl in candidates) {
      try {
        final response = await http
            .get(
              Uri.parse(voiceUrl),
              headers: {
                if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
                'Accept': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 4));

        if (response.statusCode != 200) continue;
        final parsed = parseDynamicVoicesJson(response.body);
        if (parsed.isNotEmpty) return parsed;
      } catch (_) {}
    }
    return const [];
  }

  /// Parses common `/v1/audio/voices` shapes (`{"voices": ["af_heart", ...]}`
  /// or `[{"id": "...", "name": "...", "locale": "..."}]`).
  static List<TtsVoice> parseDynamicVoicesJson(String rawBody) {
    try {
      final decoded = jsonDecode(rawBody);
      final List<dynamic> items;
      if (decoded is List) {
        items = decoded;
      } else if (decoded is Map && decoded['voices'] is List) {
        items = decoded['voices'] as List;
      } else if (decoded is Map && decoded['data'] is List) {
        items = decoded['data'] as List;
      } else {
        return const [];
      }

      final voices = <TtsVoice>[];
      for (final item in items) {
        if (item is String && item.trim().isNotEmpty) {
          final id = item.trim();
          voices.add(TtsVoice(
            shortName: id,
            name: id,
            locale: _inferLocaleFromVoiceId(id),
            gender: _inferGenderFromVoiceId(id),
          ));
        } else if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final id = (map['id'] ?? map['short_name'] ?? map['voice_id'] ?? map['name'] ?? '')
              .toString()
              .trim();
          if (id.isEmpty) continue;
          final name = (map['name'] ?? map['display_name'] ?? id).toString();
          final locale = (map['locale'] ?? map['language'] ?? _inferLocaleFromVoiceId(id))
              .toString();
          final gender = (map['gender'] ?? _inferGenderFromVoiceId(id)).toString();
          voices.add(TtsVoice(
            shortName: id,
            name: name,
            locale: locale,
            gender: gender,
            description: map['description']?.toString() ?? '',
            rawData: map,
          ));
        }
      }
      return voices;
    } catch (_) {
      return const [];
    }
  }

  static String _inferLocaleFromVoiceId(String id) {
    final lower = id.toLowerCase();
    if (lower.startsWith('zf_') || lower.startsWith('zm_') || lower.contains('zh')) {
      return 'zh-CN';
    }
    if (lower.startsWith('jf_') || lower.startsWith('jm_') || lower.contains('ja')) {
      return 'ja-JP';
    }
    if (lower.startsWith('bf_') || lower.startsWith('bm_')) {
      return 'en-GB';
    }
    if (lower.startsWith('af_') || lower.startsWith('am_')) {
      return 'en-US';
    }
    if (lower.startsWith('ff_')) return 'fr-FR';
    if (lower.startsWith('ef_') || lower.startsWith('em_')) return 'es-ES';
    return 'en-US';
  }

  static String _inferGenderFromVoiceId(String id) {
    final lower = id.toLowerCase();
    if (RegExp(r'^[a-z]f_').hasMatch(lower)) return 'Female';
    if (RegExp(r'^[a-z]m_').hasMatch(lower)) return 'Male';
    return '';
  }

  @override
  TtsVoice convertVoiceModel(dynamic voiceData) {
    if (voiceData is TtsVoice) return voiceData;
    if (voiceData is Map<String, dynamic>) {
      return TtsVoice.fromMap(voiceData);
    }
    return const TtsVoice(shortName: '', name: '', locale: '');
  }

  @override
  String getSelectedVoice() {
    final config = getConfig();
    final voice = config['voice']?.toString() ?? '';
    if (voice.isNotEmpty) return voice;
    return _defaultVoice;
  }

  @override
  void setSelectedVoice(String voice) {
    final config = getConfig();
    config['voice'] = voice;
    saveConfig(config);
  }
}
