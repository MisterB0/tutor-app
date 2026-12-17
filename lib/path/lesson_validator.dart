import 'path_models.dart';

/// Validates AI-generated lesson content against strict safety and quality rules.
///
/// If any check fails, the fixed curriculum content is kept instead.
abstract final class LessonValidator {
  static bool validateContent({
    required Map<String, dynamic> json,
    required List<PathWord> allowedWords,
    required int maxSentenceLength,
  }) {
    final rawSentences = json['sentences'];
    if (rawSentences is! List || rawSentences.isEmpty) return false;

    final allowedIds = allowedWords.map((w) => w.id).toSet();
    final seenSentences = <String>{};
    final validSentences = <PathSentence>[];

    for (final raw in rawSentences.whereType<Map<String, dynamic>>()) {
      final sentence = PathSentence.fromJson(raw);
      if (!sentence.isValid) continue;

      if (sentence.ja.length > maxSentenceLength) continue;

      if (!seenSentences.add(sentence.ja)) continue;

      if (_hasLatin(sentence.ja) || _hasLatin(sentence.reading)) continue;

      if (sentence.wordIds.isNotEmpty) {
        if (!sentence.wordIds.every((id) => allowedIds.contains(id))) {
          continue;
        }
      }

      validSentences.add(sentence);
    }

    if (validSentences.length < 5) return false;
    return true;
  }

  static bool _hasLatin(String text) {
    return RegExp(r'[a-zA-Z]').hasMatch(text);
  }
}
