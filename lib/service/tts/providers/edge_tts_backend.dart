import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/tts/models/tts_audio_chunk.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:anx_reader/service/tts/tts_service_provider.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

/// Experimental Microsoft Edge Neural TTS provider.
///
/// Supports two modes:
/// 1. Optional Custom Proxy URL (OpenAI `/v1/audio/speech` compatible) for
///    long-term stability when Microsoft rotates `Sec-MS-GEC` DRM rules.
/// 2. Direct Edge WebSocket with `Sec-MS-GEC` token generation + native
///    `WordBoundary` extraction for true synchronized word highlighting.
class EdgeTtsProvider extends TtsServiceProvider {
  static final EdgeTtsProvider _instance = EdgeTtsProvider._internal();

  factory EdgeTtsProvider() => _instance;

  EdgeTtsProvider._internal();

  static const String _trustedClientToken =
      '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
  static const String _chromiumFullVersion = '130.0.2849.68';
  static const String _secMsGecVersion = '1-$_chromiumFullVersion';
  static const String _defaultVoice = 'zh-CN-YunxiNeural';
  static const _uuid = Uuid();

  @override
  TtsService get service => TtsService.edge;

  @override
  TtsProviderCategory get category => TtsProviderCategory.cloud;

  @override
  String get tagline => '微软免费神经音色（实验性 · 支持自建代理）';

  @override
  bool get isConfigured => true;

  @override
  String getLabel(BuildContext context) => 'Edge 微软语音 (实验性)';

  @override
  List<ConfigItem> getConfigItems(BuildContext context) => [
        ConfigItem(
          key: 'tip',
          label: '稳定性提示',
          type: ConfigItemType.tip,
          defaultValue:
              '免费直连微软 Edge 神经音色（晓晓/云希等），原生支持逐词时间戳。由于微软不定期升级风控，若直连出现 403，可在下方填写自建 Edge-TTS OpenAI 兼容代理地址。',
        ),
        ConfigItem(
          key: 'proxyUrl',
          label: '自建代理地址（可选，留空则直连）',
          description: '例如 http://127.0.0.1:5050/v1/audio/speech',
          type: ConfigItemType.text,
          defaultValue: '',
        ),
        ConfigItem(
          key: 'proxyKey',
          label: '代理 API Key（可选）',
          type: ConfigItemType.password,
          defaultValue: '',
        ),
      ];

  @override
  Map<String, dynamic> getConfig() {
    final cfg = Prefs().getOnlineTtsConfig(serviceId);
    return {
      'proxyUrl': cfg['proxyUrl'] ?? '',
      'proxyKey': cfg['proxyKey'] ?? '',
      'voice': cfg['voice'] ?? _defaultVoice,
    };
  }

  @override
  void saveConfig(Map<String, dynamic> config) {
    Prefs().saveOnlineTtsConfig(serviceId, config);
  }

  /// Generates Microsoft's `Sec-MS-GEC` SHA-256 token aligned to 5-minute
  /// Windows file-time ticks.
  static String generateSecMsGec({DateTime? nowUtc}) {
    final now = nowUtc ?? DateTime.now().toUtc();
    // Seconds since Windows epoch (1601-01-01)
    double ticks = now.millisecondsSinceEpoch / 1000.0 + 11644473600.0;
    // Round down to nearest 5 minutes (300s)
    ticks -= ticks % 300;
    // Convert to 100-nanosecond intervals
    final fileTimeTicks = (ticks * 1e7).toInt();
    final strToHash = '$fileTimeTicks$_trustedClientToken';
    return sha256.convert(utf8.encode(strToHash)).toString().toUpperCase();
  }

  static String _escapeXml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  @override
  Future<TtsAudioChunk> synthesize(
    String text,
    String? voice,
    double rate,
    double pitch,
  ) async {
    final cfg = getConfig();
    final proxyUrl = cfg['proxyUrl']?.toString().trim() ?? '';
    final proxyKey = cfg['proxyKey']?.toString().trim() ?? '';
    final resolvedVoice = resolveVoice(voice);

    if (proxyUrl.isNotEmpty) {
      return _synthesizeViaProxy(
        proxyUrl: proxyUrl,
        proxyKey: proxyKey,
        text: text,
        voice: resolvedVoice,
        rate: rate,
      );
    }

    return _synthesizeDirectWs(
      text: text,
      voice: resolvedVoice,
      rate: rate,
      pitch: pitch,
    );
  }

