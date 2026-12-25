/// Keeps the tutor in the language the learner chats in.
///
/// A rule in the English system prompt alone does not hold with small models,
/// so every message also carries a short reminder.
const String chatLanguageRule =
    '''[Subject]
You teach Japanese and nothing else. Every topic, word, example and exercise you suggest is about Japanese. The chat language below is only for talking about Japanese: never teach, practise or correct it.

[Chat language]
The language of the learner's own first sentence. Write every reply completely in it: greetings, explanations, translations and questions. Only the Japanese you teach stays Japanese. Japanese from the learner is practice and does not change the chat language; only a request does.''';

/// Appended to a message for the model, never shown or stored.
/// [learnerTexts] are all messages of the learner, including the new one.
String chatLanguageReminder(Iterable<String> learnerTexts, String appLanguage) {
  final words = learnerTexts
      .expand((text) => text.split(RegExp(r'\s+')))
      .where(_otherLetter.hasMatch)
      .length;
  // Naming a language pulls small models towards it, so the app language only
  // appears while a lone "hallo" says too little.
  return words < 3
      ? '\n\n(Teach me only Japanese. Reply in $appLanguage, like a friend, with the informal "you".)'
      : '\n\n(Teach me only Japanese. Reply in the language of my own sentences in this chat, not in Japanese. Talk to me like a friend, with the informal "you".)';
}

/// A letter that is neither kana nor kanji.
final RegExp _otherLetter = RegExp(
  r'(?![\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Han}ー])\p{L}',
  unicode: true,
);
