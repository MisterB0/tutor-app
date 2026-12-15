/// Shared helpers for reading structured JSON from a local language model.
///
/// Small models wrap JSON in prose or markdown fences and occasionally return
/// broken objects. The helpers here are deliberately lenient about the wrapper
/// but strict about the result being a JSON object.
library;

import 'dart:convert';

/// Returns the first complete JSON object found in [response], or null.
///
/// Markdown fences are stripped, then everything before the first `{` and after
/// the last `}` is ignored. Behaviour matches the chat's original decoder.
Map<String, dynamic>? decodeJsonObject(String response) {
  try {
    final clean = response
        .replaceAll(RegExp(r'^```(?:json)?\s*|\s*```$', multiLine: true), '')
        .trim();
    final start = clean.indexOf('{');
    final end = clean.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    final decoded = jsonDecode(clean.substring(start, end + 1));
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}

/// True when [payload] contains at least one usable card or question.
bool hasUsableActivity(Map<String, dynamic>? payload, String? toolName) {
  if (payload == null) return false;
  final items = payload[toolName == 'Flashcards' ? 'cards' : 'questions'];
  return items is List && items.whereType<Map<String, dynamic>>().isNotEmpty;
}

/// Prompt suffix for the one repair attempt after invalid JSON.
const String jsonRepairSuffix =
    '\n\nYour previous reply was not valid JSON. Reply again with ONLY the JSON object.';
