enum KanaScript { hiragana, katakana }

class KanaRow {
  const KanaRow({
    required this.id,
    required this.name,
    required this.order,
  });

  final String id;
  final String name;
  final int order;
}

class Kana {
  const Kana({
    required this.char,
    required this.romaji,
    required this.script,
    required this.rowId,
    required this.order,
  });

  final String char;
  final String romaji;
  final KanaScript script;
  final String rowId;
  final int order;

  bool get isHiragana => script == KanaScript.hiragana;
  bool get isKatakana => script == KanaScript.katakana;
}

abstract final class KanaData {
  static const List<KanaRow> rows = [
    KanaRow(id: 'a', name: 'A-Row (あ/ア)', order: 1),
    KanaRow(id: 'ka', name: 'Ka-Row (か/カ)', order: 2),
    KanaRow(id: 'sa', name: 'Sa-Row (さ/サ)', order: 3),
    KanaRow(id: 'ta', name: 'Ta-Row (た/タ)', order: 4),
    KanaRow(id: 'na', name: 'Na-Row (な/ナ)', order: 5),
    KanaRow(id: 'ha', name: 'Ha-Row (は/ハ)', order: 6),
    KanaRow(id: 'ma', name: 'Ma-Row (ま/マ)', order: 7),
    KanaRow(id: 'ya', name: 'Ya-Row (や/ヤ)', order: 8),
    KanaRow(id: 'ra', name: 'Ra-Row (ら/ラ)', order: 9),
    KanaRow(id: 'wa', name: 'Wa-Row (わ/ワ)', order: 10),
  ];

  static const List<Kana> hiragana = [
    // a-row
    Kana(char: 'あ', romaji: 'a', script: KanaScript.hiragana, rowId: 'a', order: 1),
    Kana(char: 'い', romaji: 'i', script: KanaScript.hiragana, rowId: 'a', order: 2),
    Kana(char: 'う', romaji: 'u', script: KanaScript.hiragana, rowId: 'a', order: 3),
    Kana(char: 'え', romaji: 'e', script: KanaScript.hiragana, rowId: 'a', order: 4),
    Kana(char: 'お', romaji: 'o', script: KanaScript.hiragana, rowId: 'a', order: 5),

    // ka-row
    Kana(char: 'か', romaji: 'ka', script: KanaScript.hiragana, rowId: 'ka', order: 6),
    Kana(char: 'き', romaji: 'ki', script: KanaScript.hiragana, rowId: 'ka', order: 7),
    Kana(char: 'く', romaji: 'ku', script: KanaScript.hiragana, rowId: 'ka', order: 8),
    Kana(char: 'け', romaji: 'ke', script: KanaScript.hiragana, rowId: 'ka', order: 9),
    Kana(char: 'こ', romaji: 'ko', script: KanaScript.hiragana, rowId: 'ka', order: 10),

    // sa-row
    Kana(char: 'さ', romaji: 'sa', script: KanaScript.hiragana, rowId: 'sa', order: 11),
    Kana(char: 'し', romaji: 'shi', script: KanaScript.hiragana, rowId: 'sa', order: 12),
    Kana(char: 'す', romaji: 'su', script: KanaScript.hiragana, rowId: 'sa', order: 13),
    Kana(char: 'せ', romaji: 'se', script: KanaScript.hiragana, rowId: 'sa', order: 14),
    Kana(char: 'そ', romaji: 'so', script: KanaScript.hiragana, rowId: 'sa', order: 15),

    // ta-row
    Kana(char: 'た', romaji: 'ta', script: KanaScript.hiragana, rowId: 'ta', order: 16),
    Kana(char: 'ち', romaji: 'chi', script: KanaScript.hiragana, rowId: 'ta', order: 17),
    Kana(char: 'つ', romaji: 'tsu', script: KanaScript.hiragana, rowId: 'ta', order: 18),
    Kana(char: 'て', romaji: 'te', script: KanaScript.hiragana, rowId: 'ta', order: 19),
    Kana(char: 'と', romaji: 'to', script: KanaScript.hiragana, rowId: 'ta', order: 20),

    // na-row
    Kana(char: 'な', romaji: 'na', script: KanaScript.hiragana, rowId: 'na', order: 21),
    Kana(char: 'に', romaji: 'ni', script: KanaScript.hiragana, rowId: 'na', order: 22),
    Kana(char: 'ぬ', romaji: 'nu', script: KanaScript.hiragana, rowId: 'na', order: 23),
    Kana(char: 'ね', romaji: 'ne', script: KanaScript.hiragana, rowId: 'na', order: 24),
    Kana(char: 'の', romaji: 'no', script: KanaScript.hiragana, rowId: 'na', order: 25),

    // ha-row
    Kana(char: 'は', romaji: 'ha', script: KanaScript.hiragana, rowId: 'ha', order: 26),
    Kana(char: 'ひ', romaji: 'hi', script: KanaScript.hiragana, rowId: 'ha', order: 27),
    Kana(char: 'ふ', romaji: 'fu', script: KanaScript.hiragana, rowId: 'ha', order: 28),
    Kana(char: 'へ', romaji: 'he', script: KanaScript.hiragana, rowId: 'ha', order: 29),
    Kana(char: 'ほ', romaji: 'ho', script: KanaScript.hiragana, rowId: 'ha', order: 30),

    // ma-row
    Kana(char: 'ま', romaji: 'ma', script: KanaScript.hiragana, rowId: 'ma', order: 31),
    Kana(char: 'み', romaji: 'mi', script: KanaScript.hiragana, rowId: 'ma', order: 32),
    Kana(char: 'む', romaji: 'mu', script: KanaScript.hiragana, rowId: 'ma', order: 33),
    Kana(char: 'め', romaji: 'me', script: KanaScript.hiragana, rowId: 'ma', order: 34),
    Kana(char: 'も', romaji: 'mo', script: KanaScript.hiragana, rowId: 'ma', order: 35),

    // ya-row
    Kana(char: 'や', romaji: 'ya', script: KanaScript.hiragana, rowId: 'ya', order: 36),
    Kana(char: 'ゆ', romaji: 'yu', script: KanaScript.hiragana, rowId: 'ya', order: 37),
    Kana(char: 'よ', romaji: 'yo', script: KanaScript.hiragana, rowId: 'ya', order: 38),

    // ra-row
    Kana(char: 'ら', romaji: 'ra', script: KanaScript.hiragana, rowId: 'ra', order: 39),
    Kana(char: 'り', romaji: 'ri', script: KanaScript.hiragana, rowId: 'ra', order: 40),
    Kana(char: 'る', romaji: 'ru', script: KanaScript.hiragana, rowId: 'ra', order: 41),
    Kana(char: 'れ', romaji: 're', script: KanaScript.hiragana, rowId: 'ra', order: 42),
    Kana(char: 'ろ', romaji: 'ro', script: KanaScript.hiragana, rowId: 'ra', order: 43),

    // wa-row
    Kana(char: 'わ', romaji: 'wa', script: KanaScript.hiragana, rowId: 'wa', order: 44),
    Kana(char: 'を', romaji: 'o (wo)', script: KanaScript.hiragana, rowId: 'wa', order: 45),
    Kana(char: 'ん', romaji: 'n', script: KanaScript.hiragana, rowId: 'wa', order: 46),
  ];

