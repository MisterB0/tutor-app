part of 'kana_data.dart';

/// A Korean letter (jamo). The voice would read a lone jamo by its name, so it
/// speaks the syllable the letter makes instead.
class Hangul extends Kana {
  const Hangul(
    String char,
    String romaji,
    String rowId,
    int order,
    this.syllable,
  ) : super(
        char: char,
        romaji: romaji,
        script: KanaScript.hangul,
        rowId: rowId,
        order: order,
      );

  final String syllable;

  @override
  String get spoken => syllable;
}

/// The 24 basic letters, then the double consonants and combined vowels.
const List<KanaRow> _hangulRows = [
  KanaRow(id: 'v1', name: 'Vowels 1', order: 1),
  KanaRow(id: 'v2', name: 'Vowels 2', order: 2),
  KanaRow(id: 'c1', name: 'Consonants 1', order: 3),
  KanaRow(id: 'c2', name: 'Consonants 2', order: 4),
  KanaRow(id: 'c3', name: 'Consonants 3', order: 5),
  KanaRow(id: 'd1', name: 'Double consonants', order: 6),
  KanaRow(id: 'x1', name: 'Combined vowels 1', order: 7),
  KanaRow(id: 'x2', name: 'Combined vowels 2', order: 8),
];

const List<Kana> _hangul = [
  Hangul('ㅏ', 'a', 'v1', 1, '아'),
  Hangul('ㅑ', 'ya', 'v1', 2, '야'),
  Hangul('ㅓ', 'eo', 'v1', 3, '어'),
  Hangul('ㅕ', 'yeo', 'v1', 4, '여'),
  Hangul('ㅗ', 'o', 'v1', 5, '오'),
  Hangul('ㅛ', 'yo', 'v2', 6, '요'),
  Hangul('ㅜ', 'u', 'v2', 7, '우'),
  Hangul('ㅠ', 'yu', 'v2', 8, '유'),
  Hangul('ㅡ', 'eu', 'v2', 9, '으'),
  Hangul('ㅣ', 'i', 'v2', 10, '이'),
  Hangul('ㄱ', 'g / k', 'c1', 11, '가'),
  Hangul('ㄴ', 'n', 'c1', 12, '나'),
  Hangul('ㄷ', 'd / t', 'c1', 13, '다'),
  Hangul('ㄹ', 'r / l', 'c1', 14, '라'),
  Hangul('ㅁ', 'm', 'c1', 15, '마'),
  Hangul('ㅂ', 'b / p', 'c2', 16, '바'),
  Hangul('ㅅ', 's', 'c2', 17, '사'),
  Hangul('ㅇ', 'ng', 'c2', 18, '앙'),
  Hangul('ㅈ', 'j', 'c2', 19, '자'),
  Hangul('ㅊ', 'ch', 'c2', 20, '차'),
  Hangul('ㅋ', 'k', 'c3', 21, '카'),
  Hangul('ㅌ', 't', 'c3', 22, '타'),
  Hangul('ㅍ', 'p', 'c3', 23, '파'),
  Hangul('ㅎ', 'h', 'c3', 24, '하'),
  Hangul('ㄲ', 'kk', 'd1', 25, '까'),
  Hangul('ㄸ', 'tt', 'd1', 26, '따'),
  Hangul('ㅃ', 'pp', 'd1', 27, '빠'),
  Hangul('ㅆ', 'ss', 'd1', 28, '싸'),
  Hangul('ㅉ', 'jj', 'd1', 29, '짜'),
  Hangul('ㅐ', 'ae', 'x1', 30, '애'),
  Hangul('ㅒ', 'yae', 'x1', 31, '얘'),
  Hangul('ㅔ', 'e', 'x1', 32, '에'),
  Hangul('ㅖ', 'ye', 'x1', 33, '예'),
  Hangul('ㅘ', 'wa', 'x1', 34, '와'),
  Hangul('ㅙ', 'wae', 'x2', 35, '왜'),
  Hangul('ㅚ', 'oe', 'x2', 36, '외'),
  Hangul('ㅝ', 'wo', 'x2', 37, '워'),
  Hangul('ㅞ', 'we', 'x2', 38, '웨'),
  Hangul('ㅟ', 'wi', 'x2', 39, '위'),
  Hangul('ㅢ', 'ui', 'x2', 40, '의'),
];
