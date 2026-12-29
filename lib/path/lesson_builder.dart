import 'dart:math' as math;

import '../dictionary/japanese_query.dart' show hiraganaToKatakana;
import '../kana/romaji.dart';
import 'path_mastery.dart';
import 'path_models.dart';

/// One step of a path lesson. Exercises are built by [LessonBuilder] from the
/// fixed content only, so a lesson works without a model or a network.
enum PathExerciseKind {
  wordCards,
  match,
  choice,
  listen,
  sentence,
  cloze,
  dialogue,
  type,
  speak,
}

sealed class PathExercise {
  const PathExercise({
    required this.id,
    required this.kind,
    required this.wordIds,
    this.graded = true,
  });

  final String id;
  final PathExerciseKind kind;

  /// Words whose statistics change when the exercise is answered.
  final List<String> wordIds;

  /// Ungraded steps (word cards, dialogue) never cost stars.
  final bool graded;

  /// The skill this exercise practises, used for per-skill mastery stats.
  PathSkill? get skill => switch (kind) {
    PathExerciseKind.wordCards => null,
    PathExerciseKind.match => PathSkill.recognition,
    PathExerciseKind.choice => PathSkill.recognition,
    PathExerciseKind.listen => PathSkill.listening,
    PathExerciseKind.sentence => PathSkill.production,
    PathExerciseKind.cloze => PathSkill.production,
    PathExerciseKind.type => PathSkill.production,
    PathExerciseKind.dialogue => null,
    PathExerciseKind.speak => null,
  };
}

class PathWordCardsExercise extends PathExercise {
  const PathWordCardsExercise({required super.id, required this.words})
    : super(kind: PathExerciseKind.wordCards, wordIds: const [], graded: false);

  final List<PathWord> words;
}

class PathMatchPair {
  const PathMatchPair({
    required this.wordId,
    required this.left,
    required this.right,
  });

  final String wordId;
  final String left;
  final String right;
}

class PathMatchExercise extends PathExercise {
  const PathMatchExercise({
    required super.id,
    required this.pairs,
    required super.wordIds,
  }) : super(kind: PathExerciseKind.match);

  final List<PathMatchPair> pairs;
}

class PathChoiceExercise extends PathExercise {
  const PathChoiceExercise({
    required super.id,
    required this.prompt,
    required this.options,
    required this.answerIndex,
    required super.wordIds,
    this.promptReading,
    this.japanesePrompt = true,
  }) : super(kind: PathExerciseKind.choice);

  final String prompt;
  final String? promptReading;
  final bool japanesePrompt;
  final List<String> options;
  final int answerIndex;

  String get answer => options[answerIndex];
}

/// A word the learner already knows: typed from memory, in kana or romaji.
class PathTypeExercise extends PathExercise {
  PathTypeExercise({
    required super.id,
    required this.word,
    this.synonyms = const [],
  }) : super(kind: PathExerciseKind.type, wordIds: [word.id]);

  final PathWord word;

  /// Other words with the same meaning, which are just as right.
  final List<PathWord> synonyms;

  bool accepts(String input) {
    final typed = _plain(input);
    if (typed.isEmpty) return false;
    for (final candidate in [word, ...synonyms]) {
      final kana = candidate.reading.isEmpty
          ? candidate.writing
          : candidate.reading;
      final romaji = _plain(Romaji.toRomaji(kana));
      if (typed == _plain(candidate.writing) ||
          typed == _plain(kana) ||
          typed == romaji ||
          // The greetings end in は, which is said and typed as "wa".
          (kana.startsWith('こん') &&
              kana.endsWith('は') &&
              typed == '${romaji.substring(0, romaji.length - 2)}wa')) {
        return true;
      }
    }
    return false;
  }

  static final RegExp _ignored = RegExp(r"[\s。、！？!?.,'’\-]");

  /// Accents and ¿¡ are not asked of the phone keyboard.
  static const Map<String, String> _accents = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
  };

  static String _plain(String text) => hiraganaToKatakana(
    text
        .toLowerCase()
        .replaceAll(_ignored, '')
        .replaceAllMapped(RegExp('[áéíóúüñ¿¡]'), (m) => _accents[m[0]] ?? ''),
  );
}

class PathListenExercise extends PathExercise {
  PathListenExercise({
    required super.id,
    required this.word,
    required this.options,
    required this.answerIndex,
  }) : super(kind: PathExerciseKind.listen, wordIds: [word.id]);

  final PathWord word;
  final List<String> options;
  final int answerIndex;

