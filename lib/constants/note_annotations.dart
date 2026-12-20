import 'package:flutter/material.dart';
import 'package:iconsx_plus/iconsx_plus.dart';

class NoteTypeOption {
  final String type;
  final IconData icon;

  const NoteTypeOption({
    required this.type,
    required this.icon,
  });
}

const List<String> notesColors = [
  '66CCFF',
  'FF0000',
  '00FF00',
  'EB3BFF',
  'FFD700',
];

final RegExp _hexColorPattern = RegExp(r'^[0-9A-F]{6}$');

/// Normalizes a hex color string to 6-character uppercase RGB format (e.g. `66CCFF`).
String normalizeAnnotationColor(
  String raw, {
  String fallback = '66CCFF',
}) {
  var cleaned = raw.trim().toUpperCase();
  if (cleaned.startsWith('#')) {
    cleaned = cleaned.substring(1);
  } else if (cleaned.startsWith('0X')) {
    cleaned = cleaned.substring(2);
  }
  if (cleaned.length == 8) {
    cleaned = cleaned.substring(2);
  }
  if (_hexColorPattern.hasMatch(cleaned)) {
    return cleaned;
  }
  return fallback;
}

/// Converts a Flutter [Color] to a 6-character uppercase RGB hex string without `#`.
String colorToAnnotationHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return rgb.toRadixString(16).padLeft(6, '0').toUpperCase();
}

/// Parses a 6-character RGB hex string safely into a [Color] with the given [alpha].
Color annotationHexToColor(
  String hex, {
  int alpha = 0xFF,
}) {
  final normalized = normalizeAnnotationColor(hex);
  final rgb = int.parse(normalized, radix: 16);
  return Color(((alpha & 0xFF) << 24) | rgb);
}

const List<NoteTypeOption> notesType = [
  NoteTypeOption(
    type: 'highlight',
    icon: AntDesign.highlight_outline,
  ),
  NoteTypeOption(
    type: 'underline',
    icon: Icons.format_underline,
  ),
];
