import 'kanji_data.dart';

part 'hangul_data.dart';

/// The character sets of the trainer. Kanji reuse rows, lessons, quizzes and
/// stroke writing; their "romaji" is the meaning.
enum KanaScript { hiragana, katakana, kanji, hangul }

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

  /// What the voice reads out: a kanji alone would be read at random.
  String get spoken => char;
}

class Kanji extends Kana {
  const Kanji(
    String char,
    String rowId,
    int order,
    this.reading,
    this.english,
    this.german,
  ) : super(
        char: char,
        romaji: english,
        script: KanaScript.kanji,
        rowId: rowId,
        order: order,
      );

  /// On and kun reading in hiragana, separated by `・`.
  final String reading;
  final String english;
  final String german;

  @override
  String get romaji => KanaData.germanMeanings ? german : english;

  @override
  String get spoken => reading.split('・').last;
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
    KanaRow(id: 'ga', name: 'Ga-Row (が/ガ)', order: 11),
    KanaRow(id: 'za', name: 'Za-Row (ざ/ザ)', order: 12),
    KanaRow(id: 'da', name: 'Da-Row (だ/ダ)', order: 13),
    KanaRow(id: 'ba', name: 'Ba-Row (ば/バ)', order: 14),
    KanaRow(id: 'pa', name: 'Pa-Row (ぱ/パ)', order: 15),
    KanaRow(id: 'kya', name: 'Kya-Row (きゃ/キャ)', order: 16),
    KanaRow(id: 'sha', name: 'Sha-Row (しゃ/シャ)', order: 17),
    KanaRow(id: 'cha', name: 'Cha-Row (ちゃ/チャ)', order: 18),
    KanaRow(id: 'nya', name: 'Nya-Row (にゃ/ニャ)', order: 19),
    KanaRow(id: 'hya', name: 'Hya-Row (ひゃ/ヒャ)', order: 20),
    KanaRow(id: 'mya', name: 'Mya-Row (みゃ/ミャ)', order: 21),
    KanaRow(id: 'rya', name: 'Rya-Row (りゃ/リャ)', order: 22),
    KanaRow(id: 'gya', name: 'Gya-Row (ぎゃ/ギャ)', order: 23),
    KanaRow(id: 'ja', name: 'Ja-Row (じゃ/ジャ)', order: 24),
    KanaRow(id: 'bya', name: 'Bya-Row (びゃ/ビャ)', order: 25),
    KanaRow(id: 'pya', name: 'Pya-Row (ぴゃ/ピャ)', order: 26),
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

    // ga-row
    Kana(char: 'が', romaji: 'ga', script: KanaScript.hiragana, rowId: 'ga', order: 47),
    Kana(char: 'ぎ', romaji: 'gi', script: KanaScript.hiragana, rowId: 'ga', order: 48),
    Kana(char: 'ぐ', romaji: 'gu', script: KanaScript.hiragana, rowId: 'ga', order: 49),
    Kana(char: 'げ', romaji: 'ge', script: KanaScript.hiragana, rowId: 'ga', order: 50),
    Kana(char: 'ご', romaji: 'go', script: KanaScript.hiragana, rowId: 'ga', order: 51),

    // za-row
    Kana(char: 'ざ', romaji: 'za', script: KanaScript.hiragana, rowId: 'za', order: 52),
    Kana(char: 'じ', romaji: 'ji', script: KanaScript.hiragana, rowId: 'za', order: 53),
    Kana(char: 'ず', romaji: 'zu', script: KanaScript.hiragana, rowId: 'za', order: 54),
    Kana(char: 'ぜ', romaji: 'ze', script: KanaScript.hiragana, rowId: 'za', order: 55),
    Kana(char: 'ぞ', romaji: 'zo', script: KanaScript.hiragana, rowId: 'za', order: 56),

    // da-row
    Kana(char: 'だ', romaji: 'da', script: KanaScript.hiragana, rowId: 'da', order: 57),
    Kana(char: 'ぢ', romaji: 'ji', script: KanaScript.hiragana, rowId: 'da', order: 58),
    Kana(char: 'づ', romaji: 'zu', script: KanaScript.hiragana, rowId: 'da', order: 59),
    Kana(char: 'で', romaji: 'de', script: KanaScript.hiragana, rowId: 'da', order: 60),
    Kana(char: 'ど', romaji: 'do', script: KanaScript.hiragana, rowId: 'da', order: 61),

    // ba-row
    Kana(char: 'ば', romaji: 'ba', script: KanaScript.hiragana, rowId: 'ba', order: 62),
    Kana(char: 'び', romaji: 'bi', script: KanaScript.hiragana, rowId: 'ba', order: 63),
    Kana(char: 'ぶ', romaji: 'bu', script: KanaScript.hiragana, rowId: 'ba', order: 64),
    Kana(char: 'べ', romaji: 'be', script: KanaScript.hiragana, rowId: 'ba', order: 65),
    Kana(char: 'ぼ', romaji: 'bo', script: KanaScript.hiragana, rowId: 'ba', order: 66),

