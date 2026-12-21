import 'package:flutter/widgets.dart';

enum Display { liquid, soft, ink }

/// Render quality, brightness and motion are independent preferences.
class AnxTheme extends InheritedWidget {
  const AnxTheme({
    required this.display,
    required bool motion,
    bool dark = false,
    required super.child,
    super.key,
  }) : motion = motion && display != Display.ink,
       dark = dark && display != Display.ink;

  final Display display;
  final bool dark, motion;
  bool get ink => display == Display.ink;
  bool get liquid => display == Display.liquid;

  static AnxTheme of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AnxTheme>()!;

  Color get canvas => dark ? const Color(0xff121315) : const Color(0xfff8f9fb);
  Color get panel => dark ? const Color(0xff25262c) : const Color(0xffffffff);
  Color get text => ink
      ? const Color(0xff000000)
      : dark
      ? const Color(0xfff5f6fb)
      : const Color(0xff181b24);
  Color get secondary => ink
      ? text
      : dark
      ? const Color(0xffbec1cc)
      : const Color(0xff606574);
  Color get accent => ink
      ? text
      : dark
      ? const Color(0xff9cafff)
      : const Color(0xff344cec);
  Color get onAccent => dark ? const Color(0xff0e1c4c) : const Color(0xffffffff);
  Color get wash => ink
      ? panel
      : dark
      ? const Color(0xff3c3d44)
      : const Color(0xffdfe2ea);
  Color get line => ink
      ? text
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
      oldWidget.display != display || oldWidget.dark != dark || oldWidget.motion != motion;
}

TextStyle type(double size, {Color? color, int weight = 500, double? spacing}) => TextStyle(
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
    if (!s.motion) return builder(value);
    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: s.liquid ? ms : (ms * .75).round()),
      curve: s.liquid ? const Cubic(.2, .82, .25, 1) : Curves.easeOutCubic,
      tween: Tween(end: value),
      builder: (_, t, _) => builder(t),
    );
  }
}
