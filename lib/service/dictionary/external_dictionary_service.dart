import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/main.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the selected text in the configured external dictionary app.
///
/// When the dictionary app is not installed (or the URL cannot be handled) the
/// text is copied to the clipboard so the lookup is not lost.
class ExternalDictionaryService {
  /// Opens [text] in the configured external dictionary.
  ///
  /// Returns true when the dictionary app handled the lookup. Unknown or
  /// unsupported platforms fall back to copying the text to the clipboard.
  static Future<bool> lookup(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final dictionary = Prefs().externalDictionary;
    if (!dictionary.isEnabled) return false;
    final context = navigatorKey.currentContext;
    final l10n = context == null ? null : L10n.of(context);
    try {
      final uri = dictionary.buildLookupUri(
        trimmed,
        peek: AnxPlatform.isAndroid,
      );
      if (uri != null) {
        // Launch directly instead of asking canLaunchUrl() first.
        // canLaunchUrl() depends on PackageManager.resolveActivity(), which
        // returns null for custom schemes on some Android-based ROMs (for
        // example HarmonyOS) even when the scheme is declared in <queries>.
        // launchUrl() is the actual user action and reports a missing
        // handler by returning false or throwing PlatformException, so it is
        // the reliable check.
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (launched) return true;
      }
    } catch (_) {
      // Fall through to the clipboard fallback below.
    }

    try {
      await Clipboard.setData(ClipboardData(text: trimmed));
      if (l10n != null) AnxToast.show(l10n.externalDictionaryCopyFallback);
    } catch (_) {
      // Some platforms do not implement the clipboard channel either.
      // Never show a successful copy toast if the copy did not happen.
      if (l10n != null) AnxToast.show(l10n.commonFailed);
    }
    return false;
  }
}