  Future<TtsAudioChunk> _synthesizeViaProxy({
    required String proxyUrl,
    required String proxyKey,
    required String text,
    required String voice,
    required double rate,
  }) async {
    final response = await http.post(
      Uri.parse(proxyUrl),
      headers: {
        'Content-Type': 'application/json',
        if (proxyKey.isNotEmpty) 'Authorization': 'Bearer $proxyKey',
      },
      body: jsonEncode({
        'model': 'tts-1',
        'voice': voice,
        'input': text,
        'speed': double.parse(rate.clamp(0.5, 2.0).toStringAsFixed(2)),
        'response_format': 'mp3',
      }),
    );

    if (response.statusCode == 200) {
      final bytes = response.bodyBytes;
      return TtsAudioChunk(
        bytes: bytes,
        mimeType: TtsAudioChunk.detectMimeType(
          bytes,
          headerContentType: response.headers['content-type'],
        ),
      );
    }
    throw Exception(
        'Edge 代理合成失败: ${response.statusCode} ${response.body}');
  }

  Future<TtsAudioChunk> _synthesizeDirectWs({
    required String text,
    required String voice,
    required double rate,
    required double pitch,
  }) async {
    final connectionId = _uuid.v4().replaceAll('-', '');
    final secMsGec = generateSecMsGec();
    final wsUrl =
        'wss://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1'
        '?TrustedClientToken=$_trustedClientToken'
        '&Sec-MS-GEC=$secMsGec'
        '&Sec-MS-GEC-Version=$_secMsGecVersion'
        '&ConnectionId=$connectionId';

    WebSocket? socket;
    try {
      socket = await WebSocket.connect(
        wsUrl,
        headers: {
          'Origin': 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
                  '(KHTML, like Gecko) Chrome/$_chromiumFullVersion Safari/537.36 '
                  'Edg/$_chromiumFullVersion',
          'Pragma': 'no-cache',
          'Cache-Control': 'no-cache',
        },
      );

      final timestamp = DateTime.now().toUtc().toIso8601String();
      final configMsg = 'X-Timestamp:$timestamp\r\n'
          'Content-Type:application/json; charset=utf-8\r\n'
          'Path:speech.config\r\n\r\n'
          '{"context":{"synthesis":{"audio":{"metadataoptions":{'
          '"sentenceBoundaryEnabled":"false","wordBoundaryEnabled":"true"},'
          '"outputFormat":"audio-24khz-48kbitrate-mono-mp3"}}}}\r\n';
      socket.add(configMsg);

      final ratePct = ((rate - 1.0) * 100).round().clamp(-50, 100);
      final rateStr = ratePct >= 0 ? '+$ratePct%' : '$ratePct%';
      final pitchHz = ((pitch - 1.0) * 50).round().clamp(-50, 50);
      final pitchStr = pitchHz >= 0 ? '+${pitchHz}Hz' : '${pitchHz}Hz';

      final ssml =
          "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'>"
          "<voice name='$voice'>"
          "<prosody pitch='$pitchStr' rate='$rateStr' volume='+0%'>"
          '${_escapeXml(text)}'
          '</prosody></voice></speak>';

      final requestId = _uuid.v4().replaceAll('-', '');
      final ssmlMsg = 'X-RequestId:$requestId\r\n'
          'Content-Type:application/ssml+xml\r\n'
          'X-Timestamp:${timestamp}Z\r\n'
          'Path:ssml\r\n\r\n$ssml';
      socket.add(ssmlMsg);

      final audioBuilder = BytesBuilder(copy: false);
      final boundaries = <TtsWordBoundary>[];
      var searchCursor = 0;

      final completer = Completer<void>();
      late StreamSubscription<dynamic> sub;
      sub = socket.listen(
        (dynamic message) {
          if (message is String) {
            if (message.contains('Path:turn.end')) {
              if (!completer.isCompleted) completer.complete();
            } else if (message.contains('Path:audio.metadata')) {
              final bodyIdx = message.indexOf('\r\n\r\n');
              if (bodyIdx != -1) {
                _parseEdgeMetadata(
                  message.substring(bodyIdx + 4),
                  text,
                  boundaries,
                  () => searchCursor,
                  (next) => searchCursor = next,
                );
              }
            }
          } else if (message is List<int>) {
            final data = Uint8List.fromList(message);
            if (data.length >= 2) {
              final headerLen = (data[0] << 8) | data[1];
              final payloadStart = 2 + headerLen;
              if (payloadStart < data.length) {
                final headerStr =
                    utf8.decode(data.sublist(2, payloadStart), allowMalformed: true);
                if (headerStr.contains('Path:audio')) {
                  audioBuilder.add(data.sublist(payloadStart));
                }
              }
            }
          }
        },
        onError: (Object err) {
          if (!completer.isCompleted) completer.completeError(err);
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
      );

      await completer.future.timeout(const Duration(seconds: 15));
      await sub.cancel();

      final bytes = audioBuilder.takeBytes();
      if (bytes.isEmpty) {
        throw Exception('Edge TTS 未返回音频（可能遭遇 403 风控，可配置代理或改用离线语音）');
      }

      int? totalMs;
      if (boundaries.isNotEmpty) {
        final last = boundaries.last;
        totalMs = last.offsetMs + last.durationMs;
      }

      return TtsAudioChunk(
        bytes: bytes,
        mimeType: 'audio/mpeg',
        duration: totalMs != null && totalMs > 0
            ? Duration(milliseconds: totalMs)
            : null,
        wordBoundaries: boundaries,
      );
    } on WebSocketException catch (e) {
      throw Exception(
          'Edge TTS 连接被拒绝（微软风控更新，建议改用离线 Kokoro 或配置代理）：${e.message}');
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
    }
  }

  void _parseEdgeMetadata(
    String jsonStr,
    String fullText,
    List<TtsWordBoundary> out,
    int Function() getCursor,
    void Function(int) setCursor,
  ) {
    try {
      final decoded = jsonDecode(jsonStr);
      final list = decoded['Metadata'];
      if (list is! List) return;
      for (final item in list) {
        if (item is! Map || item['Type'] != 'WordBoundary') continue;
        final data = item['Data'];
        if (data is! Map) continue;
        final word = data['text']?['Text']?.toString() ?? '';
        if (word.isEmpty) continue;
        // Edge offsets are in 100-nanosecond ticks -> divide by 10000 for ms
        final offsetMs = ((data['Offset'] as num?)?.toInt() ?? 0) ~/ 10000;
        final durationMs = ((data['Duration'] as num?)?.toInt() ?? 0) ~/ 10000;
        final found = fullText.indexOf(word, getCursor());
        if (found >= 0) {
          out.add(TtsWordBoundary(
            charStart: found,
            charEnd: found + word.length,
            offsetMs: offsetMs,
            durationMs: durationMs,
          ));
          setCursor(found + word.length);
        }
      }
    } catch (_) {}
  }

  @override
  Future<Uint8List> speak(
          String text, String? voice, double rate, double pitch) async =>
      (await synthesize(text, voice, rate, pitch)).bytes;

  @override
  Future<List<TtsVoice>> getVoices() async => const [
        TtsVoice(
          shortName: 'zh-CN-YunxiNeural',
          name: '云希 (Yunxi)',
          locale: 'zh-CN',
          gender: 'Male',
          description: '有声书口碑男声 · 自然活泼',
        ),
        TtsVoice(
          shortName: 'zh-CN-XiaoxiaoNeural',
          name: '晓晓 (Xiaoxiao)',
          locale: 'zh-CN',
          gender: 'Female',
          description: '温暖自然 · 通用听书首选',
        ),
        TtsVoice(
          shortName: 'zh-CN-YunjianNeural',
          name: '云健 (Yunjian)',
          locale: 'zh-CN',
          gender: 'Male',
          description: '沉稳叙事 · 悬疑/武侠/小说',
        ),
        TtsVoice(
          shortName: 'zh-CN-XiaoyiNeural',
          name: '晓伊 (Xiaoyi)',
          locale: 'zh-CN',
          gender: 'Female',
          description: '清甜柔和 · 文学/散文',
        ),
        TtsVoice(
          shortName: 'zh-CN-YunyangNeural',
          name: '云扬 (Yunyang)',
          locale: 'zh-CN',
          gender: 'Male',
          description: '专业播音 · 商业/社科/新闻',
        ),
        TtsVoice(
          shortName: 'zh-HK-HiuMaanNeural',
          name: '曉曼 (粵語)',
          locale: 'yue-HK',
          gender: 'Female',
          description: '自然粤语女声',
        ),
        TtsVoice(
          shortName: 'zh-TW-HsiaoChenNeural',
          name: '曉臻 (台灣國語)',
          locale: 'zh-TW',
          gender: 'Female',
          description: '柔和台湾国语女声',
        ),
        TtsVoice(
          shortName: 'en-US-JennyNeural',
          name: 'Jenny (US)',
          locale: 'en-US',
          gender: 'Female',
          description: 'Warm American English',
        ),
        TtsVoice(
          shortName: 'en-US-GuyNeural',
          name: 'Guy (US)',
          locale: 'en-US',
          gender: 'Male',
          description: 'Natural English audiobook voice',
        ),
        TtsVoice(
          shortName: 'en-US-AriaNeural',
          name: 'Aria (US)',
          locale: 'en-US',
          gender: 'Female',
          description: 'Expressive storytelling',
        ),
        TtsVoice(
          shortName: 'en-GB-SoniaNeural',
          name: 'Sonia (UK)',
          locale: 'en-GB',
          gender: 'Female',
          description: 'Classic British English',
        ),
        TtsVoice(
          shortName: 'ja-JP-NanamiNeural',
          name: 'Nanami (日本語)',
          locale: 'ja-JP',
          gender: 'Female',
          description: '自然日本語女声',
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
