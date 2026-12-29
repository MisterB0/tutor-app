import 'dart:math' as math;

import '../kana/romaji.dart';
import '../path/furigana.dart';

enum SpokenVerdict { right, almost, different }

/// How close what the phone understood comes to what should be said, compared
/// by sound: Hangul letter by letter, kana by their romaji. It can only judge
/// the recognizer's text, not the voice itself.
class SpokenMatch {
  const SpokenMatch._(this.closeness, this.heard, this.off);

  /// 1 when it sounds the same, 0 when nothing fits.
  final double closeness;

  /// The guess that came closest.
  final String heard;

  /// Where the expected text sounded different, as character positions.
  final Set<int> off;

  /// Two small slips in a short word, or about a third of a sentence.
  static const _almost = 0.65;

  SpokenVerdict get verdict => closeness == 1
      ? SpokenVerdict.right
      : closeness >= _almost
      ? SpokenVerdict.almost
      : SpokenVerdict.different;

  /// The best of all [guesses], or null when there is nothing to compare.
  static SpokenMatch? of(String expected, List<String> guesses) {
    final wanted = _sounds(expected);
    if (wanted.isEmpty) return null;
    SpokenMatch? best;
    for (final guess in guesses) {
      final said = _sounds(guess);
      if (said.isEmpty) continue;
      final match = _numbers[_plain(guess)]?.contains(_plain(expected)) ?? false
          ? SpokenMatch._(1, guess, const {})
          : _compare(wanted, said, guess);
      if (best == null || match.closeness > best.closeness) best = match;
    }
    return best;
  }

  /// Weighted edit distance that also remembers where the slips are.
  static SpokenMatch _compare(
    List<_Sound> wanted,
    List<_Sound> said,
    String guess,
  ) {
    final cost = [
      for (var i = 0; i <= wanted.length; i++)
        List<double>.filled(said.length + 1, 0),
    ];
    for (var i = 1; i <= wanted.length; i++) {
      cost[i][0] = cost[i - 1][0] + _missing(wanted[i - 1].sound);
    }
    for (var j = 1; j <= said.length; j++) {
      cost[0][j] = cost[0][j - 1] + _missing(said[j - 1].sound);
    }
    for (var i = 1; i <= wanted.length; i++) {
      for (var j = 1; j <= said.length; j++) {
        cost[i][j] = [
          cost[i - 1][j - 1] + _swap(wanted[i - 1].sound, said[j - 1].sound),
          cost[i - 1][j] + _missing(wanted[i - 1].sound),
          cost[i][j - 1] + _missing(said[j - 1].sound),
        ].reduce(math.min);
      }
    }
    final off = <int>{};
    var i = wanted.length;
    var j = said.length;
    while (i > 0 || j > 0) {
      final swap = i > 0 && j > 0
          ? _swap(wanted[i - 1].sound, said[j - 1].sound)
          : 0.0;
      if (i > 0 && j > 0 && cost[i][j] == cost[i - 1][j - 1] + swap) {
        if (swap > 0) off.add(wanted[i - 1].at);
        i--;
        j--;
      } else if (i > 0 &&
          cost[i][j] == cost[i - 1][j] + _missing(wanted[i - 1].sound)) {
        off.add(wanted[i - 1].at);
        i--;
      } else {
        // Something extra was said after this sound.
        off.add(wanted[math.max(0, i - 1)].at);
        j--;
      }
    }
    final longest = math.max(wanted.length, said.length);
    final closeness = 1 - cost[wanted.length][said.length] / longest;
    return SpokenMatch._(math.max(0, closeness), guess, off..remove(-1));
  }

  /// An h is often barely heard, in Korean and Spanish not at all.
  static double _missing(String sound) => sound == 'h' ? 0.5 : 1;

  static double _swap(String a, String b) {
    if (a == b || _same.any((set) => set.contains(a) && set.contains(b))) {
      return 0;
    }
    return _near.any((set) => set.contains(a) && set.contains(b)) ? 0.5 : 1;
  }

  /// Written differently, spoken the same today.
  static const _same = [
    {'ae', 'e'},
    {'yae', 'ye'},
    {'wae', 'oe', 'we'},
  ];

