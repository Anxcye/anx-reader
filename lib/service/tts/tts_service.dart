import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/service/tts/aliyun/aliyun_tts_backend.dart';
import 'package:anx_reader/service/tts/azure_tts_backend.dart';
import 'package:anx_reader/service/tts/local/sherpa_onnx_tts_provider.dart';
import 'package:anx_reader/service/tts/openai_tts_backend.dart';
import 'package:anx_reader/service/tts/providers/cosyvoice_tts_backend.dart';
import 'package:anx_reader/service/tts/providers/custom_http_tts_backend.dart';
import 'package:anx_reader/service/tts/providers/edge_tts_backend.dart';
import 'package:anx_reader/service/tts/providers/minimax_tts_backend.dart';
import 'package:anx_reader/service/tts/providers/volcengine_tts_backend.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:flutter/material.dart';

/// TTS service enumeration.
/// Defines all available TTS engines: on-device neural, flagship cloud APIs,
/// OpenAI-compatible self-hosted servers, custom HTTP rules, Edge, and system.
enum TtsService {
  localNeural,
  volcengine,
  minimax,
  cosyvoice,
  openai,
  azure,
  edge,
  customHttp,
  aliyun,
  system;

  /// Get the provider for this TTS service.
  TtsServiceProvider get provider {
    switch (this) {
      case TtsService.localNeural:
        return LocalNeuralTtsProvider();
      case TtsService.volcengine:
        return VolcengineTtsProvider();
      case TtsService.minimax:
        return MiniMaxTtsProvider();
      case TtsService.cosyvoice:
        return CosyVoiceTtsProvider();
      case TtsService.openai:
        return OpenAiTtsProvider();
      case TtsService.azure:
        return AzureTtsProvider();
      case TtsService.edge:
        return EdgeTtsProvider();
      case TtsService.customHttp:
        return CustomHttpTtsProvider();
      case TtsService.aliyun:
        return AliyunTtsProvider();
      case TtsService.system:
        return SystemTtsProvider();
    }
  }

  /// Get the display label from the provider.
  String getLabel(BuildContext context) => provider.getLabel(context);

  /// Check if the service uses the unified streamed/buffered audio pipeline
  /// (`OnlineTts`) instead of OS `flutter_tts`.
  bool get isOnline => this != TtsService.system;
}

/// Get TTS service from service ID string.
TtsService getTtsService(String serviceId) {
  try {
    return TtsService.values
        .firstWhere((e) => e.toString().split('.').last == serviceId);
  } catch (e) {
    return TtsService.system;
  }
}

/// System TTS provider (placeholder for service provider pattern).
/// System TTS doesn't need configuration, so it returns empty config items.
class SystemTtsProvider extends TtsServiceProvider {
  @override
  TtsService get service => TtsService.system;

  @override
  TtsProviderCategory get category => TtsProviderCategory.system;

  @override
  String get tagline => '设备自带离线语音 · 零配置即用';

  @override
  bool get isConfigured => true;

  @override
  String getLabel(BuildContext context) =>
      L10n.of(context).settingsNarrateSystemTts;
}
