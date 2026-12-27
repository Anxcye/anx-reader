import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:flutter/material.dart';

/// A dictionary app that can be opened through its public URL scheme.
///
/// Anx Reader only hands the selected text over to the installed app; it does
/// not read or render the dictionary result itself.
enum ExternalDictionary {
  none,
  eudic,
  eudicFr,
  eudicDe,
  eudicEs;

  String? get scheme {
    switch (this) {
      case ExternalDictionary.none:
        return null;
      case ExternalDictionary.eudic:
        return 'eudic';
      case ExternalDictionary.eudicFr:
        return 'eudic-fr';
      case ExternalDictionary.eudicDe:
        return 'eudic-de';
      case ExternalDictionary.eudicEs:
        return 'eudic-es';
    }
  }

  bool get isEnabled => this != ExternalDictionary.none;

  String getLabel(BuildContext context) {
    switch (this) {
      case ExternalDictionary.none:
        return L10n.of(context).externalDictionaryNone;
      case ExternalDictionary.eudic:
        return L10n.of(context).externalDictionaryEudic;
      case ExternalDictionary.eudicFr:
        return L10n.of(context).externalDictionaryEudicFr;
      case ExternalDictionary.eudicDe:
        return L10n.of(context).externalDictionaryEudicDe;
      case ExternalDictionary.eudicEs:
        return L10n.of(context).externalDictionaryEudicEs;
    }
  }

  /// Builds the lookup URL for [text].
  ///
  /// Eudic's `peek` action shows a floating window on Android, while `dict`
  /// opens the full dictionary UI. Other platforms / apps use `dict`.
  Uri? buildLookupUri(String text, {bool peek = false}) {
    final scheme = this.scheme;
    final query = text.trim();
    // A URI normalizes a path consisting only of "." or ".." away. Do not
    // accidentally launch the dictionary with an empty lookup in this case.
    if (scheme == null || query.isEmpty || query == '.' || query == '..') {
      return null;
    }
    return Uri(
        scheme: scheme, host: peek ? 'peek' : 'dict', pathSegments: [query]);
  }

  static ExternalDictionary fromName(String? name) {
    for (final value in ExternalDictionary.values) {
      if (value.name == name) return value;
    }
    return ExternalDictionary.none;
  }
}
