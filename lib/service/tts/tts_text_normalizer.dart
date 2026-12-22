import 'dart:convert';

import 'package:anx_reader/config/shared_preference_provider.dart';

/// User-configurable pronunciation / text replacement rule applied before
/// sending book text to any TTS engine.
class TtsPronunciationRule {
  const TtsPronunciationRule({
    required this.id,
    required this.pattern,
    required this.replacement,
    this.isRegex = false,
    this.enabled = true,
  });

  final String id;
  final String pattern;
  final String replacement;
  final bool isRegex;
  final bool enabled;

  TtsPronunciationRule copyWith({
    String? id,
    String? pattern,
    String? replacement,
    bool? isRegex,
    bool? enabled,
  }) =>
      TtsPronunciationRule(
        id: id ?? this.id,
        pattern: pattern ?? this.pattern,
        replacement: replacement ?? this.replacement,
        isRegex: isRegex ?? this.isRegex,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'pattern': pattern,
        'replacement': replacement,
        'isRegex': isRegex,
        'enabled': enabled,
      };

  factory TtsPronunciationRule.fromJson(Map<String, dynamic> json) =>
      TtsPronunciationRule(
        id: json['id']?.toString() ?? '',
        pattern: json['pattern']?.toString() ?? '',
        replacement: json['replacement']?.toString() ?? '',
        isRegex: json['isRegex'] == true,
        enabled: json['enabled'] != false,
      );

  static String encodeList(List<TtsPronunciationRule> rules) =>
      jsonEncode(rules.map((r) => r.toJson()).toList());

  static List<TtsPronunciationRule> decodeList(String raw) {
    if (raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) =>
              TtsPronunciationRule.fromJson(Map<String, dynamic>.from(m)))
          .where((r) => r.pattern.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }
}

/// Cleans and normalizes EPUB text before TTS synthesis so decorative symbols,
/// raw URLs, footnote markers, and weird line breaks do not ruin listening.
class TtsTextNormalizer {
  TtsTextNormalizer({
    this.skipUrls = true,
    this.skipFootnotes = true,
    this.skipBracketedNotes = false,
    this.rules = const [],
  });

  factory TtsTextNormalizer.fromPrefs() {
    try {
      return TtsTextNormalizer(
        skipUrls: Prefs().ttsSkipUrls,
        skipFootnotes: Prefs().ttsSkipFootnotes,
        skipBracketedNotes: Prefs().ttsSkipBracketedNotes,
        rules: Prefs().ttsPronunciationRules,
      );
    } catch (_) {
      return TtsTextNormalizer();
    }
  }

  final bool skipUrls;
  final bool skipFootnotes;
  final bool skipBracketedNotes;
  final List<TtsPronunciationRule> rules;

  static final RegExp _zeroWidthRegex =
      RegExp(r'[\u200B-\u200D\uFEFF\u00AD\u2060]');
  static final RegExp _urlRegex =
      RegExp(r'https?://[^\s\u4e00-\u9fff]+|www\.[^\s\u4e00-\u9fff]+');
  static final RegExp _footnoteBracketRegex = RegExp(
    r'\[(?:\d+|注\d*|[ivxlcdmIVXLCDM]+)\]|【注\d*】|（注\d*）|\(注\d*\)|[①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳¹²³⁴⁵⁶⁷⁸⁹⁰]+',
  );
  static final RegExp _bracketedNoteRegex = RegExp(r'（[^（）]{1,40}）|\([^()]{1,40}\)');
  static final RegExp _decorativeLineRegex =
      RegExp(r'^[\s\-_=*~·•—–…#=+│┃─━═◇◆□■○●★☆※]+$');
  static final RegExp _multiSpaceRegex = RegExp(r'[\r\n\t\s]+');
  static final RegExp _speakableRegex =
      RegExp(r'[A-Za-z0-9\u4E00-\u9FFF\u3040-\u30FF\uAC00-\uD7AF\u0400-\u04FF\u0600-\u06FF]');

  /// Returns cleaned text ready for synthesis, or empty string if the input
  /// contains no speakable content (e.g., pure dividers or footnote markers).
  String normalize(String raw) {
    if (raw.isEmpty) return '';

    var text = raw.replaceAll(_zeroWidthRegex, '');

    if (skipUrls) {
      text = text.replaceAll(_urlRegex, ' ');
    }
    if (skipFootnotes) {
      text = text.replaceAll(_footnoteBracketRegex, '');
    }
    if (skipBracketedNotes) {
      text = text.replaceAll(_bracketedNoteRegex, '');
    }

    for (final rule in rules) {
      if (!rule.enabled || rule.pattern.isEmpty) continue;
      if (rule.isRegex) {
        try {
          text = text.replaceAll(RegExp(rule.pattern), rule.replacement);
        } catch (_) {
          // Ignore malformed user regex rather than crashing TTS playback.
        }
      } else {
        text = text.replaceAll(rule.pattern, rule.replacement);
      }
    }

    text = text.replaceAll(_multiSpaceRegex, ' ').trim();
    if (text.isEmpty || _decorativeLineRegex.hasMatch(text)) {
      return '';
    }
    if (!_speakableRegex.hasMatch(text)) {
      return '';
    }
    return text;
  }
}
