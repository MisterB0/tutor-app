import '../study/learning_language.dart';
import 'chat_language_texts.dart';

/// Keeps the tutor in the language the learner chats in.
///
/// A rule in the English system prompt alone does not hold with small models,
/// so every message also carries a short reminder.
String chatLanguageRule([LearningLanguage? learning, String? appLanguage]) {
  final language = learning ?? LearningLanguage.current;
  final name = language.englishName;
  final own = chatLanguageTexts[appLanguage];
  if (own != null) return own.rule(language);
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
  final own = chatLanguageTexts[appLanguage];
  if (own != null) return '\n\n(${own.reminder(language)})';
  return words < 3
      ? '\n\n(Teach me only $name. Reply in $appLanguage, like a friend, with the informal "you".)'
      : '\n\n(Teach me only $name. Reply in the language of my own sentences in this chat, not in $name. Talk to me like a friend, with the informal "you".)';
}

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
