/// Puts Korean letters together to syllables the way a Korean keyboard does,
/// and takes syllables apart again.
library;

const _initials = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ';
const _vowels = 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ';

/// The first one is "no final"; two letters share the end of a syllable.
const _finals = [
  '', 'ㄱ', 'ㄲ', 'ㄱㅅ', 'ㄴ', 'ㄴㅈ', 'ㄴㅎ', 'ㄷ', 'ㄹ', 'ㄹㄱ', 'ㄹㅁ', //
  'ㄹㅂ', 'ㄹㅅ', 'ㄹㅌ', 'ㄹㅍ', 'ㄹㅎ', 'ㅁ', 'ㅂ', 'ㅂㅅ', 'ㅅ', 'ㅆ', 'ㅇ',
  'ㅈ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ',
];

/// Vowels a keyboard has no key for.
const _joinedVowels = {
  'ㅗㅏ': 'ㅘ', 'ㅗㅐ': 'ㅙ', 'ㅗㅣ': 'ㅚ', 'ㅜㅓ': 'ㅝ', 'ㅜㅔ': 'ㅞ', //
  'ㅜㅣ': 'ㅟ', 'ㅡㅣ': 'ㅢ', 'ㅘㅣ': 'ㅙ', 'ㅝㅣ': 'ㅞ',
};

final _syllables = RegExp(r'^[가-힣]+$');

/// Whether [text] is nothing but finished syllables.
bool isHangulWord(String text) => _syllables.hasMatch(text);

bool isHangulVowel(String letter) => _vowels.contains(letter);

/// ㅗ, ㅜ, ㅡ and their kin lie below the first consonant, not beside it.
bool isLyingVowel(String vowel) => 'ㅗㅛㅜㅠㅡ'.contains(vowel);

/// The word that typing [letters] one after the other gives.
String composeHangul(Iterable<String> letters) {
  final out = StringBuffer();
  var initial = '';
  var vowel = '';
  var end = '';

  void close() {
    out.write(
      initial.isEmpty || vowel.isEmpty
          ? '$initial$vowel'
          : String.fromCharCode(
              0xAC00 +
                  (_initials.indexOf(initial) * 21 + _vowels.indexOf(vowel)) *
                      28 +
                  _finals.indexOf(end),
            ),
    );
    initial = vowel = end = '';
  }

  for (final letter in letters) {
    if (!isHangulVowel(letter)) {
      if (initial.isNotEmpty &&
          vowel.isNotEmpty &&
          _finals.contains('$end$letter')) {
        end += letter;
      } else {
        if (initial.isNotEmpty || vowel.isNotEmpty) close();
        initial = letter;
      }
    } else if (end.isNotEmpty) {
      // The last consonant belongs to the new vowel: 한 + ㅏ is 하나.
      final moved = end[end.length - 1];
      end = end.substring(0, end.length - 1);
      close();
      initial = moved;
      vowel = letter;
    } else if (vowel.isEmpty) {
      vowel = letter;
    } else if (_joinedVowels['$vowel$letter'] case final joined?) {
      vowel = joined;
    } else {
      close();
      vowel = letter;
    }
  }
  close();
  return out.toString();
}

/// The letters of one syllable: consonant, vowel and up to two at the end. A
/// lone letter is its own only part.
List<String> hangulLetters(String syllable) {
  if (!isHangulWord(syllable)) return [syllable];
  final code = syllable.codeUnitAt(0) - 0xAC00;
  return [
    _initials[code ~/ 588],
    _vowels[code % 588 ~/ 28],
    ..._finals[code % 28].split(''),
  ];
}
