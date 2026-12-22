import 'dart:typed_data';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/tts/local/sherpa_onnx_tts_worker.dart';
import 'package:anx_reader/service/tts/local/tts_model_manager.dart';
import 'package:anx_reader/service/tts/local/tts_model_registry.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:flutter/widgets.dart';

/// On-device offline neural TTS powered by `sherpa_onnx` (Kokoro-82M / Matcha).
/// Completely offline, zero API fee, runs in a dedicated background Isolate.
class LocalNeuralTtsProvider extends TtsServiceProvider {
  static final LocalNeuralTtsProvider _instance =
      LocalNeuralTtsProvider._internal();

  factory LocalNeuralTtsProvider() => _instance;

  LocalNeuralTtsProvider._internal();

  @override
  TtsService get service => TtsService.localNeural;

  @override
  TtsProviderCategory get category => TtsProviderCategory.local;

  @override
  String get tagline => '端侧离线神经语音 · Kokoro-82M / Matcha 免联网';

  @override
  bool get isConfigured {
    final modelId = Prefs().ttsSelectedLocalModelId;
    return TtsModelManager.instance.isInstalledSync(modelId);
  }

  @override
  String getLabel(BuildContext context) => '离线神经语音 (本地)';

  @override
  List<ConfigItem> getConfigItems(BuildContext context) => const [];

  @override
  Map<String, dynamic> getConfig() => {
        'modelId': Prefs().ttsSelectedLocalModelId,
        'voice': getSelectedVoice(),
      };

  @override
  void saveConfig(Map<String, dynamic> config) {
    final modelId = config['modelId']?.toString();
    if (modelId != null && modelId.isNotEmpty) {
      Prefs().ttsSelectedLocalModelId = modelId;
    }
    final voice = config['voice']?.toString();
    if (voice != null && voice.isNotEmpty) {
      setSelectedVoice(voice);
    }
  }

  LocalTtsModelSpec get currentModelSpec =>
      LocalTtsModelRegistry.byId(Prefs().ttsSelectedLocalModelId);

  @override
  Future<TtsAudioChunk> synthesize(
    String text,
    String? voice,
    double rate,
    double pitch,
  ) async {
    final modelId = Prefs().ttsSelectedLocalModelId;
    final files = await TtsModelManager.instance.resolveInstalledModel(modelId);
    if (files == null) {
      throw Exception(
        '离线神经语音 model not installed：请先在「听书设置 → 离线语音模型」中下载 ${currentModelSpec.name}',
      );
    }

    final resolvedVoice = resolveVoice(voice);
    final sid = int.tryParse(resolvedVoice) ?? 0;

    return SherpaOnnxTtsWorker.instance.synthesize(
      modelId: modelId,
      files: files,
      text: text,
      sid: sid,
      speed: rate,
    );
  }

  @override
  Future<Uint8List> speak(
          String text, String? voice, double rate, double pitch) async =>
      (await synthesize(text, voice, rate, pitch)).bytes;

  @override
  Future<List<TtsVoice>> getVoices() async => currentModelSpec.voices;

  @override
  TtsVoice convertVoiceModel(dynamic voiceData) {
    if (voiceData is TtsVoice) return voiceData;
    if (voiceData is Map<String, dynamic>) return TtsVoice.fromMap(voiceData);
    return const TtsVoice(shortName: '0', name: 'Default', locale: 'zh-CN');
  }

  @override
  String getSelectedVoice() {
    final saved = Prefs().getTtsVoiceModel(serviceId);
    final voices = currentModelSpec.voices;
    if (saved.isNotEmpty && voices.any((v) => v.shortName == saved)) {
      return saved;
    }
    return voices.isNotEmpty ? voices.first.shortName : '0';
  }

  @override
  String getSelectedVoiceDisplayName() {
    final selected = getSelectedVoice();
    for (final v in currentModelSpec.voices) {
      if (v.shortName == selected) return v.name;
    }
    return selected;
  }
}
