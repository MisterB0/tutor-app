/// Hepburn Romaji converter for Hiragana and Katakana, and Revised
/// Romanization for Hangul.
abstract final class Romaji {
  static const Map<String, String> _digraphs = {
    // Hiragana digraphs
    'きゃ': 'kya', 'きゅ': 'kyu', 'きょ': 'kyo',
    'しゃ': 'sha', 'しゅ': 'shu', 'しょ': 'sho',
    'ちゃ': 'cha', 'ちゅ': 'chu', 'ちょ': 'cho',
    'にゃ': 'nya', 'にゅ': 'nyu', 'にょ': 'nyo',
    'ひゃ': 'hya', 'ひゅ': 'hyu', 'ひょ': 'hyo',
    'みゃ': 'mya', 'みゅ': 'myu', 'みょ': 'myo',
    'りゃ': 'rya', 'りゅ': 'ryu', 'りょ': 'ryo',
    'ぎゃ': 'gya', 'ぎゅ': 'gyu', 'ぎょ': 'gyo',
    'じゃ': 'ja', 'じゅ': 'ju', 'じょ': 'jo',
    'ぢゃ': 'ja', 'ぢゅ': 'ju', 'ぢょ': 'jo',
    'びゃ': 'bya', 'びゅ': 'byu', 'びょ': 'byo',
    'ぴゃ': 'pya', 'ぴゅ': 'pyu', 'ぴょ': 'pyo',

    // Katakana digraphs
    'キャ': 'kya', 'キュ': 'kyu', 'キョ': 'kyo',
    'シャ': 'sha', 'シュ': 'shu', 'ショ': 'sho',
    'チャ': 'cha', 'チュ': 'chu', 'チョ': 'cho',
    'ニャ': 'nya', 'ニュ': 'nyu', 'ニョ': 'nyo',
    'ヒャ': 'hya', 'ヒュ': 'hyu', 'ヒョ': 'hyo',
    'ミャ': 'mya', 'ミュ': 'myu', 'ミョ': 'myo',
    'リャ': 'rya', 'リュ': 'ryu', 'リョ': 'ryo',
    'ギャ': 'gya', 'ギュ': 'gyu', 'ギョ': 'gyo',
    'ジャ': 'ja', 'ジュ': 'ju', 'ジョ': 'jo',
    'ヂャ': 'ja', 'ヂュ': 'ju', 'ヂョ': 'jo',
    'ビャ': 'bya', 'ビュ': 'byu', 'ビョ': 'byo',
    'ピャ': 'pya', 'ピュ': 'pyu', 'ピョ': 'pyo',
    'シェ': 'she', 'ジェ': 'je', 'チェ': 'che',
    'ティ': 'ti', 'ディ': 'di', 'トゥ': 'tu', 'ドゥ': 'du',
    'ファ': 'fa', 'フィ': 'fi', 'フェ': 'fe', 'フォ': 'fo',
    'ウィ': 'wi', 'ウェ': 'we', 'ウォ': 'wo',
    'ヴァ': 'va', 'ヴィ': 'vi', 'ヴェ': 've', 'ヴォ': 'vo',
  };

