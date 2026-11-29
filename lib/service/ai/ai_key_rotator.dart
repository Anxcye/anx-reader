import 'package:anx_reader/models/ai_provider.dart';

/// Helper class for API key rotation logic
class AiKeyRotator {
  /// Get the next available API key from the provider using round-robin strategy
  /// Returns null if no enabled, non-blank keys are available
  static String? getNextKey(AiProvider provider) {
    final enabledKeys = getEnabledKeys(provider);

    if (enabledKeys.isEmpty) {
      return null;
    }

    // Use modulo to wrap around the key index
    final index = provider.keyIndex % enabledKeys.length;
    return enabledKeys[index];
  }

  /// Check if the provider has any valid (enabled and non-empty) API keys
  static bool hasValidKey(AiProvider provider) {
    return provider.apiKeys.any((k) => k.enabled && k.key.trim().isNotEmpty);
  }

  /// Get all enabled keys for this provider
  static List<String> getEnabledKeys(AiProvider provider) {
    return provider.apiKeys
        .where((k) => k.enabled && k.key.trim().isNotEmpty)
        .map((k) => k.key)
        .toList();
  }
}
