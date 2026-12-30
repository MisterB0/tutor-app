import '../study/learning_language.dart';

/// Keeps the tutor in the language the learner chats in.
///
/// A rule in the English system prompt alone does not hold with small models,
/// so every message also carries a short reminder.
String chatLanguageRule([LearningLanguage? learning, String? appLanguage]) {
  final language = learning ?? LearningLanguage.current;
  final name = language.englishName;
  if (appLanguage == 'German') return _germanRule(language);
  return '''[Subject]
You teach $name and nothing else. Every topic, word, example and exercise you suggest is about $name. The chat language below is only for talking about $name: never teach, practise or correct it.

[Chat language]
The language of the learner's own first sentence. Write every reply completely in it: greetings, explanations, translations and questions. Only the $name you teach stays $name. $name from the learner is practice and does not change the chat language; only a request does.''';
}

/// Appended to a message for the model, never shown or stored.
/// [learnerTexts] are all messages of the learner, including the new one.
String chatLanguageReminder(
  Iterable<String> learnerTexts,
  String appLanguage, {
  LearningLanguage? learning,
}) {
  final language = learning ?? LearningLanguage.current;
  final name = language.englishName;
  // Letters of the learned language say nothing about the chat language. Latin
  // ones cannot be told apart, so they all count.
  final counted = switch (language) {
    LearningLanguage.japanese => _otherThanJapanese,
    LearningLanguage.korean => _otherThanKorean,
    _ => _anyLetter,
  };
  final words = learnerTexts
      .expand((text) => text.split(RegExp(r'\s+')))
      .where(counted.hasMatch)
      .length;
  // A rule in English is not enough for a small model: with a German learner it
  // drifts into the taught language. The reminder in German holds it.
  if (appLanguage == 'German') {
    return '\n\n(Antworte mir auf Deutsch und duze mich. ${_germanName[language]} nur für die Wörter und Beispiele, die du mir beibringst.)';
  }
  return words < 3
      ? '\n\n(Teach me only $name. Reply in $appLanguage, like a friend, with the informal "you".)'
      : '\n\n(Teach me only $name. Reply in the language of my own sentences in this chat, not in $name. Talk to me like a friend, with the informal "you".)';
}

/// The same rule in German, for a German app. A small model follows the
/// language it is addressed in far more than a rule about it.
String _germanRule(LearningLanguage language) {
  final name = _germanName[language]!;
  final latin = switch (language) {
    LearningLanguage.japanese ||
    LearningLanguage.korean => ', die Aussprache in lateinischen Buchstaben',
    _ => '',
  };
  return '''[Fach]
Du bringst $name bei und nichts anderes. Jedes Thema, Wort, Beispiel und jede Übung gehört zu $name.

[Chatsprache]
Du sprichst Deutsch. Schreibe jede Antwort auf Deutsch, auch Erklärungen und Fragen. Auf $name stehen nur die Wörter und Beispielsätze, die du beibringst, jeweils mit der deutschen Bedeutung. Duze dein Gegenüber. Nur wenn es selbst in einer anderen Sprache schreibt oder darum bittet, wechselst du.

[Für Anfänger]
Fragt jemand, wie man etwas sagt, nenne zuerst die Antwort: das Wort auf $name$latin und die Bedeutung. Frage nie nach Wörtern, die du noch nicht beigebracht hast. Sagt jemand, dass er etwas nicht versteht, erkläre deine letzte Antwort einfacher und übersetze den Satz nicht. Begrüße nur, wenn du begrüßt wirst, und antworte sonst direkt.''';
}

const _germanName = {
  LearningLanguage.japanese: 'Japanisch',
  LearningLanguage.korean: 'Koreanisch',
  LearningLanguage.spanish: 'Spanisch',
  LearningLanguage.english: 'Englisch',
};

/// A letter that is neither kana nor kanji.
final RegExp _otherThanJapanese = RegExp(
  r'(?![\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Han}ー])\p{L}',
  unicode: true,
);
final RegExp _otherThanKorean = RegExp(
  r'(?!\p{Script=Hangul})\p{L}',
  unicode: true,
);
final RegExp _anyLetter = RegExp(r'\p{L}', unicode: true);
