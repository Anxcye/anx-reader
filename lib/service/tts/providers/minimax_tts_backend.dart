import 'dart:convert';
import 'dart:typed_data';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

/// MiniMax Speech-02 / T2A v2 provider.
/// Strong emotional storytelling & bilingual CN/EN audiobook quality.
class MiniMaxTtsProvider extends TtsServiceProvider {
  static final MiniMaxTtsProvider _instance = MiniMaxTtsProvider._internal();

  factory MiniMaxTtsProvider() => _instance;

  MiniMaxTtsProvider._internal();

  static const String _defaultUrl = 'https://api.minimaxi.com/v1/t2a_v2';
  static const String _defaultModel = 'speech-02-turbo';
  static const String _defaultVoice = 'male-qn-qingse';

  @override
  TtsService get service => TtsService.minimax;

  @override
  TtsProviderCategory get category => TtsProviderCategory.cloud;

  @override
  String get tagline => 'Speech-02 情感叙事 · 中英双语顶级表现力';

  @override
  bool get isConfigured {
    final cfg = getConfig();
    return cfg['key']?.toString().trim().isNotEmpty ?? false;
  }

  @override
  String getLabel(BuildContext context) => 'MiniMax Speech';

  @override
  List<ConfigItem> getConfigItems(BuildContext context) => [
        ConfigItem(
          key: 'tip',
          label: '使用说明',
          type: ConfigItemType.tip,
          defaultValue:
              '填入 MiniMax API Key 即可使用 Speech-02（国内推荐 api.minimaxi.com，海外推荐 api.minimax.io）。旧版账号如需 GroupId 可选填。',
          link: 'https://platform.minimaxi.com/document/T2A%20V2',
        ),
        ConfigItem(
          key: 'url',
          label: 'Endpoint',
          type: ConfigItemType.select,
          defaultValue: _defaultUrl,
          options: const [
            {
              'label': '国内节点 (api.minimaxi.com)',
              'value': 'https://api.minimaxi.com/v1/t2a_v2',
            },
            {
              'label': '国际节点 (api.minimax.io)',
              'value': 'https://api.minimax.io/v1/t2a_v2',
            },
          ],
        ),
        ConfigItem(
          key: 'key',
          label: 'API Key',
          type: ConfigItemType.password,
          defaultValue: '',
        ),
        ConfigItem(
          key: 'groupId',
          label: 'Group ID（可选）',
          type: ConfigItemType.text,
          defaultValue: '',
        ),
        ConfigItem(
          key: 'model',
          label: 'Model',
          type: ConfigItemType.select,
          defaultValue: _defaultModel,
          options: const [
            {'label': 'speech-02-turbo（高速推荐）', 'value': 'speech-02-turbo'},
            {'label': 'speech-02-hd（极致音质）', 'value': 'speech-02-hd'},
            {'label': 'speech-2.6-turbo', 'value': 'speech-2.6-turbo'},
            {'label': 'speech-2.6-hd', 'value': 'speech-2.6-hd'},
          ],
        ),
      ];

  @override
  Map<String, dynamic> getConfig() {
    final cfg = Prefs().getOnlineTtsConfig(serviceId);
    return {
      'url': cfg['url'] ?? _defaultUrl,
      'key': cfg['key'] ?? '',
      'groupId': cfg['groupId'] ?? '',
      'model': cfg['model'] ?? _defaultModel,
      'voice': cfg['voice'] ?? _defaultVoice,
    };
  }

  @override
  void saveConfig(Map<String, dynamic> config) {
    Prefs().saveOnlineTtsConfig(serviceId, config);
  }

