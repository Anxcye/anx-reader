import 'dart:math' as math;
import 'dart:typed_data';

import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:audioplayers/audioplayers.dart';

class TtsAmbientPreset {
  const TtsAmbientPreset({
    required this.id,
    required this.label,
    required this.subtitle,
  });

  final String id;
  final String label;
  final String subtitle;

  static const List<TtsAmbientPreset> presets = [
    TtsAmbientPreset(id: 'off', label: '关闭', subtitle: '仅人声朗读'),
    TtsAmbientPreset(id: 'rain', label: '细雨', subtitle: '窗外轻柔雨声'),
    TtsAmbientPreset(id: 'cafe', label: '书房', subtitle: '温暖低频白噪'),
    TtsAmbientPreset(id: 'fire', label: '炉火', subtitle: '柔和壁炉暖噪'),
    TtsAmbientPreset(id: 'wind', label: '微风', subtitle: '林间自然风声'),
  ];
}

/// Lightweight procedural ambient sound engine for focused audiobook listening.
/// Generates seamless loopable brown/pink-filtered WAV loops in memory without
/// bloating the app bundle with static audio assets.
class TtsAmbientAudioService {
  static final TtsAmbientAudioService _instance =
      TtsAmbientAudioService._internal();

  factory TtsAmbientAudioService() => _instance;

  TtsAmbientAudioService._internal();

  AudioPlayer? _player;
  String _currentPreset = 'off';
  double _volume = 0.22;
  bool _isSpeaking = false;
  final Map<String, Uint8List> _generatedLoops = {};

  String get currentPreset => _currentPreset;
  double get volume => _volume;

  Future<void> setPreset(String presetId, {bool isSpeaking = true}) async {
    _currentPreset = presetId;
    _isSpeaking = isSpeaking;
    if (presetId == 'off') {
      await stop();
      return;
    }
    if (_isSpeaking) {
      await _startLoop(presetId);
    }
  }

  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    await _player?.setVolume(_volume);
  }

  Future<void> syncPlaybackState(bool playing) async {
    _isSpeaking = playing;
    if (_currentPreset == 'off') return;
    if (playing) {
      await _startLoop(_currentPreset);
    } else {
      await _player?.pause();
    }
  }

  Future<void> stop() async {
    try {
      await _player?.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    await _player?.dispose();
    _player = null;
  }

  Future<void> _startLoop(String presetId) async {
    try {
      _player ??= AudioPlayer(playerId: 'anx_tts_ambient');
      await _player!.setReleaseMode(ReleaseMode.loop);
      await _player!.setVolume(_volume);
      final bytes = _generatedLoops.putIfAbsent(
        presetId,
        () => _generateLoopWav(presetId),
      );
      await _player!.play(BytesSource(bytes, mimeType: 'audio/wav'));
    } catch (_) {
      // Never allow ambient sound failure to disturb speech playback.
    }
  }

  Uint8List _generateLoopWav(String presetId) {
    const sampleRate = 16000;
    const seconds = 6;
    const totalSamples = sampleRate * seconds;
    final samples = Float32List(totalSamples);
    final rng = math.Random(presetId.hashCode);

    double last = 0.0;
    double b0 = 0, b1 = 0, b2 = 0;

    for (var i = 0; i < totalSamples; i++) {
      final white = rng.nextDouble() * 2.0 - 1.0;
      double sample;
      switch (presetId) {
        case 'rain':
          // Pink-ish soft rain with gentle amplitude modulation
          b0 = 0.997 * b0 + white * 0.029;
          b1 = 0.985 * b1 + white * 0.032;
          b2 = 0.950 * b2 + white * 0.048;
          final rainMod =
              0.85 + 0.15 * math.sin(2 * math.pi * i / (sampleRate * 3));
          sample = (b0 + b1 + b2 + white * 0.015) * 0.75 * rainMod;
          break;
        case 'fire':
          // Deep brown noise + occasional soft crackle
          last = (last + 0.025 * white) / 1.025;
          final crackle = rng.nextDouble() > 0.9992
              ? (rng.nextDouble() * 0.35 - 0.175)
              : 0.0;
          sample = last * 2.4 + crackle;
          break;
        case 'wind':
          // Smoothly sweeping low-pass breeze
          last = (last + 0.018 * white) / 1.018;
          final gust = 0.55 +
              0.45 * math.sin(2 * math.pi * i / totalSamples);
          sample = last * 2.8 * gust;
          break;
        case 'cafe':
        default:
          // Warm low-frequency study room hum
          last = (last + 0.035 * white) / 1.035;
          sample = last * 1.9;
          break;
      }
      samples[i] = sample.clamp(-0.6, 0.6);
    }

    // Cross-fade loop boundary (last 0.4s blended into first 0.4s) for zero click
    const fadeLen = sampleRate * 4 ~/ 10;
    for (var i = 0; i < fadeLen; i++) {
      final alpha = i / fadeLen;
      final tailIndex = totalSamples - fadeLen + i;
      samples[i] = samples[i] * alpha + samples[tailIndex] * (1.0 - alpha);
    }

    return TtsAudioChunk.fromFloat32Pcm(
      samples: samples,
      sampleRate: sampleRate,
    ).bytes;
  }
}
