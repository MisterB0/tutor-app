import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/study/spoken_match.dart';

void main() {
  SpokenVerdict? verdict(String expected, String heard) =>
      SpokenMatch.of(expected, [heard])?.verdict;
  const right = SpokenVerdict.right;
  const almost = SpokenVerdict.almost;
  const different = SpokenVerdict.different;

  test('kana, kanji, punctuation and digits do not matter', () {
    expect(verdict('がっこう', '学校'), right);
    expect(verdict('わたしは がくせいです。', '私は学生です'), right);
    expect(verdict('コーヒー', 'こーひー'), right);
    expect(verdict('일', '1'), right);
    expect(verdict('일', '2'), isNot(right));
    expect(SpokenMatch.of('ねこ', const []), isNull);
  });

  test('what sounds the same is right', () {
    expect(verdict('화장실이 어디예요?', '화장실이 어디에요'), right);
    expect(verdict('네', '내'), right);
    expect(verdict('한국어', '한구거'), right);
  });

  test('small slips are almost right, other words are not', () {
    expect(verdict('감사합니다', '캄사함니다'), almost);
    expect(verdict('저', '처'), almost);
    expect(verdict('안녕하세요', '안녕하세오'), almost);
    expect(verdict('ありがとう', 'ありかと'), almost);
    expect(verdict('gracias', 'grasias'), almost);
    expect(verdict('coffee', 'cofee'), almost);
    expect(verdict('ねこ', 'いぬ'), different);
    expect(verdict('물', '집'), different);
    expect(verdict('안녕하세요', '감사합니다'), different);
    expect(verdict('hello', 'water'), different);
  });

  test('marks the part that sounded different', () {
    expect(SpokenMatch.of('저는 학생이에요', ['저는 학샌이에요'])!.off, {4});
    expect(SpokenMatch.of('감사합니다', ['캄사합니다'])!.off, {0});
    expect(SpokenMatch.of('감사합니다', ['감사합니다'])!.off, isEmpty);
  });

  test('takes the closest of all guesses', () {
    final match = SpokenMatch.of('물', ['노', '불', '집'])!;
    expect(match.heard, '불');
  });
}
