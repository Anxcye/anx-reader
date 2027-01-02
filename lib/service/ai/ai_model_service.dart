import 'dart:convert';
import 'package:http/http.dart' as http;

/// Fetches the list of available model IDs from an OpenAI-compatible /models endpoint.
///
/// Returns a sorted list of model ID strings on success, or throws an exception
/// with a descriptive message on failure.
Future<List<String>> fetchAiModels({
  required String url,
  required String apiKey,
  Duration timeout = const Duration(seconds: 10),
}) async {
  final key = apiKey.trim();
  if (key.isEmpty) {
    throw ArgumentError('An API key is required to fetch models');
  }

  // Built-in providers store the full chat endpoint. Custom providers may
  // supply the API root or the models endpoint, including a query string.
  final endpoint = Uri.parse(url.trim());
  final basePath = endpoint.path
      .replaceFirst(RegExp(r'/+$'), '')
      .replaceFirst(RegExp(r'/(chat/completions|models)$'), '');

  final response = await http.get(
    endpoint.replace(path: '$basePath/models'),
    headers: {
      'Authorization': 'Bearer $key',
      'Content-Type': 'application/json',
    },
  ).timeout(timeout);

  if (response.statusCode != 200) {
    throw Exception('HTTP ${response.statusCode}: ${response.body}');
  }

  final data = jsonDecode(utf8.decode(response.bodyBytes));
  if (data is! Map || data['error'] != null || data['data'] is! List) {
    throw const FormatException('Could not read the provider model list');
  }

  final ids = (data['data'] as List).map<String>((model) {
    final id = model is Map ? model['id'] : model;
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Model entry is missing a usable id');
    }
    return id;
  }).toList();
  ids.sort();
  return ids;
}
