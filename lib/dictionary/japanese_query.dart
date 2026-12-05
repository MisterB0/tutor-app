/// Query normalisation for the offline JMdict search.
///
/// The dictionary stores lower-case terms (kanji, kana and English glosses).
/// A learner may type "taberu", "タベル", "食べました" or "tabetakunai", so the
/// search expands one query into a handful of candidate dictionary forms and
/// lets the indexed prefix scan decide which of them actually exist.
///
/// Everything here is pure Dart and unit tested in
/// `test/dictionary_search_test.dart`.
library;

/// Lower-cases, folds full-width ASCII and collapses whitespace.
String normalizeDictionaryQuery(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.trim().runes) {
    if (rune >= 0xFF01 && rune <= 0xFF5E) {
      buffer.writeCharCode(rune - 0xFEE0);
    } else if (rune == 0x3000) {
      buffer.write(' ');
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _isKanaRune(int rune) =>
    (rune >= 0x3041 && rune <= 0x3096) || (rune >= 0x30A1 && rune <= 0x30F6);

bool _isJapaneseRune(int rune) =>
    _isKanaRune(rune) ||
    (rune >= 0x3400 && rune <= 0x9FFF) ||
    (rune >= 0xF900 && rune <= 0xFAFF);

bool _hasJapanese(String text) => text.runes.any(_isJapaneseRune);

bool _isKanaOnly(String text) {
  var found = false;
  for (final rune in text.runes) {
    if (_isKanaRune(rune)) {
      found = true;
    } else if (!_isJapaneseRune(rune)) {
      return false;
    }
  }
  return found;
}

String katakanaToHiragana(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    buffer.writeCharCode(rune >= 0x30A1 && rune <= 0x30F6 ? rune - 0x60 : rune);
  }
  return buffer.toString();
}

String hiraganaToKatakana(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    buffer.writeCharCode(rune >= 0x3041 && rune <= 0x3096 ? rune + 0x60 : rune);
  }
  return buffer.toString();
}

