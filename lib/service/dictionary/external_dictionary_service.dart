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
    final uri = dictionary.buildLookupUri(
      trimmed,
      peek: AnxPlatform.isAndroid,
    );
    if (uri == null) return false;
    final context = navigatorKey.currentContext;
    final fallbackMessage = context == null
        ? null
        : L10n.of(context).externalDictionaryCopyFallback;

    try {
      if (await canLaunchUrl(uri)) {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (launched) return true;
      }
    } catch (_) {
      // Fall through to the clipboard fallback below.
    }

    await Clipboard.setData(ClipboardData(text: trimmed));
    if (fallbackMessage != null) {
      AnxToast.show(fallbackMessage);
    }
    return false;
  }
}
