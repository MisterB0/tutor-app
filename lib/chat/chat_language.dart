/// Keeps the tutor in the language the learner chats in.
///
/// A rule in the English system prompt alone does not hold with small models,
/// so every message also carries a short reminder.
String chatLanguageRule(String appLanguage) =>
    '''[Chat language]
The language of the learner's own first sentence, for example German after "hallo" or French after "bonjour". Write every reply completely in it: greetings, explanations, translations and questions. Only the Japanese you teach stays Japanese. Japanese from the learner is practice and does not change the chat language; only a request does. If the learner has written only Japanese so far, use $appLanguage.''';

/// Appended to a message for the model, never shown or stored.
/// [learnerTexts] are all messages of the learner, including the new one.
String chatLanguageReminder(Iterable<String> learnerTexts, String appLanguage) {
  final onlyJapanese = !learnerTexts.any(_otherLetter.hasMatch);
  return onlyJapanese
      ? '\n\n(Reply in $appLanguage. My Japanese is practice.)'
      : '\n\n(Reply completely in the language of my own sentences in this chat, not in Japanese. If that language is unclear, reply in $appLanguage.)';
}

/// A letter that is neither kana nor kanji.
final RegExp _otherLetter = RegExp(
  r'(?![\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Han}ー])\p{L}',
  unicode: true,
);