/// Hepburn / wāpuro romaji mapped to hiragana.
const Map<String, String> _romaji = {
  'a': 'あ',
  'i': 'い',
  'u': 'う',
  'e': 'え',
  'o': 'お',
  'ka': 'か',
  'ki': 'き',
  'ku': 'く',
  'ke': 'け',
  'ko': 'こ',
  'sa': 'さ',
  'shi': 'し',
  'si': 'し',
  'su': 'す',
  'se': 'せ',
  'so': 'そ',
  'ta': 'た',
  'chi': 'ち',
  'ti': 'ち',
  'tsu': 'つ',
  'tu': 'つ',
  'te': 'て',
  'to': 'と',
  'na': 'な',
  'ni': 'に',
  'nu': 'ぬ',
  'ne': 'ね',
  'no': 'の',
  'ha': 'は',
  'hi': 'ひ',
  'fu': 'ふ',
  'hu': 'ふ',
  'he': 'へ',
  'ho': 'ほ',
  'ma': 'ま',
  'mi': 'み',
  'mu': 'む',
  'me': 'め',
  'mo': 'も',
  'ya': 'や',
  'yu': 'ゆ',
  'yo': 'よ',
  'yi': 'い',
  'ye': 'え',
  'ra': 'ら',
  'ri': 'り',
  'ru': 'る',
  're': 'れ',
  'ro': 'ろ',
  'wa': 'わ',
  'wo': 'を',
  'wi': 'うぃ',
  'we': 'うぇ',
  'ga': 'が',
  'gi': 'ぎ',
  'gu': 'ぐ',
  'ge': 'げ',
  'go': 'ご',
  'za': 'ざ',
  'ji': 'じ',
  'zi': 'じ',
  'zu': 'ず',
  'ze': 'ぜ',
  'zo': 'ぞ',
  'da': 'だ',
  'di': 'ぢ',
  'du': 'づ',
  'de': 'で',
  'do': 'ど',
  'ba': 'ば',
  'bi': 'び',
  'bu': 'ぶ',
  'be': 'べ',
  'bo': 'ぼ',
  'pa': 'ぱ',
  'pi': 'ぴ',
  'pu': 'ぷ',
  'pe': 'ぺ',
  'po': 'ぽ',
  'va': 'ゔぁ',
  'vi': 'ゔぃ',
  'vu': 'ゔ',
  've': 'ゔぇ',
  'vo': 'ゔぉ',
  'fa': 'ふぁ',
  'fi': 'ふぃ',
  'fe': 'ふぇ',
  'fo': 'ふぉ',
  'kya': 'きゃ',
  'kyu': 'きゅ',
  'kyo': 'きょ',
  'gya': 'ぎゃ',
  'gyu': 'ぎゅ',
  'gyo': 'ぎょ',
  'sha': 'しゃ',
  'shu': 'しゅ',
  'sho': 'しょ',
  'she': 'しぇ',
  'sya': 'しゃ',
  'syu': 'しゅ',
  'syo': 'しょ',
  'ja': 'じゃ',
  'ju': 'じゅ',
  'jo': 'じょ',
  'je': 'じぇ',
  'jya': 'じゃ',
  'jyu': 'じゅ',
  'jyo': 'じょ',
  'zya': 'じゃ',
  'zyu': 'じゅ',
  'zyo': 'じょ',
  'cha': 'ちゃ',
  'chu': 'ちゅ',
  'cho': 'ちょ',
  'che': 'ちぇ',
  'tya': 'ちゃ',
  'tyu': 'ちゅ',
  'tyo': 'ちょ',
  'cya': 'ちゃ',
  'cyu': 'ちゅ',
  'cyo': 'ちょ',
  'nya': 'にゃ',
  'nyu': 'にゅ',
  'nyo': 'にょ',
  'hya': 'ひゃ',
  'hyu': 'ひゅ',
  'hyo': 'ひょ',
  'bya': 'びゃ',
  'byu': 'びゅ',
  'byo': 'びょ',
  'pya': 'ぴゃ',
  'pyu': 'ぴゅ',
  'pyo': 'ぴょ',
  'mya': 'みゃ',
  'myu': 'みゅ',
  'myo': 'みょ',
  'rya': 'りゃ',
  'ryu': 'りゅ',
  'ryo': 'りょ',
  'dya': 'ぢゃ',
  'dyu': 'ぢゅ',
  'dyo': 'ぢょ',
  'tsa': 'つぁ',
  'tsi': 'つぃ',
  'tse': 'つぇ',
  'tso': 'つぉ',
  'xa': 'ぁ',
  'xi': 'ぃ',
  'xu': 'ぅ',
  'xe': 'ぇ',
  'xo': 'ぉ',
  'la': 'ぁ',
  'li': 'ぃ',
  'lu': 'ぅ',
  'le': 'ぇ',
  'lo': 'ぉ',
  'xya': 'ゃ',
  'xyu': 'ゅ',
  'xyo': 'ょ',
  'lya': 'ゃ',
  'lyu': 'ゅ',
  'lyo': 'ょ',
  'xtu': 'っ',
  'ltu': 'っ',
  'xtsu': 'っ',
  'ltsu': 'っ',
  'xwa': 'ゎ',
  'lwa': 'ゎ',
  '-': 'ー',
};

bool _isConsonant(String character) =>
    character.isNotEmpty && !'aeiou'.contains(character);

/// Converts a romaji query to hiragana, or returns `null` when the text is not
/// pure romaji (e.g. it already contains kana or kanji).
String? romajiToKana(String input) {
  final text = input.toLowerCase();
  if (text.isEmpty || !RegExp(r"^[a-z\-' ]+$").hasMatch(text)) return null;
  final out = StringBuffer();
  var index = 0;
  while (index < text.length) {
    final rest = text.substring(index);
    if (rest.startsWith("n'")) {
      out.write('ん');
      index += 2;
      continue;
    }
    // "matcha" -> まっちゃ, "gakkou" -> がっこう.
    if (rest.startsWith('tch')) {
      out.write('っ');
      index += 1;
      continue;
    }
    if (rest.length >= 2 &&
        rest[0] == rest[1] &&
        _isConsonant(rest[0]) &&
        rest[0] != 'n') {
      out.write('っ');
      index += 1;
      continue;
    }
    if (rest[0] == 'n') {
      final next = rest.length > 1 ? rest[1] : '';
      if (next.isEmpty || !'aeiouy'.contains(next)) {
        out.write('ん');
        index += 1;
        continue;
      }
    }
    String? kana;
    var length = 0;
    for (var size = 4; size >= 1; size--) {
      if (rest.length < size) continue;
      final match = _romaji[rest.substring(0, size)];
      if (match != null) {
        kana = match;
        length = size;
        break;
      }
    }
    if (kana == null) return null;
    out.write(kana);
    index += length;
  }
  return out.toString();
}

