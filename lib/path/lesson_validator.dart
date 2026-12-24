import '../dictionary/japanese_query.dart';
import 'path_models.dart';

/// Checks AI-written lesson content before it may replace the fixed content.
///
/// A small model likes to invent words and mix scripts, so every sentence is
/// checked on its own. Good sentences are cleaned and kept, bad ones dropped.
/// When too few survive, the result is null and the fixed lesson stays.
abstract final class LessonValidator {
  static const int minSentences = 5;
  static const int maxSentences = 8;
  static const int dialogueLines = 4;

  /// A sentence longer than this needs spaces between its words. The sentence
  /// builder cuts tiles at spaces, exactly like the fixed curriculum text.
  static const int _maxUnspacedLength = 12;

  /// Returns the cleaned content, or null when it must not be used.
  ///
  /// [json] is the decoded model reply and may have any shape. The dialogue is
  /// optional: an invalid one is dropped without rejecting the sentences.
  static PathLessonContent? validate({
    required Object? json,
    required List<PathWord> allowedWords,
    required int maxSentenceLength,
    bool allowKanji = true,
  }) {
    if (json is! Map) return null;
    final rawSentences = json['sentences'];
    if (rawSentences is! List) return null;

    final wordsById = {for (final word in allowedWords) word.id: word};
    final seen = <String>{};
    final sentences = <PathSentence>[];
    for (final raw in rawSentences) {
      if (sentences.length >= maxSentences) break;
      final sentence = _sentence(raw, wordsById, maxSentenceLength, allowKanji);
      if (sentence != null && seen.add(compact(sentence.ja))) {
        sentences.add(sentence);
      }
    }
    if (sentences.length < minSentences) return null;
    return PathLessonContent(
      sentences: List.unmodifiable(sentences),
      dialogue: _dialogue(json['dialogue'], maxSentenceLength, allowKanji),
    );
  }

  static PathSentence? _sentence(
    Object? raw,
    Map<String, PathWord> wordsById,
    int maxLength,
    bool allowKanji,
  ) {
    if (raw is! Map) return null;
    final text = _text(raw, maxLength, allowKanji);
    final rawIds = raw['word_ids'];
    if (text == null || rawIds is! List || rawIds.isEmpty) return null;

    final ja = compact(text.ja);
    final reading = compact(text.reading);
    // Lessons teach verbs as たべる, but sentences need たべます.
    final baseForms = {
      for (final part in '${text.ja} ${text.reading}'.split(' '))
        ...deinflectJapanese(part.replaceAll(_punctuation, '')),
    };
    final used = <String>{};
    for (final rawId in rawIds) {
      final id = '$rawId'.trim();
      final word = wordsById[id];
      if (word == null) return null;
      // Only words that really occur count as practised, so the statistics
      // never credit a word the learner did not see.
      if (_contains(ja, word.writing) ||
          _contains(ja, word.reading) ||
          _contains(reading, word.reading) ||
          baseForms.contains(compact(word.writing)) ||
          baseForms.contains(compact(word.reading))) {
        used.add(id);
      }
    }
    if (used.isEmpty) return null;
    return PathSentence(
      ja: text.ja,
      reading: text.reading,
      en: text.en,
      wordIds: List.unmodifiable(used),
    );
  }

  static List<PathDialogueLine> _dialogue(
    Object? raw,
    int maxLength,
    bool allowKanji,
  ) {
    if (raw is! List || raw.length != dialogueLines) return const [];
    final lines = <PathDialogueLine>[];
    for (final item in raw) {
      if (item is! Map) return const [];
      final speaker = '${item['speaker'] ?? ''}'.trim().toUpperCase();
      final text = _text(item, maxLength, allowKanji);
      if (text == null || (speaker != 'A' && speaker != 'B')) return const [];
      lines.add(
        PathDialogueLine(
          speaker: speaker,
          ja: text.ja,
          reading: text.reading,
          en: text.en,
        ),
      );
    }
    return List.unmodifiable(lines);
  }

  /// The character and length rules shared by sentences and dialogue lines.
  static ({String ja, String reading, String en})? _text(
    Map<Object?, Object?> raw,
    int maxLength,
    bool allowKanji,
  ) {
    final rawJa = raw['ja'];
    final rawReading = raw['reading'];
    final rawEn = raw['en'];
    if (rawJa is! String || rawReading is! String || rawEn is! String) {
      return null;
    }
    final ja = _normalize(rawJa);
    var reading = _normalize(rawReading);
    final en = rawEn.trim();
    if (ja.isEmpty || reading.isEmpty || en.isEmpty) return null;
    if (_japanese.hasMatch(en)) return null;
    if (_foreignLetter.hasMatch(ja) || _foreignLetter.hasMatch(reading)) {
      return null;
    }
    // 「なまえは です」: a small model sometimes leaves the word out.
    if (_missingWord.hasMatch(ja)) return null;
    if (!_japanese.hasMatch(ja) || _kanji.hasMatch(reading)) return null;
    final hasKanji = _kanji.hasMatch(ja);
    if (hasKanji && !allowKanji) return null;
    final length = compact(ja).length;
    if (length > maxLength) return null;
    if (length > _maxUnspacedLength && !ja.contains(' ')) return null;
    // Text without kanji is its own reading. Copying it removes a common
    // source of wrong romaji.
    if (!hasKanji) reading = ja.replaceFirst(RegExp(r'[。．.]$'), '');
    return (ja: ja, reading: reading, en: en[0].toUpperCase() + en.substring(1));
  }

  static bool _contains(String text, String word) {
    final needle = compact(word);
    return needle.isNotEmpty && text.contains(needle);
  }

  /// Single spaces, and particles attached to the word before them as in the
  /// fixed lessons: 「わたし は がくせい です。」 becomes 「わたしは がくせいです。」.
  static String _normalize(String text) => text
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r' (?=[。、！？])'), '')
      .replaceAllMapped(
        RegExp(
          r'(?<=[^\s。、！？]) (?=(?:は|が|を|に|へ|で|と|も|の|か|ですか|です|でした)(?:[\s。、！？]|$))',
        ),
        (_) => '',
      );

  /// [text] without spaces, for comparisons.
  static String compact(String text) => text.replaceAll(RegExp(r'\s+'), '');

  static bool hasKanji(String text) => _kanji.hasMatch(text);

  static final RegExp _punctuation = RegExp(r'[。、！？「」]');

  static final RegExp _missingWord = RegExp(
    r'(?:^|\s|。)(?:です|ですか)(?:[。？]|$)|[^\s]+[はがを]です|[はがを][。？]?$',
  );

  static final RegExp _kanji = RegExp(r'\p{Script=Han}', unicode: true);

  static final RegExp _japanese = RegExp(
    r'[\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Han}]',
    unicode: true,
  );

  /// Any letter that is not Japanese. Digits and punctuation are fine.
  static final RegExp _foreignLetter = RegExp(
    r'(?![\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Han}ー])\p{L}',
    unicode: true,
  );
}
