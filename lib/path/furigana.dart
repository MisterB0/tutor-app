/// Shows words the content writes in kana in their kanji form, with the kana
/// as reading above. Only the display changes; answers, speech and stored
/// cards keep the kana. The list still needs checking by someone who knows
/// Japanese.
abstract final class Furigana {
  /// The learner's switch, off until turned on in a lesson.
  static bool enabled = false;

  /// Kana writing to kanji form.
  static const Map<String, String> words = {
    'わたし': '私',
    'なまえ': '名前',
    'がくせい': '学生',
    'せんせい': '先生',
    'ともだち': '友達',
    'にほん': '日本',
    'くに': '国',
    'きました': '来ました',
    'しゅみ': '趣味',
    'おんがく': '音楽',
    'えいが': '映画',
    'よむ': '読む',
    'きく': '聞く',
    'にほんご': '日本語',
    'えいご': '英語',
    'はなします': '話します',
    'すこし': '少し',
    'べんきょう': '勉強',
    'まいにち': '毎日',
    'いち': '一',
    'に': '二',
    'さん': '三',
    'よん': '四',
    'ご': '五',
    'じゅう': '十',
    'えん': '円',
    'たかい': '高い',
    'やすい': '安い',
    'ひゃく': '百',
    'せん': '千',
    'ひとつ': '一つ',
    'ふたつ': '二つ',
    'みっつ': '三つ',
    'にん': '人',
    'まい': '枚',
    'ほん': '本',
    'さかな': '魚',
    'にく': '肉',
    'やさい': '野菜',
    'くだもの': '果物',
    'みず': '水',
    'おちゃ': 'お茶',
    'ぎゅうにゅう': '牛乳',
    'ちゅうもん': '注文',
    'まつ': '待つ',
    'からい': '辛い',
    'あまい': '甘い',
    'べつべつ': '別々',
    'いく': '行く',
    'くる': '来る',
    'かえる': '帰る',
    'たべる': '食べる',
    'のむ': '飲む',
    'ねる': '寝る',
    'おきる': '起きる',
    'はたらく': '働く',
    'べんきょうする': '勉強する',
    'みる': '見る',
    'あさ': '朝',
    'ひる': '昼',
    'よる': '夜',
    'きょう': '今日',
    'あした': '明日',
    'きのう': '昨日',
    'ときどき': '時々',
    'まいあさ': '毎朝',
    'えき': '駅',
    'がっこう': '学校',
    'いえ': '家',
    'みせ': '店',
    'こうえん': '公園',
    'びょういん': '病院',
    'みぎ': '右',
    'ひだり': '左',
    'かど': '角',
    'ちかい': '近い',
    'とおい': '遠い',
    'でんしゃ': '電車',
    'くるま': '車',
    'じてんしゃ': '自転車',
    'あるく': '歩く',
    'きっぷ': '切符',
    'みち': '道',
    'ちず': '地図',
    'とまる': '止まる',
    'のりば': '乗り場',
    'まよう': '迷う',
    'ちち': '父',
    'はは': '母',
    'あに': '兄',
    'あね': '姉',
    'おとうと': '弟',
    'いもうと': '妹',
    'おとうさん': 'お父さん',
    'おかあさん': 'お母さん',
    'おじいさん': 'お祖父さん',
    'おばあさん': 'お祖母さん',
    'こども': '子供',
    'かぞく': '家族',
    'いま': '今',
    'じかん': '時間',
    'いちじ': '一時',
    'はん': '半',
    'ごぜん': '午前',
    'ごご': '午後',
    'げつようび': '月曜日',
    'きんようび': '金曜日',
    'どようび': '土曜日',
    'にちようび': '日曜日',
    'しゅうまつ': '週末',
    'たんじょうび': '誕生日',
    'てんき': '天気',
    'はれ': '晴れ',
    'あめ': '雨',
    'くもり': '曇り',
    'ゆき': '雪',
    'かぜ': '風',
    'あつい': '暑い',
    'さむい': '寒い',
    'あたたかい': '暖かい',
    'すずしい': '涼しい',
    'はる': '春',
    'なつ': '夏',
    'ふく': '服',
    'くつ': '靴',
    'ぼうし': '帽子',
    'かばん': '鞄',
    'いろ': '色',
    'あかい': '赤い',
    'あおい': '青い',
    'おおきい': '大きい',
    'ちいさい': '小さい',
    'しちゃく': '試着',
    'りょこう': '旅行',
    'りょうり': '料理',
    'しゃしん': '写真',
    'すき': '好き',
    'じょうず': '上手',
    'およぐ': '泳ぐ',
    'はしる': '走る',
    'うたう': '歌う',
    'あそぶ': '遊ぶ',
    'あたま': '頭',
    'め': '目',
    'みみ': '耳',
    'くち': '口',
    'て': '手',
    'あし': '足',
    'びょうき': '病気',
    'ねつ': '熱',
    'くすり': '薬',
    'いたい': '痛い',
    'いしゃ': '医者',
    'やすむ': '休む',
  };

  /// What may follow a word inside one block of a spaced sentence.
  static const _endings = [
    'ですね', 'ですか', 'ですよ', 'でした', 'です', 'から', 'まで',
    'は', 'が', 'を', 'に', 'で', 'へ', 'と', 'の', 'も',
  ];
  static final _punctuation = RegExp(r'[。、？！?!.]+$');

  /// [text] cut into pieces; a piece with a reading is shown as kanji.
  static List<({String text, String? reading})> split(String text) {
    final pieces = <({String text, String? reading})>[];
    var plain = '';
    for (final (index, block) in text.split(' ').indexed) {
      if (index > 0) plain += ' ';
      var stem = block.replaceFirst(_punctuation, '');
      if (!words.containsKey(stem)) {
        for (final ending in _endings) {
          final shorter = stem.endsWith(ending)
              ? stem.substring(0, stem.length - ending.length)
              : '';
          if (words.containsKey(shorter)) {
            stem = shorter;
            break;
          }
        }
      }
      final kanji = words[stem];
      if (kanji == null || !block.startsWith(stem)) {
        plain += block;
        continue;
      }
      if (plain.isNotEmpty) pieces.add((text: plain, reading: null));
      pieces.add((text: kanji, reading: stem));
      plain = block.substring(stem.length);
    }
    if (plain.isNotEmpty) pieces.add((text: plain, reading: null));
    return pieces;
  }
}
