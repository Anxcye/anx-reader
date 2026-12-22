import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/l10n/generated/L10n_en.dart';
import 'package:anx_reader/main.dart';
import 'package:flutter/widgets.dart';

/// Background services use the app's resolved locale when a navigator is
/// available. Startup, teardown, and unit tests safely fall back to English.
L10n get currentL10n {
  final context = navigatorKey.currentContext;
  if (context != null) {
    final localized = Localizations.of<L10n>(context, L10n);
    if (localized != null) return localized;
  }
  return _fallbackL10n;
}

final L10n _fallbackL10n = L10nEn();
