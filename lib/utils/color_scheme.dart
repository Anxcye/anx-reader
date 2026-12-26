import 'package:anx_reader_ui/widgets/theme.dart' show readableAccent;
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:chinese_font_library/chinese_font_library.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';

ThemeData colorSchema(
  Prefs prefsNotifier,
  BuildContext context,
  Brightness brightness,
) {
  brightness = prefsNotifier.eInkMode
      ? Brightness.light
      : switch (prefsNotifier.themeMode) {
          ThemeMode.light => Brightness.light,
          ThemeMode.dark => Brightness.dark,
          ThemeMode.system => MediaQuery.platformBrightnessOf(context),
        };
  Color seedColor = prefsNotifier.themeColor;
  final isDark = brightness == Brightness.dark;
  final isEinkMode = prefsNotifier.eInkMode;

  final lightGropedBackground = Color.lerp(
    const Color(0xfff7f8f8),
    seedColor,
    .026,
  )!;
  final darkGropedBackground =
      prefsNotifier.trueDarkMode ? Colors.black : const Color(0xff17191d);
  final gropedBackgroundColor = isEinkMode
      ? Colors.white
      : isDark
          ? darkGropedBackground
          : lightGropedBackground;

  final colorScheme = isEinkMode
      ? const ColorScheme.light(
          primary: Colors.black,
          onPrimary: Colors.white,
          primaryContainer: Colors.grey,
          onPrimaryContainer: Colors.black,
          secondary: Colors.grey,
          onSecondary: Colors.white,
          secondaryContainer: Colors.black12,
          onSecondaryContainer: Colors.black,
          surface: Colors.white,
          onSurface: Colors.black,
        )
      : switch (brightness) {
          Brightness.light => ColorScheme.fromSeed(
              seedColor: seedColor,
              brightness: Brightness.light,
              surfaceContainer: Color(0xFFFFFFFF),
              surface: lightGropedBackground,
            ),
          Brightness.dark => ColorScheme.fromSeed(
              seedColor: seedColor,
              brightness: Brightness.dark,
              surfaceContainer: const Color(0xff25262c),
              surface: darkGropedBackground,
            ),
        };

  ThemeData themeData = isEinkMode
      ? FlexThemeData.light(
          useMaterial3: true,
          swapLegacyOnMaterial3: true,
          colorScheme: colorScheme)
      : switch (brightness) {
          Brightness.light => FlexThemeData.light(
              useMaterial3: true,
              swapLegacyOnMaterial3: true,
              colorScheme: colorScheme,
            ),
          Brightness.dark => FlexThemeData.dark(
              useMaterial3: true,
              swapLegacyOnMaterial3: true,
              darkIsTrueBlack: prefsNotifier.trueDarkMode,
              colorScheme: colorScheme,
            )
        };

  final radius = BorderRadius.circular(prefsNotifier.componentRadius);
  final panel = isEinkMode
      ? Colors.white
      : isDark
          ? const Color(0xff25262c)
          : Colors.white;
  final accent = isEinkMode ? Colors.black : readableAccent(seedColor, isDark);
  final outline =
      BorderSide(color: isEinkMode ? Colors.black : colorScheme.outlineVariant);
  final motion = prefsNotifier.componentMotion &&
      !isEinkMode &&
      !MediaQuery.disableAnimationsOf(context);
  final buttonShape = RoundedRectangleBorder(borderRadius: radius * .82);
  final buttonStyle = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(48, 46)),
    animationDuration:
        motion ? const Duration(milliseconds: 180) : Duration.zero,
    shape: WidgetStatePropertyAll(buttonShape),
    splashFactory: NoSplash.splashFactory,
  );
  final foreground =
      isDark && !isEinkMode ? const Color(0xff101213) : Colors.white;
  return themeData
      .copyWith(
        sliderTheme: const SliderThemeData(year2023: false),
        progressIndicatorTheme:
            const ProgressIndicatorThemeData(year2023: false),
        scaffoldBackgroundColor: gropedBackgroundColor,
        filledButtonTheme: FilledButtonThemeData(
            style: buttonStyle.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled) ? null : accent),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled) ? null : foreground),
        )),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: buttonStyle.copyWith(
          side: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled) ? null : outline),
        )),
        textButtonTheme: TextButtonThemeData(style: buttonStyle),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: panel,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: radius.topLeft),
            side: outline,
          ),
        ),
        drawerTheme:
            DrawerThemeData().copyWith(backgroundColor: gropedBackgroundColor),
        dialogTheme: DialogThemeData(
          backgroundColor: panel,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: radius, side: outline),
        ),
        // #986: strip Material motion on e-ink to avoid ghosting / extra refreshes
        splashFactory: isEinkMode ? NoSplash.splashFactory : null,
        highlightColor: isEinkMode ? Colors.transparent : null,
        pageTransitionsTheme: isEinkMode
            ? PageTransitionsTheme(
                builders: {
                  for (final platform in TargetPlatform.values)
                    platform: const _NoAnimationPageTransitionsBuilder(),
                },
              )
            : themeData.pageTransitionsTheme,
      )
      .useSystemChineseFont(brightness);
}

class _NoAnimationPageTransitionsBuilder extends PageTransitionsBuilder {
  const _NoAnimationPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }
}
