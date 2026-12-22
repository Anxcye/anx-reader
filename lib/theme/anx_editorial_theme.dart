import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:flutter/material.dart';

/// Design tokens for the Anx Editorial Paper visual system.
///
/// Unifies light warm paper, warm dark, true OLED black, and strict E-INK
/// monochrome print modes across home, bookshelf, knowledge hub, settings, and
/// progressive sheets.
class AnxEditorialTokens extends ThemeExtension<AnxEditorialTokens> {
  const AnxEditorialTokens({
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSheet,
    required this.bgSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.accentPrimary,
    required this.accentWarm,
    required this.statusSuccess,
    required this.statusWarning,
    required this.borderHairline,
    required this.cardRadius,
    required this.sheetRadius,
    required this.bubbleRadius,
    required this.innerCardRadius,
    required this.borderWidth,
    required this.minTapTarget,
    required this.elevation,
    required this.isEInk,
  });

  final Color bgCanvas;
  final Color bgSurface;
  final Color bgSheet;
  final Color bgSubtle;
  final Color textPrimary;
  final Color textSecondary;
  final Color accentPrimary;
  final Color accentWarm;
  final Color statusSuccess;
  final Color statusWarning;
  final Color borderHairline;
  final double cardRadius;
  final double sheetRadius;
  final double bubbleRadius;
  final double innerCardRadius;
  final double borderWidth;
  final double minTapTarget;
  final double elevation;
  final bool isEInk;

  factory AnxEditorialTokens.light() => const AnxEditorialTokens(
        bgCanvas: Color(0xFFF6F4EF),
        bgSurface: Color(0xFFFFFFFF),
        bgSheet: Color(0xF2FFFFFF),
        bgSubtle: Color(0xFFEFECE4),
        textPrimary: Color(0xFF1B1A18),
        textSecondary: Color(0xFF6B6760),
        accentPrimary: Color(0xFF2F6FED),
        accentWarm: Color(0xFFC86D3B),
        statusSuccess: Color(0xFF2E8B57),
        statusWarning: Color(0xFFD97706),
        borderHairline: Color(0x141B1A18),
        cardRadius: 16,
        sheetRadius: 20,
        bubbleRadius: 14,
        innerCardRadius: 12,
        borderWidth: 0.8,
        minTapTarget: 48,
        elevation: 8,
        isEInk: false,
      );

  factory AnxEditorialTokens.dark({bool trueDark = false}) =>
      AnxEditorialTokens(
        bgCanvas: trueDark ? const Color(0xFF000000) : const Color(0xFF121417),
        bgSurface:
            trueDark ? const Color(0xFF121417) : const Color(0xFF1C1F24),
        bgSheet: trueDark ? const Color(0xF2121417) : const Color(0xF223262D),
        bgSubtle: trueDark ? const Color(0xFF1C1F24) : const Color(0xFF272B33),
        textPrimary: const Color(0xFFE6E8ED),
        textSecondary: const Color(0xFF949AA6),
        accentPrimary: const Color(0xFF66A3FF),
        accentWarm: const Color(0xFFE08B58),
        statusSuccess: const Color(0xFF5AC18E),
        statusWarning: const Color(0xFFFBBF24),
        borderHairline: const Color(0x17FFFFFF),
        cardRadius: 16,
        sheetRadius: 20,
        bubbleRadius: 14,
        innerCardRadius: 12,
        borderWidth: 0.8,
        minTapTarget: 48,
        elevation: 8,
        isEInk: false,
      );

  factory AnxEditorialTokens.eInk() => const AnxEditorialTokens(
        bgCanvas: Color(0xFFFFFFFF),
        bgSurface: Color(0xFFFFFFFF),
        bgSheet: Color(0xFFFFFFFF),
        bgSubtle: Color(0xFFFFFFFF),
        textPrimary: Color(0xFF000000),
        textSecondary: Color(0xFF000000),
        accentPrimary: Color(0xFF000000),
        accentWarm: Color(0xFF000000),
        statusSuccess: Color(0xFF000000),
        statusWarning: Color(0xFF000000),
        borderHairline: Color(0xFF000000),
        cardRadius: 0,
        sheetRadius: 0,
        bubbleRadius: 0,
        innerCardRadius: 0,
        borderWidth: 1.5,
        minTapTarget: 56,
        elevation: 0,
        isEInk: true,
      );

