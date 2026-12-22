import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/theme/anx_editorial_theme.dart';
import 'package:chinese_font_library/chinese_font_library.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';

ThemeData colorSchema(
  Prefs prefsNotifier,
  BuildContext context,
  Brightness brightness,
) {
  brightness = prefsNotifier.isEInkMode
      ? Brightness.light
      : switch (prefsNotifier.themeMode) {
          ThemeMode.light => Brightness.light,
          ThemeMode.dark => Brightness.dark,
          ThemeMode.system => MediaQuery.platformBrightnessOf(context),
        };
  Color seedColor = prefsNotifier.themeColor;
  final isDark = brightness == Brightness.dark;
  final isEinkMode = prefsNotifier.isEInkMode;
  var editorialTokens = isEinkMode
      ? AnxEditorialTokens.eInk()
      : isDark
          ? AnxEditorialTokens.dark(
              trueDark: prefsNotifier.effectiveTrueDarkMode,
            )
          : AnxEditorialTokens.light();

  final gropedBackgroundColor = editorialTokens.bgCanvas;

  final colorScheme = isEinkMode
      ? const ColorScheme.light(
          primary: Colors.black,
          onPrimary: Colors.white,
          primaryContainer: Colors.black,
          onPrimaryContainer: Colors.white,
          secondary: Colors.black,
          onSecondary: Colors.white,
          secondaryContainer: Color(0xFFEAEAEA),
          onSecondaryContainer: Colors.black,
          tertiary: Colors.black,
          onTertiary: Colors.white,
          tertiaryContainer: Colors.white,
          onTertiaryContainer: Colors.black,
          error: Colors.black,
          onError: Colors.white,
          errorContainer: Colors.white,
          onErrorContainer: Colors.black,
          surface: Colors.white,
          onSurface: Colors.black,
          onSurfaceVariant: Color(0xFF222222),
          outline: Colors.black,
          outlineVariant: Colors.black87,
          shadow: Colors.transparent,
          scrim: Colors.transparent,
          inverseSurface: Colors.black,
          onInverseSurface: Colors.white,
          inversePrimary: Colors.white,
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Colors.white,
          surfaceContainer: Colors.white,
          surfaceContainerHigh: Colors.white,
          surfaceContainerHighest: Colors.white,
        )
      : switch (brightness) {
          Brightness.light => ColorScheme.fromSeed(
              seedColor: seedColor,
              brightness: Brightness.light,
              surfaceContainer: editorialTokens.bgSurface,
              surface: gropedBackgroundColor,
            ),
          Brightness.dark => ColorScheme.fromSeed(
              seedColor: seedColor,
              brightness: Brightness.dark,
              surfaceContainer: editorialTokens.bgSurface,
              surface: gropedBackgroundColor,
            ),
        };

  if (!isEinkMode && seedColor.toARGB32() != Colors.blue.toARGB32()) {
    editorialTokens = editorialTokens.copyWith(
      accentPrimary: colorScheme.primary,
    );
  }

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
              darkIsTrueBlack: prefsNotifier.effectiveTrueDarkMode,
              colorScheme: colorScheme,
            )
        };

  return themeData
      .copyWith(
          splashFactory: isEinkMode ? NoSplash.splashFactory : null,
          splashColor: isEinkMode ? Colors.transparent : null,
          highlightColor: isEinkMode ? Colors.transparent : null,
          hoverColor: isEinkMode ? Colors.transparent : null,
          shadowColor: isEinkMode ? Colors.transparent : null,
          canvasColor: isEinkMode ? Colors.white : null,
          cardColor: isEinkMode ? Colors.white : null,
          dividerColor: isEinkMode ? Colors.black54 : null,
          disabledColor: isEinkMode ? const Color(0xFF757575) : null,
          pageTransitionsTheme: isEinkMode
              ? const PageTransitionsTheme(builders: {
                  TargetPlatform.android: _NoPageTransitionsBuilder(),
                  TargetPlatform.iOS: _NoPageTransitionsBuilder(),
                  TargetPlatform.macOS: _NoPageTransitionsBuilder(),
                  TargetPlatform.windows: _NoPageTransitionsBuilder(),
                  TargetPlatform.linux: _NoPageTransitionsBuilder(),
                })
              : null,
          appBarTheme: isEinkMode
              ? const AppBarTheme(
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  surfaceTintColor: Colors.transparent,
                )
              : null,
          cardTheme: isEinkMode
              ? const CardThemeData(
                  elevation: 0,
                  color: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: Colors.black, width: 1.2),
                    borderRadius: BorderRadius.zero,
                  ),
                )
              : null,
          chipTheme: isEinkMode
              ? ChipThemeData(
                  backgroundColor: Colors.white,
                  selectedColor: Colors.black,
                  disabledColor: Colors.white,
                  checkmarkColor: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  elevation: 0,
                  pressElevation: 0,
                  side: const BorderSide(color: Colors.black, width: 1.2),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  labelStyle: const TextStyle(color: Colors.black),
                  secondaryLabelStyle: const TextStyle(color: Colors.white),
                )
              : null,
          outlinedButtonTheme: isEinkMode
              ? OutlinedButtonThemeData(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: Colors.black, width: 1.2),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                    elevation: 0,
                  ),
                )
              : null,
          filledButtonTheme: isEinkMode
              ? FilledButtonThemeData(
                  style: FilledButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.black,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                    elevation: 0,
                  ),
                )
              : null,
          popupMenuTheme: isEinkMode
              ? const PopupMenuThemeData(
                  color: Colors.white,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: Colors.black, width: 1.5),
                    borderRadius: BorderRadius.zero,
                  ),
                )
              : null,
          snackBarTheme: isEinkMode
              ? const SnackBarThemeData(
                  backgroundColor: Colors.white,
                  contentTextStyle: TextStyle(color: Colors.black),
                  actionTextColor: Colors.black,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: Colors.black, width: 1.5),
                    borderRadius: BorderRadius.zero,
                  ),
                )
              : null,
          tabBarTheme: isEinkMode
              ? const TabBarThemeData(
                  labelColor: Colors.black,
                  unselectedLabelColor: Color(0xFF333333),
                  indicatorColor: Colors.black,
                  dividerColor: Colors.black,
                  indicatorSize: TabBarIndicatorSize.tab,
                )
              : null,
          sliderTheme: isEinkMode
              ? SliderThemeData(
                  year2023: false,
                  activeTrackColor: Colors.black,
                  inactiveTrackColor: const Color(0xFFCCCCCC),
                  thumbColor: Colors.black,
                  overlayShape: SliderComponentShape.noOverlay,
                )
              : const SliderThemeData(year2023: false),
          switchTheme: isEinkMode
              ? SwitchThemeData(
                  thumbColor: WidgetStateProperty.resolveWith((states) {
                    return states.contains(WidgetState.selected)
                        ? Colors.white
                        : Colors.black;
                  }),
                  trackColor: WidgetStateProperty.resolveWith((states) {
                    return states.contains(WidgetState.selected)
                        ? Colors.black
                        : Colors.white;
                  }),
                  trackOutlineColor:
                      const WidgetStatePropertyAll(Colors.black),
                  trackOutlineWidth: const WidgetStatePropertyAll(1.5),
                )
              : null,
          progressIndicatorTheme: isEinkMode
              ? const ProgressIndicatorThemeData(
                  year2023: false,
                  color: Colors.black,
                  linearTrackColor: Color(0xFFD9D9D9),
                )
              : const ProgressIndicatorThemeData(year2023: false),
          scaffoldBackgroundColor: gropedBackgroundColor,
          bottomSheetTheme: BottomSheetThemeData(
            backgroundColor: gropedBackgroundColor,
            elevation: isEinkMode ? 0 : null,
            surfaceTintColor: isEinkMode ? Colors.transparent : null,
            shape: isEinkMode
                ? const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                    side: BorderSide(color: Colors.black, width: 1.5),
                  )
                : null,
          ),
          drawerTheme: DrawerThemeData(
            backgroundColor: gropedBackgroundColor,
            elevation: isEinkMode ? 0 : null,
            surfaceTintColor: isEinkMode ? Colors.transparent : null,
            shape: isEinkMode
                ? const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                    side: BorderSide(color: Colors.black, width: 1.5),
                  )
                : null,
          ),
          dialogTheme: DialogThemeData().copyWith(
            backgroundColor: gropedBackgroundColor,
            elevation: isEinkMode ? 0 : null,
            surfaceTintColor: isEinkMode ? Colors.transparent : null,
            shape: isEinkMode
                ? const RoundedRectangleBorder(
                    side: BorderSide(color: Colors.black, width: 1.5),
                    borderRadius: BorderRadius.zero,
                  )
                : null,
          ),
          extensions: [editorialTokens])
      .useSystemChineseFont(brightness);
}

class _NoPageTransitionsBuilder extends PageTransitionsBuilder {
  const _NoPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      child;
}