  static const List<Kana> katakana = [
    // a-row
    Kana(char: 'ア', romaji: 'a', script: KanaScript.katakana, rowId: 'a', order: 1),
    Kana(char: 'イ', romaji: 'i', script: KanaScript.katakana, rowId: 'a', order: 2),
    Kana(char: 'ウ', romaji: 'u', script: KanaScript.katakana, rowId: 'a', order: 3),
    Kana(char: 'エ', romaji: 'e', script: KanaScript.katakana, rowId: 'a', order: 4),
    Kana(char: 'オ', romaji: 'o', script: KanaScript.katakana, rowId: 'a', order: 5),

    // ka-row
    Kana(char: 'カ', romaji: 'ka', script: KanaScript.katakana, rowId: 'ka', order: 6),
    Kana(char: 'キ', romaji: 'ki', script: KanaScript.katakana, rowId: 'ka', order: 7),
    Kana(char: 'ク', romaji: 'ku', script: KanaScript.katakana, rowId: 'ka', order: 8),
    Kana(char: 'ケ', romaji: 'ke', script: KanaScript.katakana, rowId: 'ka', order: 9),
    Kana(char: 'コ', romaji: 'ko', script: KanaScript.katakana, rowId: 'ka', order: 10),

    // sa-row
    Kana(char: 'サ', romaji: 'sa', script: KanaScript.katakana, rowId: 'sa', order: 11),
    Kana(char: 'シ', romaji: 'shi', script: KanaScript.katakana, rowId: 'sa', order: 12),
    Kana(char: 'ス', romaji: 'su', script: KanaScript.katakana, rowId: 'sa', order: 13),
    Kana(char: 'セ', romaji: 'se', script: KanaScript.katakana, rowId: 'sa', order: 14),
    Kana(char: 'ソ', romaji: 'so', script: KanaScript.katakana, rowId: 'sa', order: 15),

    // ta-row
    Kana(char: 'タ', romaji: 'ta', script: KanaScript.katakana, rowId: 'ta', order: 16),
    Kana(char: 'チ', romaji: 'chi', script: KanaScript.katakana, rowId: 'ta', order: 17),
    Kana(char: 'ツ', romaji: 'tsu', script: KanaScript.katakana, rowId: 'ta', order: 18),
    Kana(char: 'テ', romaji: 'te', script: KanaScript.katakana, rowId: 'ta', order: 19),
    Kana(char: 'ト', romaji: 'to', script: KanaScript.katakana, rowId: 'ta', order: 20),

    // na-row
    Kana(char: 'ナ', romaji: 'na', script: KanaScript.katakana, rowId: 'na', order: 21),
    Kana(char: 'ニ', romaji: 'ni', script: KanaScript.katakana, rowId: 'na', order: 22),
    Kana(char: 'ヌ', romaji: 'nu', script: KanaScript.katakana, rowId: 'na', order: 23),
    Kana(char: 'ネ', romaji: 'ne', script: KanaScript.katakana, rowId: 'na', order: 24),
    Kana(char: 'ノ', romaji: 'no', script: KanaScript.katakana, rowId: 'na', order: 25),

    // ha-row
    Kana(char: 'ハ', romaji: 'ha', script: KanaScript.katakana, rowId: 'ha', order: 26),
    Kana(char: 'ヒ', romaji: 'hi', script: KanaScript.katakana, rowId: 'ha', order: 27),
    Kana(char: 'フ', romaji: 'fu', script: KanaScript.katakana, rowId: 'ha', order: 28),
    Kana(char: 'ヘ', romaji: 'he', script: KanaScript.katakana, rowId: 'ha', order: 29),
    Kana(char: 'ホ', romaji: 'ho', script: KanaScript.katakana, rowId: 'ha', order: 30),

    // ma-row
    Kana(char: 'マ', romaji: 'ma', script: KanaScript.katakana, rowId: 'ma', order: 31),
    Kana(char: 'ミ', romaji: 'mi', script: KanaScript.katakana, rowId: 'ma', order: 32),
    Kana(char: 'ム', romaji: 'mu', script: KanaScript.katakana, rowId: 'ma', order: 33),
    Kana(char: 'メ', romaji: 'me', script: KanaScript.katakana, rowId: 'ma', order: 34),
    Kana(char: 'モ', romaji: 'mo', script: KanaScript.katakana, rowId: 'ma', order: 35),

    // ya-row
    Kana(char: 'ヤ', romaji: 'ya', script: KanaScript.katakana, rowId: 'ya', order: 36),
    Kana(char: 'ユ', romaji: 'yu', script: KanaScript.katakana, rowId: 'ya', order: 37),
    Kana(char: 'ヨ', romaji: 'yo', script: KanaScript.katakana, rowId: 'ya', order: 38),

    // ra-row
    Kana(char: 'ラ', romaji: 'ra', script: KanaScript.katakana, rowId: 'ra', order: 39),
    Kana(char: 'リ', romaji: 'ri', script: KanaScript.katakana, rowId: 'ra', order: 40),
    Kana(char: 'ル', romaji: 'ru', script: KanaScript.katakana, rowId: 'ra', order: 41),
    Kana(char: 'レ', romaji: 're', script: KanaScript.katakana, rowId: 'ra', order: 42),
    Kana(char: 'ロ', romaji: 'ro', script: KanaScript.katakana, rowId: 'ra', order: 43),

    // wa-row
    Kana(char: 'ワ', romaji: 'wa', script: KanaScript.katakana, rowId: 'wa', order: 44),
    Kana(char: 'ヲ', romaji: 'o (wo)', script: KanaScript.katakana, rowId: 'wa', order: 45),
    Kana(char: 'ン', romaji: 'n', script: KanaScript.katakana, rowId: 'wa', order: 46),
  ];

  static List<Kana> all = [...hiragana, ...katakana];

  static final Map<String, Kana> _byChar = {
    for (final k in all) k.char: k,
  };

  static Kana? findByChar(String char) => _byChar[char];

  static List<Kana> forScript(KanaScript script) =>
      script == KanaScript.hiragana ? hiragana : katakana;

  static List<Kana> forRow(String rowId, KanaScript script) =>
      forScript(script).where((k) => k.rowId == rowId).toList();
}