  /// The pairs learners and recognizers mix up.
  static const _near = [
    {'g', 'k', 'kk', 'c'},
    {'d', 't', 'tt'},
    {'b', 'p', 'pp', 'v'},
    {'j', 'jj', 'ch', 'z'},
    {'s', 'ss', 'z'},
    {'r', 'l'},
    {'eo', 'o'},
    {'yeo', 'yo'},
    {'eu', 'u'},
  ];

  static List<_Sound> _sounds(String text) {
    final plain = _plain(text);
    final kept = [
      for (var i = 0; i < text.length; i++)
        if (!_noise.hasMatch(text[i])) i,
    ];
    // Kanji turned into kana moved the positions: then nothing is marked.
    final placed = kept.length == plain.length;
    return [
      for (var i = 0; i < plain.length; i++)
        for (final sound in _soundsOf(plain[i]))
          (sound: sound, at: placed ? kept[i] : -1),
    ];
  }

  static List<String> _soundsOf(String char) {
    final code = char.codeUnitAt(0) - 0xAC00;
    if (code >= 0 && code < 11172) {
      final first = _initials[code ~/ 588];
      return [
        // A silent ㅇ is left out, so 국어 sounds like 구거.
        if (first.isNotEmpty) first,
        _vowels[code % 588 ~/ 28],
        ..._finals[code % 28],
      ];
    }
    final romaji = Romaji.toRomaji(char);
    return romaji.isEmpty || romaji == char
        ? [_accents[char] ?? char]
        : romaji.split('');
  }

  static const _initials = [
    'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', //
    'ss', '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h',
  ];
  static const _vowels = [
    'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae', //
    'oe', 'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
  ];
  static const _finals = [
    <String>[], ['g'], ['kk'], ['g', 's'], ['n'], ['n', 'j'], ['n', 'h'], //
    ['d'], ['r'], ['r', 'g'], ['r', 'm'], ['r', 'b'], ['r', 's'], ['r', 't'],
    ['r', 'p'], ['r', 'h'], ['m'], ['b'], ['b', 's'], ['s'], ['ss'], ['ng'],
    ['j'], ['ch'], ['k'], ['t'], ['p'], ['h'],
  ];
  static const _accents = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
  };

  /// Recognizers write a spoken number as digits.
  static const _numbers = {
    '1': ['일', '하나', 'いち', 'uno', 'one'],
    '2': ['이', '둘', 'に', 'dos', 'two'],
    '3': ['삼', '셋', 'さん', 'tres', 'three'],
    '4': ['사', '넷', 'よん', 'し', 'cuatro', 'four'],
    '5': ['오', '다섯', 'ご', 'cinco', 'five'],
    '6': ['육', '여섯', 'ろく', 'seis', 'six'],
    '7': ['칠', '일곱', 'なな', 'しち', 'siete', 'seven'],
    '8': ['팔', '여덟', 'はち', 'ocho', 'eight'],
    '9': ['구', '아홉', 'きゅう', 'く', 'nueve', 'nine'],
    '10': ['십', '열', 'じゅう', 'diez', 'ten'],
  };

  static final _noise = RegExp(r'''[\s。、？！?!.,'"’…・¿¡]+''');

  static String _plain(String text) {
    var plain = text.toLowerCase().replaceAll(_noise, '');
    // Both sound the same, and the recognizer mixes them up.
    plain = plain.replaceAll('예요', '에요');
    // Longest kanji first, so 学校 is not read as two single characters.
    for (final MapEntry(:key, :value) in _byKanji) {
      plain = plain.replaceAll(value, key);
    }
    // Katakana to hiragana.
    return String.fromCharCodes([
      for (final code in plain.codeUnits)
        code >= 0x30A1 && code <= 0x30F6 ? code - 0x60 : code,
    ]);
  }

  static final _byKanji = Furigana.words.entries.toList()
    ..sort((a, b) => b.value.length - a.value.length);
}

/// One sound and the character of the text it belongs to.
typedef _Sound = ({String sound, int at});
