import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/chat/answer_check.dart';

void main() {
  const words = {
    '学生': ['がくせい'],
    '水': ['みず'],
    '猫': ['ねこ', 'ネコ'],
  };
  Future<String> fix(String text) =>
      fixReadings(text, (word) async => words[word] ?? const []);

  test('only a reading the dictionary does not know is replaced', () async {
    expect(await fix('私は学生 (がくせえ) です。'), '私は学生 (がくせえ) です。');
    expect(await fix('1. 学生 (がくせえ)'), '1. 学生 (がくせい)');
    expect(await fix('猫（ネコ）と猫（ねこ）'), '猫（ネコ）と猫（ねこ）');
    expect(await fix('お水 (おみず)、犬 (いぬ)'), 'お水 (おみず)、犬 (いぬ)');
  });

  test('a review reply replaces the answer only when it is a whole one', () {
    const answer = 'Neko means dog. It is a common word.';
    expect(reviewedAnswer(answer, 'OK'), answer);
    expect(reviewedAnswer(answer, 'Looks fine.'), answer);
    const better = 'Neko means cat. It is a common word.';
    expect(reviewedAnswer(answer, better), better);
  });
}