    // pa-row
    Kana(char: 'ぱ', romaji: 'pa', script: KanaScript.hiragana, rowId: 'pa', order: 67),
    Kana(char: 'ぴ', romaji: 'pi', script: KanaScript.hiragana, rowId: 'pa', order: 68),
    Kana(char: 'ぷ', romaji: 'pu', script: KanaScript.hiragana, rowId: 'pa', order: 69),
    Kana(char: 'ぺ', romaji: 'pe', script: KanaScript.hiragana, rowId: 'pa', order: 70),
    Kana(char: 'ぽ', romaji: 'po', script: KanaScript.hiragana, rowId: 'pa', order: 71),

    // kya-row
    Kana(char: 'きゃ', romaji: 'kya', script: KanaScript.hiragana, rowId: 'kya', order: 72),
    Kana(char: 'きゅ', romaji: 'kyu', script: KanaScript.hiragana, rowId: 'kya', order: 73),
    Kana(char: 'きょ', romaji: 'kyo', script: KanaScript.hiragana, rowId: 'kya', order: 74),

    // sha-row
    Kana(char: 'しゃ', romaji: 'sha', script: KanaScript.hiragana, rowId: 'sha', order: 75),
    Kana(char: 'しゅ', romaji: 'shu', script: KanaScript.hiragana, rowId: 'sha', order: 76),
    Kana(char: 'しょ', romaji: 'sho', script: KanaScript.hiragana, rowId: 'sha', order: 77),

    // cha-row
    Kana(char: 'ちゃ', romaji: 'cha', script: KanaScript.hiragana, rowId: 'cha', order: 78),
    Kana(char: 'ちゅ', romaji: 'chu', script: KanaScript.hiragana, rowId: 'cha', order: 79),
    Kana(char: 'ちょ', romaji: 'cho', script: KanaScript.hiragana, rowId: 'cha', order: 80),

    // nya-row
    Kana(char: 'にゃ', romaji: 'nya', script: KanaScript.hiragana, rowId: 'nya', order: 81),
    Kana(char: 'にゅ', romaji: 'nyu', script: KanaScript.hiragana, rowId: 'nya', order: 82),
    Kana(char: 'にょ', romaji: 'nyo', script: KanaScript.hiragana, rowId: 'nya', order: 83),

    // hya-row
    Kana(char: 'ひゃ', romaji: 'hya', script: KanaScript.hiragana, rowId: 'hya', order: 84),
    Kana(char: 'ひゅ', romaji: 'hyu', script: KanaScript.hiragana, rowId: 'hya', order: 85),
    Kana(char: 'ひょ', romaji: 'hyo', script: KanaScript.hiragana, rowId: 'hya', order: 86),

    // mya-row
    Kana(char: 'みゃ', romaji: 'mya', script: KanaScript.hiragana, rowId: 'mya', order: 87),
    Kana(char: 'みゅ', romaji: 'myu', script: KanaScript.hiragana, rowId: 'mya', order: 88),
    Kana(char: 'みょ', romaji: 'myo', script: KanaScript.hiragana, rowId: 'mya', order: 89),

    // rya-row
    Kana(char: 'りゃ', romaji: 'rya', script: KanaScript.hiragana, rowId: 'rya', order: 90),
    Kana(char: 'りゅ', romaji: 'ryu', script: KanaScript.hiragana, rowId: 'rya', order: 91),
    Kana(char: 'りょ', romaji: 'ryo', script: KanaScript.hiragana, rowId: 'rya', order: 92),

    // gya-row
    Kana(char: 'ぎゃ', romaji: 'gya', script: KanaScript.hiragana, rowId: 'gya', order: 93),
    Kana(char: 'ぎゅ', romaji: 'gyu', script: KanaScript.hiragana, rowId: 'gya', order: 94),
    Kana(char: 'ぎょ', romaji: 'gyo', script: KanaScript.hiragana, rowId: 'gya', order: 95),

    // ja-row
    Kana(char: 'じゃ', romaji: 'ja', script: KanaScript.hiragana, rowId: 'ja', order: 96),
    Kana(char: 'じゅ', romaji: 'ju', script: KanaScript.hiragana, rowId: 'ja', order: 97),
    Kana(char: 'じょ', romaji: 'jo', script: KanaScript.hiragana, rowId: 'ja', order: 98),