  static const Map<String, String> _monographs = {
    'ヴ': 'vu',
    // Hiragana
    'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o',
    'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko',
    'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so',
    'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to',
    'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
    'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho',
    'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
    'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
    'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
    'わ': 'wa', 'を': 'wo', 'ん': 'n',
    'が': 'ga', 'ぎ': 'gi', 'ぐ': 'gu', 'げ': 'ge', 'ご': 'go',
    'ざ': 'za', 'じ': 'ji', 'ず': 'zu', 'ぜ': 'ze', 'ぞ': 'zo',
    'だ': 'da', 'ぢ': 'ji', 'づ': 'zu', 'で': 'de', 'ど': 'do',
    'ば': 'ba', 'び': 'bi', 'ぶ': 'bu', 'べ': 'be', 'ぼ': 'bo',
    'ぱ': 'pa', 'ぴ': 'pi', 'ぷ': 'pu', 'ぺ': 'pe', 'ぽ': 'po',

    // Katakana
    'ア': 'a', 'イ': 'i', 'ウ': 'u', 'エ': 'e', 'オ': 'o',
    'カ': 'ka', 'キ': 'ki', 'ク': 'ku', 'ケ': 'ke', 'コ': 'ko',
    'サ': 'sa', 'シ': 'shi', 'ス': 'su', 'セ': 'se', 'ソ': 'so',
    'タ': 'ta', 'チ': 'chi', 'ツ': 'tsu', 'テ': 'te', 'ト': 'to',
    'ナ': 'na', 'ニ': 'ni', 'ヌ': 'nu', 'ネ': 'ne', 'ノ': 'no',
    'ハ': 'ha', 'ヒ': 'hi', 'フ': 'fu', 'ヘ': 'he', 'ホ': 'ho',
    'マ': 'ma', 'ミ': 'mi', 'ム': 'mu', 'メ': 'me', 'モ': 'mo',
    'ヤ': 'ya', 'ユ': 'yu', 'ヨ': 'yo',
    'ラ': 'ra', 'リ': 'ri', 'ル': 'ru', 'レ': 're', 'ロ': 'ro',
    'ワ': 'wa', 'ヲ': 'wo', 'ン': 'n',
    'ガ': 'ga', 'ギ': 'gi', 'グ': 'gu', 'ゲ': 'ge', 'ゴ': 'go',
    'ザ': 'za', 'ジ': 'ji', 'ズ': 'zu', 'ゼ': 'ze', 'ゾ': 'zo',
    'ダ': 'da', 'ヂ': 'ji', 'ヅ': 'zu', 'デ': 'de', 'ド': 'do',
    'バ': 'ba', 'ビ': 'bi', 'ブ': 'bu', 'ベ': 'be', 'ボ': 'bo',
    'パ': 'pa', 'ピ': 'pi', 'プ': 'pu', 'ペ': 'pe', 'ポ': 'po',
  };

  /// Converts a Japanese string (Hiragana/Katakana) into Hepburn Romaji.
  /// If [overrideRomaji] is provided (e.g. for particle readings), it is returned.
  static String toRomaji(String text, {String? overrideRomaji}) {
    if (overrideRomaji != null && overrideRomaji.isNotEmpty) {
      return overrideRomaji;
    }

    text = text.replaceAllMapped(_hangulRun, (match) => _hangul(match[0]!));

    final runes = text.runes.map((r) => String.fromCharCode(r)).toList();
    final buffer = StringBuffer();
    int i = 0;

    while (i < runes.length) {
      final current = runes[i];

      // 1. Check two-character digraphs (e.g. きょう, シャ, etc.)
      if (i + 1 < runes.length) {
        final pair = '$current${runes[i + 1]}';
        if (_digraphs.containsKey(pair)) {
          buffer.write(_digraphs[pair]);
          i += 2;
          continue;
        }
      }

      // 2. Small sokuon (っ / ッ) - geminate next consonant
      if (current == 'っ' || current == 'ッ') {
        if (i + 1 < runes.length) {
          String? nextRomaji;
          if (i + 2 < runes.length) {
            final nextPair = '${runes[i + 1]}${runes[i + 2]}';
            if (_digraphs.containsKey(nextPair)) {
              nextRomaji = _digraphs[nextPair];
            }
          }
          nextRomaji ??= _monographs[runes[i + 1]];

          if (nextRomaji != null && nextRomaji.isNotEmpty) {
            final firstChar = nextRomaji[0];
            if (nextRomaji.startsWith('ch')) {
              buffer.write('t');
            } else if (RegExp(r'[b-df-hj-np-tv-z]').hasMatch(firstChar)) {
              buffer.write(firstChar);
            }
          }
        }
        i++;
        continue;
      }

      // 3. Katakana prolonged sound mark ー
      if (current == 'ー') {
        final prev = buffer.toString();
        if (prev.isNotEmpty) {
          final lastChar = prev[prev.length - 1];
          if (RegExp(r'[aeiou]').hasMatch(lastChar)) {
            buffer.write(lastChar);
          }
        }
        i++;
        continue;
      }

      // 4. Syllabic 'n' (ん / ン)
      if (current == 'ん' || current == 'ン') {
        String nextFirst = '';
        if (i + 1 < runes.length) {
          String? nextRomaji;
          if (i + 2 < runes.length) {
            final nextPair = '${runes[i + 1]}${runes[i + 2]}';
            if (_digraphs.containsKey(nextPair)) {
              nextRomaji = _digraphs[nextPair];
            }
          }
          nextRomaji ??= _monographs[runes[i + 1]];
          if (nextRomaji != null && nextRomaji.isNotEmpty) {
            nextFirst = nextRomaji[0];
          }
        }

        // Add apostrophe before vowels (a, e, i, o, u) or 'y'
        if (RegExp(r'[aeiouy]').hasMatch(nextFirst)) {
          buffer.write("n'");
        } else {
          buffer.write('n');
        }
        i++;
        continue;
      }

      // 5. Monograph lookup
      if (_monographs.containsKey(current)) {
        buffer.write(_monographs[current]);
        i++;
        continue;
      }

      // 6. Non-kana characters (punctuation, numbers, spaces, kanji fallback)
      buffer.write(current);
      i++;
    }

    return buffer.toString();
  }

