import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/util/speech_input.dart';

void main() {
  test('kana, kanji and punctuation do not matter', () {
    bool same(String expected, String heard) =>
        SpeechInput.matches(expected, [heard]);
    expect(same('がっこう', '学校'), isTrue);
    expect(same('わたしは がくせいです。', '私は学生です'), isTrue);
    expect(same('コーヒー', 'こーひー'), isTrue);
    expect(same('ねこ', 'いぬ'), isFalse);
    expect(SpeechInput.matches('ねこ', const []), isFalse);
    expect(same('일', '1'), isTrue);
    expect(same('일', '2'), isFalse);
    expect(same('화장실이 어디예요?', '화장실이 어디에요'), isTrue);
  });
}