  static bool _detectEInk(BuildContext context) {
    try {
      if (Prefs().isEInkMode) return true;
    } catch (_) {}
    final scheme = Theme.of(context).colorScheme;
    return scheme.primary == Colors.black &&
        scheme.secondary == Colors.black &&
        scheme.surface == Colors.white;
  }

  /// Resolves the active [AnxEditorialTokens] from theme extensions, falling
  /// back safely when rendered inside isolated widget tests.
  static AnxEditorialTokens of(BuildContext context) {
    final ext = Theme.of(context).extension<AnxEditorialTokens>();
    if (ext != null) return ext;
    if (_detectEInk(context)) return AnxEditorialTokens.eInk();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      var trueDark = false;
      try {
        trueDark = Prefs().effectiveTrueDarkMode;
      } catch (_) {}
      return AnxEditorialTokens.dark(trueDark: trueDark);
    }
    return AnxEditorialTokens.light();
  }

  @override
  AnxEditorialTokens copyWith({
    Color? bgCanvas,
    Color? bgSurface,
    Color? bgSheet,
    Color? bgSubtle,
    Color? textPrimary,
    Color? textSecondary,
    Color? accentPrimary,
    Color? accentWarm,
    Color? statusSuccess,
    Color? statusWarning,
    Color? borderHairline,
    double? cardRadius,
    double? sheetRadius,
    double? bubbleRadius,
    double? innerCardRadius,
    double? borderWidth,
    double? minTapTarget,
    double? elevation,
    bool? isEInk,
  }) =>
      AnxEditorialTokens(
        bgCanvas: bgCanvas ?? this.bgCanvas,
        bgSurface: bgSurface ?? this.bgSurface,
        bgSheet: bgSheet ?? this.bgSheet,
        bgSubtle: bgSubtle ?? this.bgSubtle,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        accentPrimary: accentPrimary ?? this.accentPrimary,
        accentWarm: accentWarm ?? this.accentWarm,
        statusSuccess: statusSuccess ?? this.statusSuccess,
        statusWarning: statusWarning ?? this.statusWarning,
        borderHairline: borderHairline ?? this.borderHairline,
        cardRadius: cardRadius ?? this.cardRadius,
        sheetRadius: sheetRadius ?? this.sheetRadius,
        bubbleRadius: bubbleRadius ?? this.bubbleRadius,
        innerCardRadius: innerCardRadius ?? this.innerCardRadius,
        borderWidth: borderWidth ?? this.borderWidth,
        minTapTarget: minTapTarget ?? this.minTapTarget,
        elevation: elevation ?? this.elevation,
        isEInk: isEInk ?? this.isEInk,
      );

  @override
  AnxEditorialTokens lerp(
    covariant ThemeExtension<AnxEditorialTokens>? other,
    double t,
  ) {
    if (other is! AnxEditorialTokens) return this;
    if (isEInk || other.isEInk) {
      return t < 0.5 ? this : other;
    }
    double lerpNum(double a, double b) => a + (b - a) * t;
    return AnxEditorialTokens(
      bgCanvas: Color.lerp(bgCanvas, other.bgCanvas, t) ?? bgCanvas,
      bgSurface: Color.lerp(bgSurface, other.bgSurface, t) ?? bgSurface,
      bgSheet: Color.lerp(bgSheet, other.bgSheet, t) ?? bgSheet,
      bgSubtle: Color.lerp(bgSubtle, other.bgSubtle, t) ?? bgSubtle,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      accentPrimary:
          Color.lerp(accentPrimary, other.accentPrimary, t) ?? accentPrimary,
      accentWarm: Color.lerp(accentWarm, other.accentWarm, t) ?? accentWarm,
      statusSuccess:
          Color.lerp(statusSuccess, other.statusSuccess, t) ?? statusSuccess,
      statusWarning:
          Color.lerp(statusWarning, other.statusWarning, t) ?? statusWarning,
      borderHairline:
          Color.lerp(borderHairline, other.borderHairline, t) ?? borderHairline,
      cardRadius: lerpNum(cardRadius, other.cardRadius),
      sheetRadius: lerpNum(sheetRadius, other.sheetRadius),
      bubbleRadius: lerpNum(bubbleRadius, other.bubbleRadius),
      innerCardRadius: lerpNum(innerCardRadius, other.innerCardRadius),
      borderWidth: lerpNum(borderWidth, other.borderWidth),
      minTapTarget: lerpNum(minTapTarget, other.minTapTarget),
      elevation: lerpNum(elevation, other.elevation),
      isEInk: t < 0.5 ? isEInk : other.isEInk,
    );
  }
}
