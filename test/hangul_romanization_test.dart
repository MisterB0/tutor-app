import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/kana/romaji.dart';

void main() {
  test('writes Korean in Revised Romanization', () {
    const words = {
      '안녕하세요': 'annyeonghaseyo',
      '감사합니다': 'gamsahamnida',
      '한국어': 'hangugeo',
      '좋아요': 'joayo',
      '좋다': 'jota',
      '많이': 'mani',
      '빨리': 'ppalli',
      '설날': 'seollal',
      '읽어요': 'ilgeoyo',
      '물 주세요': 'mul juseyo',
    };
    for (final MapEntry(key: hangul, value: latin) in words.entries) {
      expect(Romaji.toRomaji(hangul), latin, reason: hangul);
    }
  });
}
