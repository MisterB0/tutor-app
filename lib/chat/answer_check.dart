/// Checks of a finished tutor answer: readings against the dictionary, and an
/// optional second pass by the model itself.
library;

import '../study/learning_language.dart';

/// A word in kanji followed by its reading in brackets, like 学生 (がくせい).
/// The word must not follow other Japanese: in お水 (おみず) the match would
/// only be 水.
final RegExp _reading = RegExp(
  r'(?<![\u3040-\u30ff\u3400-\u9fff々])'
  r'([\u3400-\u9fff々][\u3040-\u309f\u3400-\u9fff々]*)'
  r'(\s?[（(])([\u3041-\u30ffー]+)([)）])',
);

/// Replaces readings the dictionary does not know for that word.
/// [readingsOf] returns null or nothing for a word it does not have.
Future<String> fixReadings(
  String answer,
  Future<List<String>> Function(String word) readingsOf,
) async {
  var result = answer;
  for (final match in _reading.allMatches(answer)) {
    final readings = await readingsOf(match[1]!);
    if (readings.isEmpty ||
        readings.any((r) => _hiragana(r) == _hiragana(match[3]!))) {
      continue;
    }
    result = result.replaceAll(
      match[0]!,
      '${match[1]}${match[2]}${readings.first}${match[4]}',
    );
  }
  return result;
}

String _hiragana(String kana) => String.fromCharCodes(
  kana.runes.map((r) => r >= 0x30a1 && r <= 0x30f6 ? r - 0x60 : r),
);

/// Sent after an answer, in the same conversation.
String get reviewPrompt =>
    '(Check your last answer for mistakes in the ${LearningLanguage.current.englishName}, the readings, the meanings and the logic. If there is no mistake, reply with exactly: OK. Otherwise reply with the whole corrected answer, in the same language, and nothing else.)';

/// The answer to keep after the review: [reply] when it is a full corrected
/// answer, otherwise [answer].
String reviewedAnswer(String answer, String reply) {
  final corrected = reply.trim();
  // A short reply is a verdict or a remark, never the whole answer.
  if (corrected.startsWith('OK') || corrected.length < answer.length / 2) {
    return answer;
  }
  return corrected;
}
