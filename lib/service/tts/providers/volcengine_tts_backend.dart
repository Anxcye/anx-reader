import 'dart:convert';
import 'dart:typed_data';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

/// ByteDance Volcengine / Doubao Seed-TTS provider.
/// Widely considered top-tier for natural Chinese long-form audiobook narration.
class VolcengineTtsProvider extends TtsServiceProvider {
  static final VolcengineTtsProvider _instance =
      VolcengineTtsProvider._internal();

  factory VolcengineTtsProvider() => _instance;

  VolcengineTtsProvider._internal();

  static const String _defaultUrl =
      'https://openspeech.bytedance.com/api/v1/tts';
  static const String _defaultCluster = 'volcano_tts';
  static const String _defaultVoice = 'zh_female_cancan_mars_bigtts';
  static const _uuid = Uuid();

  @override
  TtsService get service => TtsService.volcengine;

  @override
  TtsProviderCategory get category => TtsProviderCategory.cloud;

  @override
  String get tagline => '中文有声书天花板 · 自然呼吸与叙事感';

  @override
  bool get isConfigured {
    final cfg = getConfig();
    return (cfg['appId']?.toString().trim().isNotEmpty ?? false) &&
        (cfg['accessToken']?.toString().trim().isNotEmpty ?? false);
  }

  @override
  String getLabel(BuildContext context) => '豆包语音 (火山引擎)';

  @override
  List<ConfigItem> getConfigItems(BuildContext context) => [
        ConfigItem(
          key: 'tip',
          label: '使用说明',
          type: ConfigItemType.tip,
          defaultValue:
              '在火山引擎控制台开通「豆包语音合成（大模型语音合成）」后，填入 AppID、Access Token 与 Cluster（大模型通常为 volcano_tts，声音复刻为 volcano_icl）。',
          link: 'https://www.volcengine.com/docs/6561/1257584',
        ),
        ConfigItem(
          key: 'appId',
          label: 'App ID',
          type: ConfigItemType.text,
          defaultValue: '',
        ),
        ConfigItem(
          key: 'accessToken',
          label: 'Access Token',
          type: ConfigItemType.password,
          defaultValue: '',
        ),
        ConfigItem(
          key: 'cluster',
          label: 'Cluster',
          description: '大模型语音合成默认 volcano_tts，复刻音色为 volcano_icl',
          type: ConfigItemType.text,
          defaultValue: _defaultCluster,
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
      'appId': cfg['appId'] ?? '',
      'accessToken': cfg['accessToken'] ?? '',
      'cluster': cfg['cluster'] ?? _defaultCluster,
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
    final appId = cfg['appId']?.toString().trim() ?? '';
    final token = cfg['accessToken']?.toString().trim() ?? '';
    final cluster = cfg['cluster']?.toString().trim() ?? _defaultCluster;
    final url = cfg['url']?.toString().trim() ?? _defaultUrl;
    final resolvedVoice = resolveVoice(voice);

    if (appId.isEmpty || token.isEmpty) {
      throw Exception('豆包语音 config missing (App ID / Access Token)');
    }

    final payload = {
      'app': {
        'appid': appId,
        'token': token,
        'cluster': cluster,
      },
      'user': {
        'uid': 'anx_reader_user',
      },
      'audio': {
        'voice_type': resolvedVoice,
        'encoding': 'mp3',
        'speed_ratio': double.parse(rate.clamp(0.5, 2.0).toStringAsFixed(2)),
        'volume_ratio': 1.0,
        'pitch_ratio': double.parse(pitch.clamp(0.5, 2.0).toStringAsFixed(2)),
      },
      'request': {
        'reqid': _uuid.v4(),
        'text': text,
        'text_type': 'plain',
        'operation': 'query',
      },
    };

    final response = await http.post(
      Uri.parse(url),
      headers: {
        // Volcengine v1 TTS requires semicolon separator: `Bearer;<token>`
        'Authorization': 'Bearer;$token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(payload),
    );

    if (response.statusCode != 200) {
      throw Exception(
          '豆包语音合成失败: ${response.statusCode} ${response.body}');
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final code = (body['code'] as num?)?.toInt() ?? -1;
    if (code != 3000) {
      throw Exception(
          '豆包语音返回错误 ($code): ${body['message'] ?? response.body}');
    }

    final b64 = body['data']?.toString() ?? '';
    if (b64.isEmpty) {
      throw Exception('豆包语音未返回音频数据');
    }

    final bytes = base64Decode(b64);
    final durationMs =
        int.tryParse(body['addition']?['duration']?.toString() ?? '');
    return TtsAudioChunk(
      bytes: bytes,
      mimeType: 'audio/mpeg',
      duration:
          durationMs != null ? Duration(milliseconds: durationMs) : null,
    );
  }

  @override
  Future<Uint8List> speak(
          String text, String? voice, double rate, double pitch) async =>
      (await synthesize(text, voice, rate, pitch)).bytes;

  @override
  Future<List<TtsVoice>> getVoices() async => const [
        TtsVoice(
          shortName: 'zh_female_cancan_mars_bigtts',
          name: '灿灿（大模型）',
          locale: 'zh-CN',
          gender: 'Female',
          description: '温润自然 · 通用长文首选',
        ),
        TtsVoice(
          shortName: 'zh_female_shuangkuaisisi_moon_bigtts',
          name: '爽快思思',
          locale: 'zh-CN',
          gender: 'Female',
          description: '清晰利落 · 非虚构/社科',
        ),
        TtsVoice(
          shortName: 'zh_male_wennuanahu_moon_bigtts',
          name: '温暖阿虎',
          locale: 'zh-CN',
          gender: 'Male',
          description: '温厚磁性 · 睡前听书',
        ),
        TtsVoice(
          shortName: 'zh_male_yuanboxiaoshu_moon_bigtts',
          name: '渊博小叔',
          locale: 'zh-CN',
          gender: 'Male',
          description: '沉稳有声书 · 历史/传记',
        ),
        TtsVoice(
          shortName: 'zh_male_yangguangqingnian_moon_bigtts',
          name: '阳光青年',
          locale: 'zh-CN',
          gender: 'Male',
          description: '自然轻快 · 小说/网文',
        ),
        TtsVoice(
          shortName: 'zh_female_tianmeixiaoyuan_moon_bigtts',
          name: '甜美小源',
          locale: 'zh-CN',
          gender: 'Female',
          description: '柔和舒缓 · 散文/言情',
        ),
        TtsVoice(
          shortName: 'zh_male_jieshuonansheng_mars_bigtts',
          name: '磁性解说男声',
          locale: 'zh-CN',
          gender: 'Male',
          description: '播讲叙事 · 悬疑/商业',
        ),
        TtsVoice(
          shortName: 'en_female_amanda_mars_bigtts',
          name: 'Amanda（英文）',
          locale: 'en-US',
          gender: 'Female',
          description: '自然美式英语播讲',
        ),
        TtsVoice(
          shortName: 'en_male_jackson_mars_bigtts',
          name: 'Jackson（英文）',
          locale: 'en-US',
          gender: 'Male',
          description: '沉稳英文有声书男声',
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
