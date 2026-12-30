import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/chat/chat_language.dart';
import 'package:tutor_app/chat/tutor_prompts.dart';
import 'package:tutor_app/study/learning_language.dart';

void main() {
  test('every language has prompts about itself only', () {
    for (final language in LearningLanguage.values) {
      final name = language.englishName;
      final prompts = [
        TutorPrompts.system(language),
        chatLanguageRule(language),
        TutorPrompts.flashcards(language, 'food'),
        TutorPrompts.quiz(language, 'food'),
        TutorPrompts.imageQuestion(language),
        TutorPrompts.chatTitle(language),
        chatLanguageReminder(['hallo'], 'English', learning: language),
      ];
      for (final prompt in prompts) {
        expect(prompt, contains(name));
        if (!language.isJapanese) expect(prompt, isNot(contains('Japanese')));
      }
      expect(TutorPrompts.system(language).length, inInclusiveRange(20, 8000));
    }
    expect(LearningLanguage.fromCode('ko'), LearningLanguage.korean);
    expect(LearningLanguage.fromCode(null), LearningLanguage.japanese);
  });

  test('words of the learned language do not set the chat language', () {
    String reminder(LearningLanguage language, String text) =>
        chatLanguageReminder([text], 'English', learning: language);
    const korean = '안녕하세요 반갑습니다 감사합니다';
    expect(reminder(LearningLanguage.korean, korean), contains('English'));
    expect(
      reminder(LearningLanguage.korean, 'what does this mean'),
      contains('my own sentences'),
    );
  });
}
