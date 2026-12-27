import 'dart:math' as math;
import 'package:flutter/widgets.dart';

enum Display { liquid, soft, ink }

/// Opt-in visual trials for the developer preview.
enum StudyStyle {
  paper(Color(0xffa43d27), 5),
  space(Color(0xff202327), 10),
  light(Color(0xff4254ab), 24);

  const StudyStyle(this.seed, this.radius);
  final Color seed;
  final int radius;
}

/// Derive readable controls without changing the color selected by the user.
Color readableAccent(Color seed, bool dark) {
  final end = dark ? const Color(0xffffffff) : const Color(0xff000000);
  for (var i = 0; i <= 20; i++) {
    final tone = Color.lerp(seed, end, i / 20)!;
    final light = tone.computeLuminance();
    if (dark ? light >= .36 : light <= .145) return tone;
  }
  return end;
}

/// Render quality, brightness and motion are independent preferences.
class AnxTheme extends InheritedWidget {
  static const double defaultCornerRadius = 32;

  const AnxTheme({
    required this.display,
    required bool motion,
    bool dark = false,
    this.accentColor,
    this.study,
    this.cornerRadius = defaultCornerRadius,
    required super.child,
    super.key,
  }) : motion = motion && display != Display.ink,
       dark = dark && display != Display.ink;

  final Display display;
  final Color? accentColor;
  final StudyStyle? study;
  bool get paper => study == StudyStyle.paper;
  bool get airy => study == StudyStyle.space;
  bool get luminous => study == StudyStyle.light && !ink;
  TextStyle heading(double size, {int weight = 700}) =>
      type(
        size,
        weight: weight,
        color: text,
        spacing: paper ? .5 : -.6,
      ).copyWith(
        fontFamily: paper ? 'SourceHanSerif' : 'AnxSans',
        fontFamilyFallback: const ['AnxSans', 'packages/anx_reader_ui/AnxSans'],
      );
  final double? cornerRadius;

  BorderRadius corners(double original, {double scale = 1}) =>
      BorderRadius.circular(
        cornerRadius == null
            ? original
            : math.min(original, cornerRadius! * scale),
      );
  Color tint(double amount) => ink ? panel : Color.lerp(panel, accent, amount)!;
  final bool dark, motion;
  bool get ink => display == Display.ink;
  bool get liquid => display == Display.liquid;

  static AnxTheme of(BuildContext context) => maybeOf(context)!;

  static AnxTheme? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AnxTheme>();

  Color get canvas {
    if (ink) return panel;
    if (paper) return dark ? const Color(0xff201e1a) : const Color(0xfff7f4ec);
    if (airy) return dark ? const Color(0xff101113) : const Color(0xffffffff);
    if (luminous) {
      return dark ? const Color(0xff141520) : const Color(0xfff5f7fc);
    }
    return accentColor != null
        ? Color.lerp(
            dark ? const Color(0xff101213) : const Color(0xfffcfcfb),
            accent,
            dark ? .025 : .021,
          )!
        : dark
        ? const Color(0xff121315)
        : const Color(0xfff8f9fb);
  }

  Color get panel => dark ? const Color(0xff25262c) : const Color(0xffffffff);
  Color get text => paper && !ink
      ? (dark ? const Color(0xfff6f1e6) : const Color(0xff302d29))
      : ink
      ? const Color(0xff000000)
      : dark
      ? const Color(0xfff5f6fb)
      : const Color(0xff181b24);
  Color get secondary => paper && !ink
      ? (dark ? const Color(0xffc3bdb2) : const Color(0xff6d685e))
      : ink
      ? text
      : dark
      ? const Color(0xffbec1cc)
      : const Color(0xff606574);
  Color get accent => ink
      ? text
      : accentColor ??
            (dark ? const Color(0xff9cafff) : const Color(0xff344cec));
  Color get onAccent => dark && accentColor != null
      ? const Color(0xff101213)
      : dark
      ? const Color(0xff0e1c4c)
      : const Color(0xffffffff);
  Color get wash => ink
      ? panel
      : accentColor != null
      ? tint(dark ? .13 : .09)
      : dark
      ? const Color(0xff3c3d44)
      : const Color(0xffdfe2ea);
  Color get line => ink
      ? text
      : accentColor != null
      ? Color.lerp(panel, text, dark ? .14 : .095)!
      : dark
      ? const Color(0xff404148)
      : const Color(0xffe2e4ea);
  Color get track => ink
      ? text
      : dark
      ? const Color(0xff5a5c69)
      : const Color(0xffd7d9e1);

  @override
  bool updateShouldNotify(AnxTheme oldWidget) =>
      oldWidget.accentColor != accentColor ||
      oldWidget.cornerRadius != cornerRadius ||
      oldWidget.display != display ||
      oldWidget.dark != dark ||
      oldWidget.motion != motion ||
      oldWidget.study != study;
}

TextStyle type(
  double size, {
  Color? color,
  int weight = 500,
  double? spacing,
}) => TextStyle(
  decoration: TextDecoration.none,
  fontFamily: 'AnxSans',
  fontFamilyFallback: const ['packages/anx_reader_ui/AnxSans'],
  color: color,
  fontSize: size,
  fontWeight: FontWeight.values[(weight ~/ 100) - 1],
  fontVariations: [FontVariation('wght', weight.toDouble())],
  letterSpacing: spacing,
  height: 1.4,
);

/// Static mode removes active animation controllers immediately.
class AnxTween extends StatelessWidget {
  const AnxTween(this.value, this.builder, {this.ms = 205, super.key});
  final double value;
  final Widget Function(double) builder;
  final int ms;
  @override
  Widget build(BuildContext context) {
    final s = AnxTheme.of(context);
    if (!s.motion || MediaQuery.disableAnimationsOf(context)) {
      return builder(value);
    }
    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: s.liquid ? ms : (ms * .75).round()),
      curve: s.liquid ? const Cubic(.2, .82, .25, 1) : Curves.easeOutCubic,
      tween: Tween(end: value),
      builder: (_, t, _) => builder(t),
    );
  }
}

/// Short releases for direct manipulation, longer travel for layered surfaces.
abstract final class AnxMotion {
  static const settle = Cubic(.2, .82, .22, 1);
  static const enter = Duration(milliseconds: 310);
  static const exit = Duration(milliseconds: 185);
  static const roll = Duration(milliseconds: 440);
}