  static final _hangulRun = RegExp('[가-힣]+');

  static const _initials = [
    'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', //
    'ss', '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h',
  ];
  static const _vowels = [
    'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae', //
    'oe', 'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
  ];

  /// How each of the 28 finals sounds at the end of a syllable.
  static const _codas = [
    '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'k', 'm', 'l', 'l', 'l', //
    'p', 'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't', 'k', 't', 'p', 't',
  ];

  /// What a final becomes before a vowel: what stays, and what moves over.
  static const _linked = [
    ('', ''), ('', 'g'), ('', 'kk'), ('k', 's'), ('', 'n'), ('n', 'j'), //
    ('', 'n'), ('', 'd'), ('', 'r'), ('l', 'g'), ('l', 'm'), ('l', 'b'),
    ('l', 's'), ('l', 't'), ('l', 'p'), ('', 'r'), ('', 'm'), ('', 'b'),
    ('p', 's'), ('', 's'), ('', 'ss'), ('ng', ''), ('', 'j'), ('', 'ch'),
    ('', 'k'), ('', 't'), ('', 'p'), ('', ''),
  ];

  /// One Korean word, with the sound changes between syllables that learners
  /// meet all the time (liaison, nasals, ㅎ, ㄹㄹ).
  // shortcut: palatalisation (같이) and word-specific readings are not
  // covered; add them when a lesson word needs one.
  static String _hangul(String word) {
    final out = StringBuffer();
    String? onset; // Set by the syllable before.
    for (var i = 0; i < word.length; i++) {
      final code = word.codeUnitAt(i) - 0xAC00;
      final initial = code ~/ 588;
      final vowel = code % 588 ~/ 28;
      final end = code % 28;
      out.write(onset ?? _initials[initial]);
      out.write(_vowels[vowel]);
      onset = null;
      var coda = _codas[end];
      if (i + 1 < word.length && end != 0) {
        final next = (word.codeUnitAt(i + 1) - 0xAC00) ~/ 588;
        final aspirates = end == 27 || end == 6 || end == 15;
        if (next == 11) {
          final (stays, moves) = _linked[end];
          coda = stays;
          if (moves.isNotEmpty) onset = moves;
        } else if (aspirates && (next == 0 || next == 3 || next == 12)) {
          coda = const {27: '', 6: 'n', 15: 'l'}[end]!;
          onset = const {0: 'k', 3: 't', 12: 'ch'}[next];
        } else if (next == 2 || next == 6) {
          coda = const {'k': 'ng', 't': 'n', 'p': 'm'}[coda] ?? coda;
          if (next == 2 && coda == 'l') onset = 'l';
        } else if (next == 5 && (coda == 'l' || coda == 'n')) {
          coda = 'l';
          onset = 'l';
        }
      }
      out.write(coda);
    }
    return out.toString();
  }
}