  String get answer => options[answerIndex];
}

class PathSentenceExercise extends PathExercise {
  const PathSentenceExercise({
    required super.id,
    required this.sentence,
    required this.tiles,
    required this.answer,
    required super.wordIds,
  }) : super(kind: PathExerciseKind.sentence);

  final PathSentence sentence;

  /// Shuffled tokens shown as tiles. Same multiset as [answer].
  final List<String> tiles;
  final List<String> answer;
}

class PathClozeExercise extends PathExercise {
  const PathClozeExercise({
    required super.id,
    required this.sentence,
    required this.display,
    required this.options,
    required this.answerIndex,
    required super.wordIds,
    this.grammar = false,
  }) : super(kind: PathExerciseKind.cloze);

  /// A grammar question. [display] is empty when a whole sentence is picked.
  final bool grammar;

  final PathSentence sentence;

  /// The sentence with the removed word replaced by a visible blank.
  final String display;
  final List<String> options;
  final int answerIndex;

  String get answer => options[answerIndex];

  /// The reading with the same gap as [display], to show before the answer.
  /// Null when the gap cannot be found, so nothing gives the word away.
  String? get blankedReading {
    if (grammar) return display.isEmpty ? null : display;
    final source = sentence.reading.isEmpty ? sentence.ja : sentence.reading;
    return source.contains(answer) ? source.replaceFirst(answer, '＿＿') : null;
  }
}

class PathDialogueExercise extends PathExercise {
  const PathDialogueExercise({required super.id, required this.lines})
    : super(kind: PathExerciseKind.dialogue, wordIds: const [], graded: false);

  final List<PathDialogueLine> lines;
}

/// Say a word or sentence aloud. Never scored: the phone's recognition is too
/// unsure to take stars away.
class PathSpeakExercise extends PathExercise {
  const PathSpeakExercise({
    required super.id,
    required this.text,
    required this.reading,
    required this.meaning,
  }) : super(kind: PathExerciseKind.speak, wordIds: const [], graded: false);

  final String text;
  final String reading;
  final String meaning;
}

/// Builds a deterministic exercise list for a lesson node.
///
/// Determinism matters: after an app restart the same list is rebuilt so the
/// saved session can resume at the same exercise. Shuffles use a seed derived
/// from the node id.
abstract final class LessonBuilder {
  static const int maxCards = 6;
  static const int matchRoundSize = 3;