  static Uint8List decodeHexAudio(String hex) {
    final clean = hex.trim();
    if (clean.isEmpty || clean.length.isOdd) return Uint8List(0);
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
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
    final groupId = cfg['groupId']?.toString().trim() ?? '';
    final baseUrl = cfg['url']?.toString().trim() ?? _defaultUrl;
    final model = cfg['model']?.toString().trim() ?? _defaultModel;
    final resolvedVoice = resolveVoice(voice);

    if (key.isEmpty) {
      throw Exception('MiniMax TTS config missing (API Key)');
    }

    final uri = groupId.isNotEmpty
        ? Uri.parse('$baseUrl?GroupId=${Uri.encodeQueryComponent(groupId)}')
        : Uri.parse(baseUrl);

    final pitchInt = ((pitch - 1.0) * 12).round().clamp(-12, 12);

    final response = await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer $key',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': model,
        'text': text,
        'stream': false,
        'output_format': 'hex',
        'voice_setting': {
          'voice_id': resolvedVoice,
          'speed': double.parse(rate.clamp(0.5, 2.0).toStringAsFixed(2)),
          'vol': 1.0,
          'pitch': pitchInt,
        },
        'audio_setting': {
          'sample_rate': 32000,
          'bitrate': 128000,
          'format': 'mp3',
          'channel': 1,
        },
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('MiniMax TTS failed: ${response.statusCode} ${response.body}');
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final statusCode = (body['base_resp']?['status_code'] as num?)?.toInt() ?? 0;
    if (statusCode != 0) {
      throw Exception(
          'MiniMax TTS error ($statusCode): ${body['base_resp']?['status_msg']}');
    }

    final hexAudio = body['data']?['audio']?.toString() ?? '';
    final bytes = decodeHexAudio(hexAudio);
    if (bytes.isEmpty) {
      throw Exception('MiniMax TTS returned empty audio');
    }

    final audioLengthMs =
        (body['extra_info']?['audio_length'] as num?)?.toInt();
    return TtsAudioChunk(
      bytes: bytes,
      mimeType: 'audio/mpeg',
      duration: audioLengthMs != null && audioLengthMs > 0
          ? Duration(milliseconds: audioLengthMs)
          : null,
    );
  }

  @override
  Future<Uint8List> speak(
          String text, String? voice, double rate, double pitch) async =>
      (await synthesize(text, voice, rate, pitch)).bytes;

  @override
  Future<List<TtsVoice>> getVoices() async => const [
        TtsVoice(
          shortName: 'male-qn-qingse',
          name: '青涩青年',
          locale: 'zh-CN',
          gender: 'Male',
          description: '自然清朗 · 适合小说叙事',
        ),
        TtsVoice(
          shortName: 'male-qn-jingying',
          name: '精英青年',
          locale: 'zh-CN',
          gender: 'Male',
          description: '干练沉稳 · 商业/技术书籍',
        ),
        TtsVoice(
          shortName: 'female-shaonv',
          name: '少女音色',
          locale: 'zh-CN',
          gender: 'Female',
          description: '清甜生动 · 轻小说/散文',
        ),
        TtsVoice(
          shortName: 'female-yujie',
          name: '御姐音色',
          locale: 'zh-CN',
          gender: 'Female',
          description: '从容大气 · 传记/文学',
        ),
        TtsVoice(
          shortName: 'female-chengshu',
          name: '成熟女性',
          locale: 'zh-CN',
          gender: 'Female',
          description: '温婉耐听 · 睡前听书',
        ),
        TtsVoice(
          shortName: 'presenter_male',
          name: '男性主持人',
          locale: 'zh-CN',
          gender: 'Male',
          description: '播音腔 · 社科/纪实',
        ),
        TtsVoice(
          shortName: 'presenter_female',
          name: '女性主持人',
          locale: 'zh-CN',
          gender: 'Female',
          description: '标准清晰 · 科普/杂志',
        ),
        TtsVoice(
          shortName: 'audiobook_male_1',
          name: '有声书男声 1',
          locale: 'zh-CN',
          gender: 'Male',
          description: '专属有声书播讲韵律',
        ),
        TtsVoice(
          shortName: 'audiobook_female_1',
          name: '有声书女声 1',
          locale: 'zh-CN',
          gender: 'Female',
          description: '专属有声书温润女声',
        ),
        TtsVoice(
          shortName: 'English_captivating_female1',
          name: 'Captivating Female',
          locale: 'en-US',
          gender: 'Female',
          description: 'Expressive English narrator',
        ),
        TtsVoice(
          shortName: 'English_magnetic_male_1',
          name: 'Magnetic Male',
          locale: 'en-US',
          gender: 'Male',
          description: 'Warm English audiobook voice',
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
