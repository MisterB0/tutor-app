import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/chat/chat_language.dart';

void main() {
  test('the app language only counts while the learner wrote just Japanese', () {
    String remind(List<String> texts) => chatLanguageReminder(texts, 'German');
    expect(remind(['おはよう！', '猫 123']), contains('(Reply in German'));
    expect(remind([]), contains('(Reply in German'));
    expect(remind(['Hi, how do I say cat?', 'ねこ']), isNot(contains('(Reply in German')));
    expect(remind(['Привет']), isNot(contains('(Reply in German')));
  });
}