    // bya-row
    Kana(char: 'びゃ', romaji: 'bya', script: KanaScript.hiragana, rowId: 'bya', order: 99),
    Kana(char: 'びゅ', romaji: 'byu', script: KanaScript.hiragana, rowId: 'bya', order: 100),
    Kana(char: 'びょ', romaji: 'byo', script: KanaScript.hiragana, rowId: 'bya', order: 101),

    // pya-row
    Kana(char: 'ぴゃ', romaji: 'pya', script: KanaScript.hiragana, rowId: 'pya', order: 102),
    Kana(char: 'ぴゅ', romaji: 'pyu', script: KanaScript.hiragana, rowId: 'pya', order: 103),
    Kana(char: 'ぴょ', romaji: 'pyo', script: KanaScript.hiragana, rowId: 'pya', order: 104),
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

    // ga-row
    Kana(char: 'ガ', romaji: 'ga', script: KanaScript.katakana, rowId: 'ga', order: 47),
    Kana(char: 'ギ', romaji: 'gi', script: KanaScript.katakana, rowId: 'ga', order: 48),
    Kana(char: 'グ', romaji: 'gu', script: KanaScript.katakana, rowId: 'ga', order: 49),
    Kana(char: 'ゲ', romaji: 'ge', script: KanaScript.katakana, rowId: 'ga', order: 50),
    Kana(char: 'ゴ', romaji: 'go', script: KanaScript.katakana, rowId: 'ga', order: 51),

    // za-row
    Kana(char: 'ザ', romaji: 'za', script: KanaScript.katakana, rowId: 'za', order: 52),
    Kana(char: 'ジ', romaji: 'ji', script: KanaScript.katakana, rowId: 'za', order: 53),
    Kana(char: 'ズ', romaji: 'zu', script: KanaScript.katakana, rowId: 'za', order: 54),
    Kana(char: 'ゼ', romaji: 'ze', script: KanaScript.katakana, rowId: 'za', order: 55),
    Kana(char: 'ゾ', romaji: 'zo', script: KanaScript.katakana, rowId: 'za', order: 56),

    // da-row
    Kana(char: 'ダ', romaji: 'da', script: KanaScript.katakana, rowId: 'da', order: 57),
    Kana(char: 'ヂ', romaji: 'ji', script: KanaScript.katakana, rowId: 'da', order: 58),
    Kana(char: 'ヅ', romaji: 'zu', script: KanaScript.katakana, rowId: 'da', order: 59),
    Kana(char: 'デ', romaji: 'de', script: KanaScript.katakana, rowId: 'da', order: 60),
    Kana(char: 'ド', romaji: 'do', script: KanaScript.katakana, rowId: 'da', order: 61),

    // ba-row
    Kana(char: 'バ', romaji: 'ba', script: KanaScript.katakana, rowId: 'ba', order: 62),
    Kana(char: 'ビ', romaji: 'bi', script: KanaScript.katakana, rowId: 'ba', order: 63),
    Kana(char: 'ブ', romaji: 'bu', script: KanaScript.katakana, rowId: 'ba', order: 64),
    Kana(char: 'ベ', romaji: 'be', script: KanaScript.katakana, rowId: 'ba', order: 65),
    Kana(char: 'ボ', romaji: 'bo', script: KanaScript.katakana, rowId: 'ba', order: 66),

    // pa-row
    Kana(char: 'パ', romaji: 'pa', script: KanaScript.katakana, rowId: 'pa', order: 67),
    Kana(char: 'ピ', romaji: 'pi', script: KanaScript.katakana, rowId: 'pa', order: 68),
    Kana(char: 'プ', romaji: 'pu', script: KanaScript.katakana, rowId: 'pa', order: 69),
    Kana(char: 'ペ', romaji: 'pe', script: KanaScript.katakana, rowId: 'pa', order: 70),
    Kana(char: 'ポ', romaji: 'po', script: KanaScript.katakana, rowId: 'pa', order: 71),

    // kya-row
    Kana(char: 'キャ', romaji: 'kya', script: KanaScript.katakana, rowId: 'kya', order: 72),
    Kana(char: 'キュ', romaji: 'kyu', script: KanaScript.katakana, rowId: 'kya', order: 73),
    Kana(char: 'キョ', romaji: 'kyo', script: KanaScript.katakana, rowId: 'kya', order: 74),

    // sha-row
    Kana(char: 'シャ', romaji: 'sha', script: KanaScript.katakana, rowId: 'sha', order: 75),
    Kana(char: 'シュ', romaji: 'shu', script: KanaScript.katakana, rowId: 'sha', order: 76),
    Kana(char: 'ショ', romaji: 'sho', script: KanaScript.katakana, rowId: 'sha', order: 77),

