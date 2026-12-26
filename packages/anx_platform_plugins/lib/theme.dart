import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';

ThemeData baseReaderTheme(ColorScheme scheme, {required bool trueDarkMode}) =>
    scheme.brightness == Brightness.dark
        ? FlexThemeData.dark(
            useMaterial3: true,
            swapLegacyOnMaterial3: true,
            darkIsTrueBlack: trueDarkMode,
            colorScheme: scheme,
          )
        : FlexThemeData.light(
            useMaterial3: true,
            swapLegacyOnMaterial3: true,
            colorScheme: scheme,
          );
