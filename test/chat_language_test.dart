import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/chat/chat_language.dart';
import 'package:tutor_app/study/learning_language.dart';

void main() {
  test('the app language only counts while the learner wrote very little', () {
    bool usesApp(List<String> texts) =>
        chatLanguageReminder(texts, 'French').contains('French');
    expect(usesApp(['おはよう！', '猫 123']), isTrue);
    expect(usesApp(['hallo']), isTrue);
    expect(usesApp(['Hi, how do I say cat?', 'ねこ']), isFalse);
    expect(usesApp(['Привет, как дела?']), isFalse);
  });

  test('a German app holds German with its own rule and reminder', () {
    expect(
      chatLanguageReminder(['Wie sagt man Danke?'], 'German'),
      contains('Antworte mir auf Deutsch'),
    );
    expect(
      chatLanguageRule(LearningLanguage.korean, 'German'),
      allOf(contains('Koreanisch'), contains('lateinischen Buchstaben')),
    );
    expect(chatLanguageRule(LearningLanguage.korean), contains('[Subject]'));
  });
}
