import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/chat/chat_language.dart';

void main() {
  test('the app language only counts while the learner wrote very little', () {
    bool usesApp(List<String> texts) =>
        chatLanguageReminder(texts, 'German').contains('German');
    expect(usesApp(['おはよう！', '猫 123']), isTrue);
    expect(usesApp(['hallo']), isTrue);
    expect(usesApp(['Hi, how do I say cat?', 'ねこ']), isFalse);
    expect(usesApp(['Привет, как дела?']), isFalse);
  });
}
