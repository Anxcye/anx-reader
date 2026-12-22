import 'dart:convert';
import 'dart:typed_data';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

/// Alibaba Cloud DashScope CosyVoice (v2 / v3) provider.
/// Single API Key setup (vastly simpler and far more natural than legacy Aliyun NLS).
class CosyVoiceTtsProvider extends TtsServiceProvider {
  static final CosyVoiceTtsProvider _instance =
      CosyVoiceTtsProvider._internal();

  factory CosyVoiceTtsProvider() => _instance;

  CosyVoiceTtsProvider._internal();

  static const String _defaultUrl =
      'https://dashscope.aliyuncs.com/api/v1/services/audio/tts/SpeechSynthesizer';
  static const String _defaultModel = 'cosyvoice-v3-flash';
  static const String _defaultVoice = 'longxiaochun_v2';

  @override
  TtsService get service => TtsService.cosyvoice;

  @override
  TtsProviderCategory get category => TtsProviderCategory.cloud;

  @override
  String get tagline => '阿里云百炼新一代大模型语音 · 单 Key 接入';

  @override
  bool get isConfigured {
    final cfg = getConfig();
    return cfg['key']?.toString().trim().isNotEmpty ?? false;
  }

  @override
  String getLabel(BuildContext context) => '阿里云 CosyVoice';

  @override
  List<ConfigItem> getConfigItems(BuildContext context) => [
        ConfigItem(
          key: 'tip',
          label: '使用说明',
          type: ConfigItemType.tip,
          defaultValue:
              '在阿里云百炼（DashScope）获取 API Key 即可使用新一代 CosyVoice 大模型语音，无需旧版 NLS 复杂签名；若使用专属 Workspace 域名可直接修改 Endpoint URL。',
          link: 'https://help.aliyun.com/zh/model-studio/cosyvoice-voice-list',
        ),
        ConfigItem(
          key: 'key',
          label: 'DashScope API Key',
          type: ConfigItemType.password,
          defaultValue: '',
        ),
        ConfigItem(
          key: 'model',
          label: 'Model',
          type: ConfigItemType.select,
          defaultValue: _defaultModel,
          options: const [
            {'label': 'cosyvoice-v3-flash（极速推荐）', 'value': 'cosyvoice-v3-flash'},
            {'label': 'cosyvoice-v2（高自然度）', 'value': 'cosyvoice-v2'},
            {'label': 'cosyvoice-v1', 'value': 'cosyvoice-v1'},
          ],
        ),
        ConfigItem(
          key: 'url',
          label: 'Endpoint URL',
          type: ConfigItemType.text,
          defaultValue: _defaultUrl,
        ),
      ];

  @override
  Map<String, dynamic> getConfig() {
    final cfg = Prefs().getOnlineTtsConfig(serviceId);
    return {
      'key': cfg['key'] ?? '',
      'model': cfg['model'] ?? _defaultModel,
      'url': cfg['url'] ?? _defaultUrl,
      'voice': cfg['voice'] ?? _defaultVoice,
    };
  }

  @override
  void saveConfig(Map<String, dynamic> config) {
    Prefs().saveOnlineTtsConfig(serviceId, config);
  }

  @override
  Future<TtsAudioChunk> synthesize(
    String text,
    String? voice,
    double rate,
    double pitch,
  ) async {
    final cfg = getConfig();
    final key = cfg['key']?.toString().trim() ?? '';
    final model = cfg['model']?.toString().trim() ?? _defaultModel;
    final url = cfg['url']?.toString().trim() ?? _defaultUrl;
    final resolvedVoice = resolveVoice(voice);

    if (key.isEmpty) {
      throw Exception('CosyVoice config missing (DashScope API Key)');
    }

    final response = await http.post(
      Uri.parse(url),
      headers: {
        'Authorization': 'Bearer $key',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': model,
        'input': {
          'text': text,
          'voice': resolvedVoice,
          'format': 'mp3',
          'sample_rate': 24000,
          'rate': double.parse(rate.clamp(0.5, 2.0).toStringAsFixed(2)),
          'pitch': double.parse(pitch.clamp(0.5, 2.0).toStringAsFixed(2)),
        },
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(
          'CosyVoice synthesis failed: ${response.statusCode} ${response.body}');
    }

    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (contentType.startsWith('audio/') ||
        contentType.contains('octet-stream')) {
      final bytes = response.bodyBytes;
      return TtsAudioChunk(
        bytes: bytes,
        mimeType: TtsAudioChunk.detectMimeType(
          bytes,
          headerContentType: contentType,
        ),
      );
    }

    // Some DashScope multimodal endpoints wrap an audio download URL or base64
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final audioUrl = json['output']?['audio']?['url']?.toString();
      if (audioUrl != null && audioUrl.isNotEmpty) {
        final audioRes = await http.get(Uri.parse(audioUrl));
        if (audioRes.statusCode == 200) {
          return TtsAudioChunk(
            bytes: audioRes.bodyBytes,
            mimeType: TtsAudioChunk.detectMimeType(
              audioRes.bodyBytes,
              headerContentType: audioRes.headers['content-type'],
            ),
          );
        }
      }
      final b64 = json['output']?['audio']?['data']?.toString();
      if (b64 != null && b64.isNotEmpty) {
        final bytes = base64Decode(b64);
        return TtsAudioChunk(
          bytes: bytes,
          mimeType: TtsAudioChunk.detectMimeType(bytes),
        );
      }
      throw Exception('CosyVoice error: ${json['message'] ?? response.body}');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('CosyVoice response parse failed: $e');
    }
  }

  @override
  Future<Uint8List> speak(
          String text, String? voice, double rate, double pitch) async =>
      (await synthesize(text, voice, rate, pitch)).bytes;

  @override
  Future<List<TtsVoice>> getVoices() async => const [
        TtsVoice(
          shortName: 'longxiaochun_v2',
          name: '龙小淳',
          locale: 'zh-CN',
          gender: 'Female',
          description: '知性温柔 · 通用听书首选',
        ),
        TtsVoice(
          shortName: 'longanyang',
          name: '龙安洋',
          locale: 'zh-CN',
          gender: 'Male',
          description: '清朗自然 · CosyVoice v3 推荐',
        ),
        TtsVoice(
          shortName: 'longcheng_v2',
          name: '龙橙',
          locale: 'zh-CN',
          gender: 'Male',
          description: '阳光男声 · 小说叙事',
        ),
        TtsVoice(
          shortName: 'longshu_v2',
          name: '龙书',
          locale: 'zh-CN',
          gender: 'Male',
          description: '沉稳说书人 · 历史/纪实',
        ),
        TtsVoice(
          shortName: 'longwan_v2',
          name: '龙婉',
          locale: 'zh-CN',
          gender: 'Female',
          description: '温婉柔和 · 散文/文学',
        ),
        TtsVoice(
          shortName: 'longlaotie_v2',
          name: '龙老铁（东北方言）',
          locale: 'zh-CN',
          gender: 'Male',
          description: '幽默东北方言播讲',
        ),
        TtsVoice(
          shortName: 'longyue_v2',
          name: '龙粤（粤语）',
          locale: 'yue-HK',
          gender: 'Female',
          description: '自然粤语女声',
        ),
        TtsVoice(
          shortName: 'loongbella_v2',
          name: 'Bella（英文）',
          locale: 'en-US',
          gender: 'Female',
          description: '自然流畅英文女声',
        ),
      ];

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
