import 'dart:math' as math;

import 'path_models.dart';

/// One step of a path lesson. Exercises are built by [LessonBuilder] from the
/// fixed content only, so a lesson works without a model or a network.
enum PathExerciseKind { wordCards, match, choice, listen, sentence, cloze, dialogue }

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
}

class PathWordCardsExercise extends PathExercise {
  const PathWordCardsExercise({
    required super.id,
    required this.words,
  }) : super(kind: PathExerciseKind.wordCards, wordIds: const [], graded: false);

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
  }) : super(kind: PathExerciseKind.cloze);

  final PathSentence sentence;

  /// The sentence with the removed word replaced by a visible blank.
  final String display;
  final List<String> options;
  final int answerIndex;

  String get answer => options[answerIndex];
}

class PathDialogueExercise extends PathExercise {
  const PathDialogueExercise({required super.id, required this.lines})
    : super(kind: PathExerciseKind.dialogue, wordIds: const [], graded: false);

  final List<PathDialogueLine> lines;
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
  }) {
    final random = math.Random(node.id.hashCode);
    final exercises = <PathExercise>[];
    if (words.isEmpty && sentences.isEmpty && dialogue.isEmpty) {
      return exercises;
    }

    if (words.isNotEmpty) {
      exercises.add(
        PathWordCardsExercise(
          id: '${node.id}_cards',
          words: words.take(maxCards).toList(growable: false),
        ),
      );
    }

    final matchRounds = _matchRounds(node, words);
    if (matchRounds.isNotEmpty) exercises.add(matchRounds.first);

    exercises.addAll(_choices(node, words, knownWords, random));

    if (matchRounds.length > 1) exercises.addAll(matchRounds.skip(1));

    exercises.addAll(_sentenceExercises(node, sentences, random));
    if (listeningAvailable) {
      exercises.addAll(_listeningExercises(node, words, knownWords, random));
    }
    exercises.addAll(_clozeExercises(node, sentences, words, knownWords, random));

    if (dialogue.isNotEmpty) {
      exercises.add(
        PathDialogueExercise(id: '${node.id}_dialogue', lines: dialogue),
      );
    }
    return exercises;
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
  ) {
    final exercises = <PathExercise>[];
    final pool = _pool(words, knownWords);
    for (var index = 0; index < words.length; index++) {
      final word = words[index];
      final toJapanese = index.isOdd && words.length > 2;
      final answer = toJapanese ? word.writing : word.meaning;
      final options = _distractors(
        answer: answer,
        candidates: [
          for (final candidate in pool)
            toJapanese ? candidate.writing : candidate.meaning,
        ],
        random: random,
      );
      if (options == null) continue;
      final all = [...options, answer]..shuffle(random);
      exercises.add(
        PathChoiceExercise(
          id: '${node.id}_choice_$index',
          prompt: toJapanese ? word.meaning : word.writing,
          promptReading: toJapanese ? null : word.reading,
          japanesePrompt: !toJapanese,
          options: List.unmodifiable(all),
          answerIndex: all.indexOf(answer),
          wordIds: [word.id],
        ),
      );
    }
    return exercises;
  }

  static List<PathExercise> _listeningExercises(
    PathNode node,
    List<PathWord> words,
    List<PathWord> knownWords,
    math.Random random,
  ) {
    final pool = _pool(words, knownWords);
    final exercises = <PathExercise>[];
    final selected = words.where((word) => word.writing.trim().isNotEmpty);
    var count = 0;
    for (final word in selected) {
      if (count >= 3) break;
      final options = _distractors(
        answer: word.writing,
        candidates: [for (final candidate in pool) candidate.writing],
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
    math.Random random,
  ) {
    final exercises = <PathExercise>[];
    final pool = _pool(words, knownWords);
    var index = 0;
    for (final sentence in sentences) {
      if (index >= 2) break;
      String? target;
      for (final word in words) {
        if (word.writing.isEmpty) continue;
        if (sentence.ja.contains(word.writing)) {
          target = word.writing;
          break;
        }
      }
      if (target == null) continue;
      final options = _distractors(
        answer: target,
        candidates: [
          for (final candidate in pool) candidate.writing,
        ],
        random: random,
      );
      if (options == null) continue;
      final all = [...options, target]..shuffle(random);
      exercises.add(
        PathClozeExercise(
          id: '${node.id}_cloze_$index',
          sentence: sentence,
          display: sentence.ja.replaceFirst(target, '＿＿'),
          options: List.unmodifiable(all),
          answerIndex: all.indexOf(target),
          wordIds: sentence.wordIds,
        ),
      );
      index++;
    }
    return exercises;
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
    required math.Random random,
  }) {
    final answerTrimmed = answer.trim();
    final unique = <String>{};
    for (final candidate in candidates) {
      final value = candidate.trim();
      if (value.isEmpty || value == answerTrimmed) continue;
      if (value.contains(answerTrimmed) ||
          answerTrimmed.contains(value)) {
        continue;
      }
      unique.add(value);
    }
    final pool = [...unique]..shuffle(random);
    if (pool.length < 3) return null;
    return pool.take(3).toList(growable: false);
  }

  static List<String> _tokens(String text) => text
      .trim()
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .toList(growable: false);
}
