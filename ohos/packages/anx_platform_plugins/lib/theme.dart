import 'package:flutter/material.dart';

/// FlexColorScheme's exhaustive TargetPlatform switches do not support OHOS.
/// Use the same app-provided color scheme, including true-black surfaces.
ThemeData baseReaderTheme(ColorScheme scheme, {required bool trueDarkMode}) =>
    ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
    );