    // cha-row
    Kana(char: 'チャ', romaji: 'cha', script: KanaScript.katakana, rowId: 'cha', order: 78),
    Kana(char: 'チュ', romaji: 'chu', script: KanaScript.katakana, rowId: 'cha', order: 79),
    Kana(char: 'チョ', romaji: 'cho', script: KanaScript.katakana, rowId: 'cha', order: 80),

    // nya-row
    Kana(char: 'ニャ', romaji: 'nya', script: KanaScript.katakana, rowId: 'nya', order: 81),
    Kana(char: 'ニュ', romaji: 'nyu', script: KanaScript.katakana, rowId: 'nya', order: 82),
    Kana(char: 'ニョ', romaji: 'nyo', script: KanaScript.katakana, rowId: 'nya', order: 83),

    // hya-row
    Kana(char: 'ヒャ', romaji: 'hya', script: KanaScript.katakana, rowId: 'hya', order: 84),
    Kana(char: 'ヒュ', romaji: 'hyu', script: KanaScript.katakana, rowId: 'hya', order: 85),
    Kana(char: 'ヒョ', romaji: 'hyo', script: KanaScript.katakana, rowId: 'hya', order: 86),

    // mya-row
    Kana(char: 'ミャ', romaji: 'mya', script: KanaScript.katakana, rowId: 'mya', order: 87),
    Kana(char: 'ミュ', romaji: 'myu', script: KanaScript.katakana, rowId: 'mya', order: 88),
    Kana(char: 'ミョ', romaji: 'myo', script: KanaScript.katakana, rowId: 'mya', order: 89),

    // rya-row
    Kana(char: 'リャ', romaji: 'rya', script: KanaScript.katakana, rowId: 'rya', order: 90),
    Kana(char: 'リュ', romaji: 'ryu', script: KanaScript.katakana, rowId: 'rya', order: 91),
    Kana(char: 'リョ', romaji: 'ryo', script: KanaScript.katakana, rowId: 'rya', order: 92),

    // gya-row
    Kana(char: 'ギャ', romaji: 'gya', script: KanaScript.katakana, rowId: 'gya', order: 93),
    Kana(char: 'ギュ', romaji: 'gyu', script: KanaScript.katakana, rowId: 'gya', order: 94),
    Kana(char: 'ギョ', romaji: 'gyo', script: KanaScript.katakana, rowId: 'gya', order: 95),

    // ja-row
    Kana(char: 'ジャ', romaji: 'ja', script: KanaScript.katakana, rowId: 'ja', order: 96),
    Kana(char: 'ジュ', romaji: 'ju', script: KanaScript.katakana, rowId: 'ja', order: 97),
    Kana(char: 'ジョ', romaji: 'jo', script: KanaScript.katakana, rowId: 'ja', order: 98),

    // bya-row
    Kana(char: 'ビャ', romaji: 'bya', script: KanaScript.katakana, rowId: 'bya', order: 99),
    Kana(char: 'ビュ', romaji: 'byu', script: KanaScript.katakana, rowId: 'bya', order: 100),
    Kana(char: 'ビョ', romaji: 'byo', script: KanaScript.katakana, rowId: 'bya', order: 101),

    // pya-row
    Kana(char: 'ピャ', romaji: 'pya', script: KanaScript.katakana, rowId: 'pya', order: 102),
    Kana(char: 'ピュ', romaji: 'pyu', script: KanaScript.katakana, rowId: 'pya', order: 103),
    Kana(char: 'ピョ', romaji: 'pyo', script: KanaScript.katakana, rowId: 'pya', order: 104),
  ];

  static List<Kana> all = [...hiragana, ...katakana];

  /// Language of the kanji meanings, German or English like the path.
  static bool germanMeanings = false;

  static final List<KanaRow> kanjiRows = [
    for (var i = 0; i < kanjiList.length; i += 5)
      KanaRow(
        id: kanjiList[i].rowId,
        // The first character names the row.
        name: '${kanjiList[i].char} ${i + 1}–${i + 5}',
        order: i ~/ 5 + 1,
      ),
  ];

  static List<KanaRow> rowsFor(KanaScript script) => switch (script) {
    KanaScript.kanji => kanjiRows,
    KanaScript.hangul => _hangulRows,
    _ => rows,
  };

  static final Map<String, Kana> _byChar = {
    for (final k in [...all, ..._hangul]) k.char: k,
  };

  static Kana? findByChar(String char) => _byChar[char];

  static List<Kana> forScript(KanaScript script) => switch (script) {
    KanaScript.hiragana => hiragana,
    KanaScript.katakana => katakana,
    KanaScript.kanji => kanjiList,
    KanaScript.hangul => _hangul,
  };

  /// The characters of one row, or of several rows given with commas.
  static List<Kana> forRow(String rowId, KanaScript script) {
    final rows = rowId.split(',').toSet();
    return forScript(script).where((k) => rows.contains(k.rowId)).toList();
  }
}
