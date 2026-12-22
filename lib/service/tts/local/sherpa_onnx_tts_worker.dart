import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:anx_reader/service/tts/local/tts_model_manager.dart';
import 'package:anx_reader/service/tts/local/tts_model_registry.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

/// Persistent background Isolate hosting native `sherpa_onnx.OfflineTts`.
/// Keeps ONNX neural inference strictly off the Flutter UI thread so page
/// turns and animations remain locked at 60/120 fps.
class SherpaOnnxTtsWorker {
  static final SherpaOnnxTtsWorker instance = SherpaOnnxTtsWorker._internal();

  SherpaOnnxTtsWorker._internal();

  Isolate? _isolate;
  SendPort? _workerPort;
  ReceivePort? _responsePort;
  String? _loadedModelId;
  int _nextRequestId = 1;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  Future<void>? _initializing;

  Future<void> ensureLoaded(String modelId, ResolvedLocalModelFiles files) async {
    if (_isolate != null && _workerPort != null && _loadedModelId == modelId) {
      return;
    }

    if (_initializing != null) {
      await _initializing;
      if (_loadedModelId == modelId && _workerPort != null) return;
    }

    final completer = Completer<void>();
    _initializing = completer.future;

    try {
      await dispose();

      final readyPort = ReceivePort();
      _responsePort = ReceivePort();

      _responsePort!.listen((dynamic message) {
        if (message is Map) {
          final id = message['id'] as int?;
          if (id != null && _pending.containsKey(id)) {
            _pending.remove(id)!.complete(Map<String, dynamic>.from(message));
          }
        }
      });

      final processors = Platform.numberOfProcessors;
      final numThreads = processors >= 6 ? 4 : (processors >= 4 ? 2 : 1);
      final initPayload = <String, dynamic>{
        'readyPort': readyPort.sendPort,
        'responsePort': _responsePort!.sendPort,
        'files': files.toMap(),
        'numThreads': numThreads,
      };

      _isolate = await Isolate.spawn(_workerEntryPoint, initPayload);
      final handshake = await readyPort.first;
      readyPort.close();

      if (handshake is Map && handshake['error'] != null) {
        throw Exception('离线 TTS 引擎加载失败：${handshake['error']}');
      }
      if (handshake is! SendPort) {
        throw Exception('离线 TTS 后台线程握手失败');
      }

      _workerPort = handshake;
      _loadedModelId = modelId;
      completer.complete();
    } catch (e) {
      await dispose();
      completer.completeError(e);
      rethrow;
    } finally {
      _initializing = null;
    }
  }

  Future<TtsAudioChunk> synthesize({
    required String modelId,
    required ResolvedLocalModelFiles files,
    required String text,
    required int sid,
    required double speed,
  }) async {
    await ensureLoaded(modelId, files);
    final port = _workerPort;
    if (port == null) {
      throw Exception('离线 TTS 推理线程未就绪');
    }

    final id = _nextRequestId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;

    port.send({
      'cmd': 'generate',
      'id': id,
      'text': text,
      'sid': sid,
      'speed': speed.clamp(0.5, 2.0),
    });

    final result = await completer.future;
    if (result['error'] != null) {
      throw Exception('离线语音合成失败：${result['error']}');
    }

    final samples = result['samples'] as Float32List? ?? Float32List(0);
    final sampleRate = (result['sampleRate'] as num?)?.toInt() ?? 24000;
    return TtsAudioChunk.fromFloat32Pcm(
      samples: samples,
      sampleRate: sampleRate,
    );
  }

  Future<void> dispose() async {
    try {
      _workerPort?.send({'cmd': 'dispose'});
    } catch (_) {}
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.complete({'error': 'Worker disposed'});
      }
    }
    _pending.clear();
    _workerPort = null;
    _loadedModelId = null;
    _responsePort?.close();
    _responsePort = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
  }

  static void _workerEntryPoint(Map<String, dynamic> initPayload) {
    final readyPort = initPayload['readyPort'] as SendPort;
    final responsePort = initPayload['responsePort'] as SendPort;
    final files = Map<String, dynamic>.from(initPayload['files'] as Map);
    final numThreads = (initPayload['numThreads'] as int?) ?? 2;

    sherpa_onnx.OfflineTts? tts;
    try {
      sherpa_onnx.initBindings();

      final familyName = files['family']?.toString() ?? 'kokoro';
      final isKokoro = familyName == LocalTtsModelFamily.kokoro.name;

      final modelConfig = isKokoro
          ? sherpa_onnx.OfflineTtsModelConfig(
              kokoro: sherpa_onnx.OfflineTtsKokoroModelConfig(
                model: files['primaryModelPath']?.toString() ?? '',
                voices: files['voicesPath']?.toString() ?? '',
                tokens: files['tokensPath']?.toString() ?? '',
                lexicon: files['lexiconPaths']?.toString() ?? '',
              ),
              numThreads: numThreads,
              debug: false,
              provider: 'cpu',
            )
          : sherpa_onnx.OfflineTtsModelConfig(
              matcha: sherpa_onnx.OfflineTtsMatchaModelConfig(
                acousticModel: files['primaryModelPath']?.toString() ?? '',
                vocoder: files['vocoderPath']?.toString() ?? '',
                tokens: files['tokensPath']?.toString() ?? '',
                lexicon: files['lexiconPaths']?.toString() ?? '',
              ),
              numThreads: numThreads,
              debug: false,
              provider: 'cpu',
            );

      final config = sherpa_onnx.OfflineTtsConfig(
        model: modelConfig,
        ruleFsts: files['ruleFsts']?.toString() ?? '',
        maxNumSentences: 1,
      );

      tts = sherpa_onnx.OfflineTts(config);
    } catch (e) {
      readyPort.send({'error': e.toString()});
      return;
    }

    final commandPort = ReceivePort();
    readyPort.send(commandPort.sendPort);

    commandPort.listen((dynamic rawMsg) {
      if (rawMsg is! Map) return;
      final cmd = rawMsg['cmd']?.toString();
      if (cmd == 'dispose') {
        try {
          tts?.free();
        } catch (_) {}
        commandPort.close();
        return;
      }

      if (cmd == 'generate') {
        final id = rawMsg['id'] as int;
        final text = rawMsg['text']?.toString() ?? '';
        final sid = (rawMsg['sid'] as num?)?.toInt() ?? 0;
        final speed = (rawMsg['speed'] as num?)?.toDouble() ?? 1.0;

        try {
          final generated = tts!.generate(
            text: text,
            sid: sid,
            speed: speed,
          );
          responsePort.send({
            'id': id,
            'samples': generated.samples,
            'sampleRate': generated.sampleRate,
          });
        } catch (e) {
          responsePort.send({
            'id': id,
            'error': e.toString(),
          });
        }
      }
    });
  }
}