/// Dictionary forms produced by removing a common conjugation.
const Map<String, String> _iStem = {
  'い': 'う',
  'き': 'く',
  'ぎ': 'ぐ',
  'し': 'す',
  'ち': 'つ',
  'に': 'ぬ',
  'び': 'ぶ',
  'み': 'む',
  'り': 'る',
};
const Map<String, String> _aStem = {
  'わ': 'う',
  'か': 'く',
  'が': 'ぐ',
  'さ': 'す',
  'た': 'つ',
  'な': 'ぬ',
  'ば': 'ぶ',
  'ま': 'む',
  'ら': 'る',
};
const Map<String, String> _eStem = {
  'え': 'う',
  'け': 'く',
  'げ': 'ぐ',
  'せ': 'す',
  'て': 'つ',
  'ね': 'ぬ',
  'べ': 'ぶ',
  'め': 'む',
  'れ': 'る',
};
const Map<String, String> _oStem = {
  'お': 'う',
  'こ': 'く',
  'ご': 'ぐ',
  'そ': 'す',
  'と': 'つ',
  'の': 'ぬ',
  'ぼ': 'ぶ',
  'も': 'む',
  'ろ': 'る',
};

String? _stripSuffix(String word, String suffix) {
  if (suffix.isEmpty || word.length <= suffix.length) return null;
  return word.endsWith(suffix)
      ? word.substring(0, word.length - suffix.length)
      : null;
}

String _replaceLastRune(String word, String replacement) {
  final runes = word.runes.toList();
  if (runes.isEmpty) return replacement;
  return String.fromCharCodes([
    ...runes.take(runes.length - 1),
    ...replacement.runes,
  ]);
}

/// Adds the godan/ichidan dictionary forms for a verb stem.
void _addVerbStem(String stem, Map<String, String> row, Set<String> out) {
  if (stem.isEmpty) return;
  final last = String.fromCharCode(stem.runes.last);
  final mapped = row[last];
  if (mapped != null) out.add(_replaceLastRune(stem, mapped));
  out.add('$stemる');
  if (stem.endsWith('し')) {
    out.add('${stem.substring(0, stem.length - 1)}する');
  }
  if (stem == 'き') out.add('くる');
}

/// Maps a stem ending in an e-row kana back to its dictionary form
/// (食べられ -> 食べる, 書け -> 書く).
void _addEMapping(String stem, Set<String> out) {
  if (stem.isEmpty) return;
  final mapped = _eStem[String.fromCharCode(stem.runes.last)];
  if (mapped != null) out.add(_replaceLastRune(stem, mapped));
}

/// Adds the dictionary forms for a て/た or で/だ stem.
void _addTeStem(String stem, bool voiced, Set<String> out) {
  if (stem.isEmpty) return;
  switch (String.fromCharCode(stem.runes.last)) {
    case 'っ':
      for (final ending in const ['う', 'つ', 'る']) {
        out.add(_replaceLastRune(stem, ending));
      }
      // 行く is irregular in the て/た form (行って, 行った).
      if (stem == '行っ') out.add('行く');
      if (stem == 'いっ') out.add('いく');
    case 'ん':
      for (final ending in const ['ぬ', 'ぶ', 'む']) {
        out.add(_replaceLastRune(stem, ending));
      }
    case 'い':
      out.add(_replaceLastRune(stem, voiced ? 'ぐ' : 'く'));
    case 'し':
      out.add(_replaceLastRune(stem, 'す'));
      if (stem == 'し') out.add('する');
    default:
      _addEMapping(stem, out);
      out.add('$stemる');
  }
}

