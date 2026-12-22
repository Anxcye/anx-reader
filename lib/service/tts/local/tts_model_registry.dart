import 'package:anx_reader/service/tts/models/tts_voice.dart';

enum LocalTtsModelFamily { kokoro, matcha }

class LocalTtsExtraFile {
  const LocalTtsExtraFile({
    required this.fileName,
    required this.githubUrl,
    required this.mirrorUrl,
  });

  final String fileName;
  final String githubUrl;
  final String mirrorUrl;

  String downloadUrlForMirror(String mirror) =>
      (mirror == 'mirror' && mirrorUrl.isNotEmpty) ? mirrorUrl : githubUrl;
}

class LocalTtsModelSpec {
  const LocalTtsModelSpec({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.sizeLabel,
    required this.family,
    required this.githubUrl,
    required this.mirrorUrl,
    required this.languages,
    required this.voices,
    this.extraFiles = const [],
    this.recommended = false,
  });

  final String id;
  final String name;
  final String subtitle;
  final String sizeLabel;
  final LocalTtsModelFamily family;
  final String githubUrl;
  final String mirrorUrl;
  final List<String> languages;
  final List<TtsVoice> voices;
  final List<LocalTtsExtraFile> extraFiles;
  final bool recommended;

  String downloadUrlForMirror(String mirror) {
    if (mirror == 'mirror' && mirrorUrl.isNotEmpty) {
      return mirrorUrl;
    }
    return githubUrl;
  }
}

/// Curated catalog of verified k2-fsa `sherpa-onnx` offline neural TTS models.
class LocalTtsModelRegistry {
  static const String kokoroMultiLangInt8Id = 'kokoro-multi-lang-v1_1-int8';
  static const String matchaZhEnId = 'matcha-icefall-zh-en';

  static const List<LocalTtsModelSpec> models = [
    LocalTtsModelSpec(
      id: kokoroMultiLangInt8Id,
      name: 'Kokoro-82M 多语种 (INT8)',
      subtitle: '中英双语高自然度 · 103 说话人离线首选',
      sizeLabel: '140 MB',
      family: LocalTtsModelFamily.kokoro,
      githubUrl:
          'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2',
      mirrorUrl:
          'https://gh-proxy.com/https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2',
      languages: ['中文', 'English'],
      recommended: true,
      voices: [
        // Exact speaker IDs verified against k2-fsa kokoro-int8-multi-lang-v1_1:
        // 0: af_maple, 1: af_sol, 2: bf_vale, 3..57: zf_*, 58..102: zm_*
        TtsVoice(
          shortName: '3',
          name: 'Kokoro 温柔女声 (zf_001)',
          locale: 'zh-CN',
          gender: 'Female',
          description: '离线神经中文女声 · 流畅耐听',
        ),
        TtsVoice(
          shortName: '4',
          name: 'Kokoro 知性女声 (zf_002)',
          locale: 'zh-CN',
          gender: 'Female',
          description: '清晰知性 · 适合社科与非虚构',
        ),
        TtsVoice(
          shortName: '5',
          name: 'Kokoro 舒缓女声 (zf_003)',
          locale: 'zh-CN',
          gender: 'Female',
          description: '轻柔温和 · 适合睡前听书',
        ),
        TtsVoice(
          shortName: '6',
          name: 'Kokoro 播讲女声 (zf_004)',
          locale: 'zh-CN',
          gender: 'Female',
          description: '自然叙事 · 适合小说与散文',
        ),
        TtsVoice(
          shortName: '7',
          name: 'Kokoro 明朗女声 (zf_005)',
          locale: 'zh-CN',
          gender: 'Female',
          description: '清亮清晰 · 节奏轻快',
        ),
        TtsVoice(
          shortName: '58',
          name: 'Kokoro 沉稳男声 (zm_009)',
          locale: 'zh-CN',
          gender: 'Male',
          description: '离线神经中文男声 · 沉稳有声书',
        ),
        TtsVoice(
          shortName: '59',
          name: 'Kokoro 清朗男声 (zm_010)',
          locale: 'zh-CN',
          gender: 'Male',
          description: '自然青年男声 · 长文耐听',
        ),
        TtsVoice(
          shortName: '60',
          name: 'Kokoro 温厚男声 (zm_011)',
          locale: 'zh-CN',
          gender: 'Male',
          description: '磁性叙事 · 历史与传记',
        ),
        TtsVoice(
          shortName: '61',
          name: 'Kokoro 磁性男声 (zm_012)',
          locale: 'zh-CN',
          gender: 'Male',
          description: '低沉舒缓 · 睡前与悬疑',
        ),
        TtsVoice(
          shortName: '0',
          name: 'Kokoro Maple (EN-US)',
          locale: 'en-US',
          gender: 'Female',
          description: 'Natural US English narrator',
        ),
        TtsVoice(
          shortName: '1',
          name: 'Kokoro Sol (EN-US)',
          locale: 'en-US',
          gender: 'Female',
          description: 'Warm American English voice',
        ),
        TtsVoice(
          shortName: '2',
          name: 'Kokoro Vale (EN-GB)',
          locale: 'en-GB',
          gender: 'Female',
          description: 'Classic British English voice',
        ),
      ],
    ),
    LocalTtsModelSpec(
      id: matchaZhEnId,
      name: 'Matcha-TTS 中英极速版',
      subtitle: '超低延迟轻量流匹配 · 墨水屏/低端机推荐',
      sizeLabel: '126 MB',
      family: LocalTtsModelFamily.matcha,
      githubUrl:
          'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/matcha-icefall-zh-en.tar.bz2',
      mirrorUrl:
          'https://gh-proxy.com/https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/matcha-icefall-zh-en.tar.bz2',
      extraFiles: [
        LocalTtsExtraFile(
          fileName: 'vocos-16khz-univ.onnx',
          githubUrl:
              'https://github.com/k2-fsa/sherpa-onnx/releases/download/vocoder-models/vocos-16khz-univ.onnx',
          mirrorUrl:
              'https://gh-proxy.com/https://github.com/k2-fsa/sherpa-onnx/releases/download/vocoder-models/vocos-16khz-univ.onnx',
        ),
      ],
      languages: ['中文', 'English'],
      voices: [
        TtsVoice(
          shortName: '0',
          name: 'Matcha 中英双语标准声',
          locale: 'zh-CN',
          gender: 'Female',
          description: '中英无缝混读 · CPU 占用极低',
        ),
      ],
    ),
  ];

  static LocalTtsModelSpec byId(String id) {
    return models.firstWhere(
      (m) => m.id == id,
      orElse: () => models.first,
    );
  }
}