  static List<PathExercise> build({
    required PathNode node,
    required List<PathWord> words,
    required List<PathSentence> sentences,
    required List<PathDialogueLine> dialogue,
    required List<PathWord> knownWords,
    required bool listeningAvailable,
    List<PathDrill> drills = const [],
    bool speakingAvailable = false,
    int attemptCount = 0,
    Map<String, PathWordStat> wordStats = const {},
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    // Attempts get a fresh shuffle so repeating a lesson does not become a
    // matter of remembering option positions, while the same attempt remains
    // deterministic for session resume.
    final random = math.Random(node.id.hashCode ^ (attemptCount * 7919));
    final exercises = <PathExercise>[];
    if (words.isEmpty && sentences.isEmpty && dialogue.isEmpty) {
      return exercises;
    }

    final orderedWords = _prioritizeWords(words, wordStats, reference);
    final orderedSentences = _prioritizeSentences(
      sentences,
      wordStats,
      reference,
    );

    // A lesson introduces each new word on its own and asks for it at once.
    final introduced = node.isLesson;
    if (introduced) {
      final pool = _pool(orderedWords, knownWords);
      for (final (index, word) in orderedWords.take(maxCards).indexed) {
        exercises.add(
          PathWordCardsExercise(id: '${node.id}_cards_$index', words: [word]),
        );
        // A word the learner types from memory needs no easy question.
        if ((wordStats[word.id]?.correctStreak ?? 0) >= 2) continue;
        final question = _choice(
          '${node.id}_intro_$index',
          word,
          false,
          pool,
          knownWords,
          random,
        );
        if (question != null) exercises.add(question);
      }
    } else if (orderedWords.isNotEmpty) {
      exercises.add(
        PathWordCardsExercise(
          id: '${node.id}_cards',
          words: orderedWords.take(maxCards).toList(growable: false),
        ),
      );
    }

    final matchRounds = _matchRounds(node, orderedWords);
    if (matchRounds.isNotEmpty) exercises.add(matchRounds.first);

    exercises.addAll(
      _choices(node, orderedWords, knownWords, random, wordStats, introduced),
    );

    if (matchRounds.length > 1) exercises.addAll(matchRounds.skip(1));

    exercises.addAll(_sentenceExercises(node, orderedSentences, random));
    if (listeningAvailable) {
      exercises.addAll(
        _listeningExercises(
          node,
          orderedWords,
          knownWords,
          random,
          wordStats: wordStats,
          now: reference,
        ),
      );
    }
    exercises.addAll(
      _clozeExercises(
        node,
        orderedSentences,
        orderedWords,
        knownWords,
        random,
        wordStats: wordStats,
        now: reference,
      ),
    );

    for (final (index, drill) in drills.indexed) {
      exercises.add(_drillExercise('${node.id}_grammar_$index', drill, random));
    }

    if (dialogue.isNotEmpty) {
      exercises.add(
        PathDialogueExercise(id: '${node.id}_dialogue', lines: dialogue),
      );
    }
    // Last: one word and one sentence to say aloud.
    if (speakingAvailable) {
      if (orderedWords
              .where((word) => word.writing.trim().isNotEmpty)
              .firstOrNull
          case final word?) {
        exercises.add(
          PathSpeakExercise(
            id: '${node.id}_speak_word',
            text: word.writing,
            reading: word.reading,
            meaning: word.meaning,
          ),
        );
      }
      if (orderedSentences.firstOrNull case final sentence?) {
        exercises.add(
          PathSpeakExercise(
            id: '${node.id}_speak_sentence',
            text: sentence.ja,
            reading: sentence.reading,
            meaning: sentence.en,
          ),
        );
      }
    }
    return exercises;
  }

  static PathClozeExercise _drillExercise(
    String id,
    PathDrill drill,
    math.Random random,
  ) {
    final answer = drill.options.first;
    final options = [...drill.options]..shuffle(random);
    return PathClozeExercise(
      id: id,
      sentence: PathSentence(
        ja: drill.prompt.isEmpty
            ? answer
            : drill.prompt.replaceFirst('＿', answer),
        reading: '',
        en: drill.en,
        wordIds: const [],
      ),
      display: drill.prompt.replaceFirst('＿', '＿＿'),
      options: List.unmodifiable(options),
      answerIndex: options.indexOf(answer),
      wordIds: const [],
      grammar: true,
    );
  }

  /// Moves due, weak and high-error words to the front while keeping the
  /// curriculum order for words without statistics.
  static List<PathWord> _prioritizeWords(
    List<PathWord> words,
    Map<String, PathWordStat> wordStats,
    DateTime now,
  ) {
    if (wordStats.isEmpty || words.length < 2) return words;
    final indexed = words.indexed.toList();
    indexed.sort((a, b) {
      final pa = wordStats[a.$2.id]?.priorityAt(now) ?? 0;
      final pb = wordStats[b.$2.id]?.priorityAt(now) ?? 0;
      final byPriority = pb.compareTo(pa);
      return byPriority != 0 ? byPriority : a.$1.compareTo(b.$1);
    });
    return [for (final entry in indexed) entry.$2];
  }

  static double _skillPriority(
    PathWord word,
    PathSkill skill,
    Map<String, PathWordStat> wordStats,
    DateTime now,
  ) {
    final stat = wordStats[word.id];
    if (stat == null || stat.seen <= 0) return 0;
    return stat.priorityAt(now) + (1 - stat.skillMasteryAt(skill, now)) * 40;
  }

  static List<PathSentence> _prioritizeSentences(
    List<PathSentence> sentences,
    Map<String, PathWordStat> wordStats,
    DateTime now,
  ) {
    if (wordStats.isEmpty || sentences.length < 2) return sentences;
    double score(PathSentence sentence) {
      var best = 0.0;
      for (final id in sentence.wordIds) {
        final stat = wordStats[id];
        if (stat == null || stat.seen <= 0) continue;
        final priority = stat.priorityAt(now);
        if (priority > best) best = priority;
      }
      return best;
    }

    final indexed = sentences.indexed.toList();
    indexed.sort((a, b) {
      final byPriority = score(b.$2).compareTo(score(a.$2));
      return byPriority != 0 ? byPriority : a.$1.compareTo(b.$1);
    });
    return [for (final entry in indexed) entry.$2];
  }

  static List<PathMatchExercise> _matchRounds(
    PathNode node,
    List<PathWord> words,
  ) {
    final rounds = <PathMatchExercise>[];
    for (var start = 0; start < words.length; start += matchRoundSize) {
      final chunk = words
          .skip(start)
          .take(matchRoundSize)
          .toList(growable: false);
      if (chunk.length < 2) break;
      rounds.add(
        PathMatchExercise(
          id: '${node.id}_match_$start',
          pairs: [
            for (final word in chunk)
              PathMatchPair(
                wordId: word.id,
                left: word.writing,
                right: word.meaning,
              ),
          ],
          wordIds: [for (final word in chunk) word.id],
        ),
      );
    }
    return rounds;
  }

  static List<PathExercise> _choices(
    PathNode node,
    List<PathWord> words,
    List<PathWord> knownWords,
    math.Random random,
    Map<String, PathWordStat> wordStats,
    bool introduced,
  ) {
    final exercises = <PathExercise>[];
    final pool = _pool(words, knownWords);
    for (var index = 0; index < words.length; index++) {
      final word = words[index];
      // Right twice in a row: recall it instead of picking it from a list.
      if ((wordStats[word.id]?.correctStreak ?? 0) >= 2) {
        exercises.add(
          PathTypeExercise(
            id: '${node.id}_type_$index',
            word: word,
            synonyms: [
              for (final other in pool)
                if (other.id != word.id && other.meaning == word.meaning) other,
            ],
          ),
        );
        continue;
      }
      // After the introduction asked for the meaning, ask the other way round.
      final question = _choice(
        '${node.id}_choice_$index',
        word,
        introduced || (index.isOdd && words.length > 2),
        pool,
        knownWords,
        random,
      );
      if (question != null) exercises.add(question);
    }
    return exercises;
  }

  static PathChoiceExercise? _choice(
    String id,
    PathWord word,
    bool toJapanese,
    List<PathWord> pool,
    List<PathWord> knownWords,
    math.Random random,
  ) {
    final answer = toJapanese ? word.writing : word.meaning;
    final known = knownWords.where((candidate) => candidate.id != word.id);
    final options = _distractors(
      answer: answer,
      candidates: [
        for (final candidate in pool)
          toJapanese ? candidate.writing : candidate.meaning,
      ],
      preferredCandidates: [
        for (final candidate in known)
          toJapanese ? candidate.writing : candidate.meaning,
      ],
      random: random,
    );
    if (options == null) return null;
    final all = [...options, answer]..shuffle(random);
    return PathChoiceExercise(
      id: id,
      prompt: toJapanese ? word.meaning : word.writing,
      promptReading: toJapanese ? null : word.reading,
      japanesePrompt: !toJapanese,
      options: List.unmodifiable(all),
      answerIndex: all.indexOf(answer),
      wordIds: [word.id],
    );
  }

  static List<PathExercise> _listeningExercises(
    PathNode node,
    List<PathWord> words,
    List<PathWord> knownWords,
    math.Random random, {
    Map<String, PathWordStat> wordStats = const {},
    DateTime? now,
  }) {
    final pool = _pool(words, knownWords);
    final exercises = <PathExercise>[];
    final reference = now ?? DateTime.now();
    final selected = words
        .where((word) => word.writing.trim().isNotEmpty)
        .toList();
    if (wordStats.isNotEmpty && selected.length > 1) {
      final indexed = selected.indexed.toList();
      indexed.sort((a, b) {
        final pa = _skillPriority(
          a.$2,
          PathSkill.listening,
          wordStats,
          reference,
        );
        final pb = _skillPriority(
          b.$2,
          PathSkill.listening,
          wordStats,
          reference,
        );
        final byPriority = pb.compareTo(pa);
        return byPriority != 0 ? byPriority : a.$1.compareTo(b.$1);
      });
      selected
        ..clear()
        ..addAll([for (final entry in indexed) entry.$2]);
    }
    var count = 0;
    for (final word in selected) {
      if (count >= 3) break;
      final options = _distractors(
        answer: word.writing,
        candidates: [for (final candidate in pool) candidate.writing],
        preferredCandidates: [
          for (final candidate in knownWords)
            if (candidate.id != word.id) candidate.writing,
        ],
        random: random,
      );
      if (options == null) continue;
      final all = [...options, word.writing]..shuffle(random);
      exercises.add(
        PathListenExercise(
          id: '${node.id}_listen_$count',
          word: word,
          options: List.unmodifiable(all),
          answerIndex: all.indexOf(word.writing),
        ),
      );
      count++;
    }
    return exercises;
  }

  static List<PathExercise> _sentenceExercises(
    PathNode node,
    List<PathSentence> sentences,
    math.Random random,
  ) {
    final exercises = <PathExercise>[];
    final selected = sentences
        .where((sentence) => _tokens(sentence.ja).length >= 2)
        .take(2);
    var index = 0;
    for (final sentence in selected) {
      final answer = _tokens(sentence.ja);
      final tiles = [...answer]..shuffle(random);
      exercises.add(
        PathSentenceExercise(
          id: '${node.id}_sentence_$index',
          sentence: sentence,
          tiles: List.unmodifiable(tiles),
          answer: List.unmodifiable(answer),
          wordIds: sentence.wordIds,
        ),
      );
      index++;
    }
    return exercises;
  }

  static List<PathExercise> _clozeExercises(
    PathNode node,
    List<PathSentence> sentences,
    List<PathWord> words,
    List<PathWord> knownWords,
    math.Random random, {
    Map<String, PathWordStat> wordStats = const {},
    DateTime? now,
  }) {
    final exercises = <PathExercise>[];
    final pool = _pool(words, knownWords);
    final reference = now ?? DateTime.now();
    var index = 0;
    for (final sentence in sentences) {
      if (index >= 2) break;
      String? target;
      PathWord? targetWord;
      for (final word in words) {
        if (word.writing.isEmpty) continue;
        if (!_find(word.writing).hasMatch(sentence.ja)) continue;
        if (targetWord == null ||
            _skillPriority(word, PathSkill.production, wordStats, reference) >
                _skillPriority(
                  targetWord,
                  PathSkill.production,
                  wordStats,
                  reference,
                )) {
          target = word.writing;
          targetWord = word;
        }
      }
      if (target == null) continue;
      final options = _distractors(
        answer: target,
        candidates: [for (final candidate in pool) candidate.writing],
        preferredCandidates: [
          for (final candidate in knownWords)
            if (candidate.id != targetWord?.id) candidate.writing,
        ],
        random: random,
      );
      if (options == null) continue;
      final all = [...options, target]..shuffle(random);
      exercises.add(
        PathClozeExercise(
          id: '${node.id}_cloze_$index',
          sentence: sentence,
          display: sentence.ja.replaceFirst(_find(target), '＿＿'),
          options: List.unmodifiable(all),
          answerIndex: all.indexOf(target),
          wordIds: sentence.wordIds,
        ),
      );
      index++;
    }
    return exercises;
  }

  /// Words are listed lower case, but may start a sentence. Latin words have
  /// to stand alone: `he` is not part of `the`. Korean and Japanese attach
  /// particles, so they match inside a longer one.
  static RegExp _find(String word) {
    const letter = 'A-Za-zÀ-ÿ';
    final pattern = RegExp.escape(word);
    return RegExp(
      RegExp('^[$letter]').hasMatch(word)
          ? '(?<![$letter])$pattern(?![$letter])'
          : pattern,
      caseSensitive: false,
    );
  }

  static List<PathWord> _pool(List<PathWord> words, List<PathWord> knownWords) {
    final seen = <String>{};
    final pool = <PathWord>[];
    for (final word in [...words, ...knownWords]) {
      if (seen.add(word.id)) pool.add(word);
    }
    return pool;
  }

  /// Three distractors, or null when the content cannot provide three
  /// different wrong answers. Options never contain the correct answer.
  static List<String>? _distractors({
    required String answer,
    required List<String> candidates,
    List<String> preferredCandidates = const [],
    required math.Random random,
  }) {
    final answerTrimmed = answer.trim();
    List<String> uniqueCandidates(Iterable<String> source) {
      final unique = <String>[];
      final seen = <String>{};
      for (final candidate in source) {
        final value = candidate.trim();
        if (value.isEmpty || value == answerTrimmed) continue;
        if (value.contains(answerTrimmed) || answerTrimmed.contains(value)) {
          continue;
        }
        if (seen.add(value)) unique.add(value);
      }
      return unique;
    }

    final preferred = uniqueCandidates(preferredCandidates)..shuffle(random);
    final preferredSet = preferred.toSet();
    final rest = uniqueCandidates(
      candidates,
    ).where((value) => !preferredSet.contains(value)).toList()..shuffle(random);
    // Prefer words the learner already knows as plausible distractors, then
    // fill up from the lesson pool when there are not enough known words.
    final pool = [...preferred, ...rest];
    if (pool.length < 3) return null;
    return pool.take(3).toList(growable: false);
  }

  static List<String> _tokens(String text) => text
      .trim()
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .toList(growable: false);
}