/// Candidate dictionary forms for a conjugated Japanese word.
///
/// The result is intentionally generous: unknown candidates simply do not
/// exist in JMdict, so the indexed lookup filters them out for free.
List<String> deinflectJapanese(String word) {
  final out = <String>{};
  if (!_hasJapanese(word)) return const [];

  for (final suffix in const ['ませんでした', 'ましょう', 'ません', 'ました', 'ます']) {
    final stem = _stripSuffix(word, suffix);
    if (stem != null) _addVerbStem(stem, _iStem, out);
  }
  for (final suffix in const ['て', 'た']) {
    final stem = _stripSuffix(word, suffix);
    if (stem != null) _addTeStem(stem, false, out);
  }
  for (final suffix in const ['で', 'だ']) {
    final stem = _stripSuffix(word, suffix);
    if (stem != null) _addTeStem(stem, true, out);
  }
  for (final suffix in const ['なかった', 'ない']) {
    final stem = _stripSuffix(word, suffix);
    if (stem != null) {
      _addVerbStem(stem, _aStem, out);
      if (stem.endsWith('られ')) {
        // 食べられない -> 食べる (potential/passive stem).
        out.add('${stem.substring(0, stem.length - 2)}る');
      } else {
        _addEMapping(stem, out);
      }
      if (stem.endsWith('し')) {
        out.add('${stem.substring(0, stem.length - 1)}する');
      }
      if (stem == 'こ') out.add('くる');
    }
  }
  for (final suffix in const ['られる', 'させる']) {
    final stem = _stripSuffix(word, suffix);
    if (stem != null) out.add('$stemる');
  }
  for (final suffix in const ['れる', 'せる']) {
    final stem = _stripSuffix(word, suffix);
    if (stem != null) _addVerbStem(stem, _aStem, out);
  }
  final conditional = _stripSuffix(word, 'ば');
  if (conditional != null) _addVerbStem(conditional, _eStem, out);
  final volitional = _stripSuffix(word, 'よう');
  if (volitional != null) out.add('$volitionalる');
  final volitionalGodan = _stripSuffix(word, 'う');
  if (volitionalGodan != null) _addVerbStem(volitionalGodan, _oStem, out);
  final imperative = _stripSuffix(word, 'ろ');
  if (imperative != null) out.add('$imperativeる');
  // Potential form of godan verbs: 書ける -> 書く.
  for (final entry in _eStem.entries) {
    final stem = _stripSuffix(word, '${entry.key}る');
    if (stem != null) out.add('$stem${entry.value}');
  }
  // Adjectives: 高かった -> 高い.
  for (final suffix in const ['くなかった', 'かった', 'くない', 'くて', 'ければ', 'く']) {
    final stem = _stripSuffix(word, suffix);
    if (stem != null) out.add('$stemい');
  }

  out.removeWhere(
    (candidate) => candidate == word || candidate.runes.length < 2,
  );
  return out.take(12).toList(growable: false);
}

/// ず/づ and じ/ぢ are interchangeable in many words (つづく vs つずく), so both
/// spellings are searched.
Iterable<String> _yotsuganaForms(String kana) sync* {
  if (kana.contains('ず') || kana.contains('じ')) {
    yield kana.replaceAll('ず', 'づ').replaceAll('じ', 'ぢ');
  }
  if (kana.contains('づ') || kana.contains('ぢ')) {
    yield kana.replaceAll('づ', 'ず').replaceAll('ぢ', 'じ');
  }
}

/// Greetings and particle phrases are written with は but typed with わ
/// (こんにちわ -> こんにちは).
Iterable<String> _topicWaForms(String kana) sync* {
  if (kana.endsWith('わ') && kana.length > 1) {
    yield '${kana.substring(0, kana.length - 1)}は';
  }
}

/// All forms worth searching for [raw], most literal first.
///
/// The original query always comes first so exact English and Japanese matches
/// outrank candidates produced by romaji conversion or deinflection.
List<String> dictionarySearchVariants(String raw, {int limit = 16}) {
  final base = normalizeDictionaryQuery(raw);
  if (base.isEmpty) return const [];
  // A single character (or letter) is a prefix search on its own; expanding it
  // would only multiply expensive scans without adding useful matches.
  if (base.runes.length < 2) return [base];
  final variants = <String>{base};
  final kana = _hasJapanese(base) ? null : romajiToKana(base);
  if (kana != null && kana.isNotEmpty) variants.add(kana);

  final seeds = variants.toList(growable: false);
  for (final seed in seeds) {
    if (!_hasJapanese(seed)) continue;
    final forms = <String>{seed};
    if (_isKanaOnly(seed)) {
      forms.add(katakanaToHiragana(seed));
      forms.add(hiraganaToKatakana(seed));
    }
    for (final form in forms) {
      variants.add(form);
      variants.addAll(deinflectJapanese(form));
      for (final alternate in [
        ..._yotsuganaForms(form),
        ..._topicWaForms(form),
      ]) {
        variants.add(alternate);
        variants.addAll(deinflectJapanese(alternate));
      }
    }
  }
  return variants
      .where((variant) => variant.isNotEmpty)
      .take(limit)
      .toList(growable: false);
}
