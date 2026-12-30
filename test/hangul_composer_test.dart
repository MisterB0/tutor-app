import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/kana/hangul_composer.dart';

void main() {
  String type(String letters) => composeHangul(letters.split(''));

  test('letters join like on a Korean keyboard', () {
    expect(type(''), '');
    expect(type('ㅎ'), 'ㅎ');
    expect(type('ㅎㅏ'), '하');
    expect(type('ㅎㅏㄴ'), '한');
    expect(type('ㅎㅏㄴㅏ'), '하나');
    expect(type('ㅇㅗㅏ'), '와');
    expect(type('ㄷㅏㄹㄱ'), '닭');
    expect(type('ㄷㅏㄹㄱㅣ'), '달기');
    expect(type('ㅏㄱ'), 'ㅏㄱ');
    expect(type('ㄱㄱㅏ'), 'ㄱ가');
    expect(type('ㅇㅏㅃㅏ'), '아빠');
    expect(type('ㅇㅣㅆㅇㅓㅇㅛ'), '있어요');
  });

  test('every syllable can be taken apart and put together again', () {
    for (var code = 0xAC00; code <= 0xD7A3; code++) {
      final syllable = String.fromCharCode(code);
      expect(composeHangul(hangulLetters(syllable)), syllable);
    }
  });

  test('every word of the Korean course can be built', () {
    final course = jsonDecode(
      File('assets/path/curriculum_ko.json').readAsStringSync(),
    );
    var words = 0;
    for (final unit in course['units'] as List) {
      for (final node in unit['nodes'] as List) {
        for (final word in node['words'] as List? ?? const []) {
          final writing = '${word['writing']}';
          if (!isHangulWord(writing)) continue;
          words++;
          expect(
            composeHangul(writing.split('').expand(hangulLetters)),
            writing,
          );
        }
      }
    }
    expect(words, greaterThan(100));
  });
}
