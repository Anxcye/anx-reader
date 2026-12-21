import 'package:flutter/material.dart';

/// Matte, editorial colors for the settings and line-icon design previews.
/// This does not set the host application's theme.
ColorScheme paperPreviewColors({
  required bool dark,
  bool ink = false,
  bool highContrast = false,
}) {
  final base = ColorScheme.fromSeed(
    seedColor: ink ? Colors.grey : const Color(0xff426551),
    brightness: dark && !ink ? Brightness.dark : Brightness.light,
    contrastLevel: highContrast || ink ? 1 : 0,
  );
  return base.copyWith(
    surface: ink
        ? Colors.white
        : dark
        ? const Color(0xff151916)
        : const Color(0xfff4f2ea),
    surfaceContainerLow: ink
        ? Colors.white
        : dark
        ? const Color(0xff1d231e)
        : const Color(0xfffbf9f1),
    onSurface: ink ? Colors.black : null,
    onSurfaceVariant: ink ? Colors.black : null,
    primary: ink ? Colors.black : null,
    onPrimary: ink ? Colors.white : null,
    primaryContainer: ink ? const Color(0xffe8e8e8) : null,
    onPrimaryContainer: ink ? Colors.black : null,
    outlineVariant: ink ? Colors.black : null,
  );
}
