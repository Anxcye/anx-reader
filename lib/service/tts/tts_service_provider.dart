import 'dart:typed_data';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/config/service_provider.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:flutter/widgets.dart';

// Re-export ConfigItem for convenience
export 'package:anx_reader/service/config/config_item.dart';

// Forward declaration to avoid circular dependency
// The actual TtsService enum is defined in tts_service.dart
// ignore: unused_element
abstract class _TtsService {}

/// Category grouping displayed in the Voice Picker Sheet & Settings UI.
enum TtsProviderCategory {
  local,
  cloud,
  custom,
  system,
}

/// Base class for all TTS service providers.
abstract class TtsServiceProvider extends ServiceProvider<dynamic> {
  String get serviceId => service.toString().split('.').last;

  /// Category used for grouping in the redesigned Voice Picker UI.
  TtsProviderCategory get category => TtsProviderCategory.cloud;

  /// Short human-readable tagline shown in Settings & Voice Picker.
  String get tagline => '';

  /// Whether this provider has enough credentials/assets configured to speak.
  bool get isConfigured => true;

  /// Whether playback speed can be adjusted immediately via the audio player
  /// (`setPlaybackRate`) without invalidating prefetched/cached audio chunks.
  /// Engines that bake prosody/rate server-side can still override this.
  bool get supportsClientSideRate => true;

  /// The display label for this service.
  @override
  String getLabel(BuildContext context);

  /// Legacy audio generation returning raw bytes.
  /// Prefer overriding [synthesize] for new providers to return explicit MIME
  /// types, durations, and optional word boundaries.
  Future<Uint8List> speak(
      String text, String? voice, double rate, double pitch) async {
    throw UnimplementedError('speak() not implemented for $service');
  }

  /// Unified synthesis returning [TtsAudioChunk] with MIME type, optional
  /// duration, and optional word-level boundaries.
  Future<TtsAudioChunk> synthesize(
    String text,
    String? voice,
    double rate,
    double pitch,
  ) async {
    final bytes = await speak(text, voice, rate, pitch);
    return TtsAudioChunk(
      bytes: bytes,
      mimeType: TtsAudioChunk.detectMimeType(bytes),
    );
  }

  /// Get available voices for this TTS service.
  /// Returns empty list for system TTS (handled separately).
  Future<List<TtsVoice>> getVoices() async {
    return [];
  }

  /// Convert voice data from API response to TtsVoice model.
  TtsVoice convertVoiceModel(dynamic voiceData) {
    throw UnimplementedError(
        'convertVoiceModel() not implemented for $service');
  }

  /// Get the currently selected voice for this service.
  String getSelectedVoice() {
    return Prefs().getTtsVoiceModel(serviceId);
  }

  /// Human-friendly display label for the currently selected voice.
  String getSelectedVoiceDisplayName() => getSelectedVoice();

  /// Persist the selected voice for this service.
  void setSelectedVoice(String voice) {
    Prefs().setTtsVoiceModel(serviceId, voice);
  }

  /// Resolve the voice to use, optionally overriding the saved selection.
  String resolveVoice(String? voiceOverride) {
    if (voiceOverride != null && voiceOverride.isNotEmpty) {
      return voiceOverride;
    }
    final selected = getSelectedVoice();
    if (selected.isEmpty) {
      throw Exception('No voice selected for $service');
    }
    return selected;
  }
}
