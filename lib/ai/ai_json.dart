/// Shared helpers for reading structured JSON from a local language model.
///
/// Small models wrap JSON in prose or markdown fences and occasionally return
/// broken objects. The helpers here are deliberately lenient about the wrapper
/// but strict about the result being a JSON object.
library;

import 'dart:convert';

/// Returns the first complete JSON object found in [response], or null.
///
/// Markdown fences are stripped, then the first balanced `{...}` object
/// (respecting strings and escaped quotes) is decoded. If that candidate is
/// not valid JSON, later `{` positions are tried so braces in surrounding
/// prose do not hide the real object.
Map<String, dynamic>? decodeJsonObject(String response) {
  try {
    final clean = response
        .replaceAll(RegExp(r'^```(?:json)?\s*|\s*```$', multiLine: true), '')
        .trim();
    var searchFrom = 0;
    while (searchFrom < clean.length) {
      final start = clean.indexOf('{', searchFrom);
      if (start < 0) return null;
      final candidate = _firstBalancedObject(clean, start);
      if (candidate != null) {
        try {
          final decoded = jsonDecode(candidate);
          if (decoded is Map<String, dynamic>) return decoded;
        } catch (_) {
          // Try the next opening brace.
        }
      }
      searchFrom = start + 1;
    }
    return null;
  } catch (_) {
    return null;
  }
}

String? _firstBalancedObject(String source, int start) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (var i = start; i < source.length; i++) {
    final unit = source.codeUnitAt(i);
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (unit == 0x5C) {
        escaped = true;
      } else if (unit == 0x22) {
        inString = false;
      }
      continue;
    }
    if (unit == 0x22) {
      inString = true;
    } else if (unit == 0x7B) {
      depth++;
    } else if (unit == 0x7D) {
      depth--;
      if (depth == 0) return source.substring(start, i + 1);
      if (depth < 0) return null;
    }
  }
  return null;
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
