import '../kana/kana_data.dart';
import 'path_models.dart';

/// Self-assessment on the placement screen. The values are stored in
/// `learner_level` so the chat tutor can pick them up too.
enum PlacementLevel {
  beginner('beginner'),
  kana('kana'),
  basics('basics'),
  advanced('advanced');

  const PlacementLevel(this.storageValue);

  final String storageValue;

  static PlacementLevel fromStorage(String? value) {
    for (final level in PlacementLevel.values) {
      if (level.storageValue == value) return level;
    }
    return PlacementLevel.beginner;
  }
}

class PlacementQuestion {
  const PlacementQuestion({
    required this.prompt,
    required this.options,
    required this.answerIndex,
    this.hint,
  });

  final String prompt;
  final String? hint;
  final List<String> options;
  final int answerIndex;

  String get answer => options[answerIndex];
}

/// Result of the placement flow. Kept free of UI text so every label can be
/// translated at the call site.
class PlacementResult {
  const PlacementResult({
    required this.startUnit,
    required this.level,
    required this.interests,
    required this.correct,
    required this.total,
    this.goal = '',
    this.notes = '',
    this.said = '',
    this.order = const [],
  });

  final PathUnit startUnit;
  final PlacementLevel level;
  final List<String> interests;
  final int correct;
  final int total;

  /// Why the learner wants to learn, if they said so.
  final String goal;

  /// What the learner wrote in the start chat, word for word. A small model
  /// forgets wishes in its summary; here they are not lost.
  final String said;

  /// All that is known about why they learn. This is what orders the path.
  String get wish =>
      [goal, said].where((part) => part.isNotEmpty).join('; ');

  /// Short English notes on the learner's difficulties. The lesson generator
  /// gets them together with the interests.
  final String notes;

  /// The units the model picked to come first, if it was asked.
  final List<String> order;

  bool get usedTest => total > 0;

  PlacementResult withOrder(List<String> order) => PlacementResult(
    startUnit: startUnit,
    level: level,
    interests: interests,
    correct: correct,
    total: total,
    goal: goal,
    notes: notes,
    said: said,
    order: order,
  );
}

abstract final class Placement {
  static const List<String> interestIds = [
    'travel',
    'anime',
    'food',
    'work',
    'games',
  ];

  /// Interest ids mapped to their English UI key. Preferences store the ids so
  /// they survive a language switch.
  static const Map<String, String> interestKeys = {
    'travel': 'Travel',
    'anime': 'Anime & manga',
    'food': 'Food',
    'work': 'Work',
    'games': 'Games',
  };

  /// Units of the courses without kana that the test and the interview ask
  /// about. The topics after them do not count towards the level.
  static const int testedUnits = 12;

  /// Only the Japanese course has kana units. The others are word lessons from
  /// the first unit on, so they start at other units.
  static bool hasKana(PathCurriculum curriculum) =>
      curriculum.units.any((unit) => unit.nodes.any((node) => node.isKana));

  static int selfOrder(PlacementLevel level, bool kana) => switch (level) {
    PlacementLevel.beginner => 1,
    PlacementLevel.kana => 2,
    PlacementLevel.basics => kana ? 5 : 4,
    PlacementLevel.advanced => kana ? 7 : 8,
  };

  static int _scoreOrder(int correct, int total, bool kana) {
    if (total <= 0) return 1;
    final ratio = correct / total;
    if (ratio < 0.4) return 1;
    if (ratio < 0.6) return kana ? 2 : 3;
    if (ratio < 0.8) return 5;
    return kana ? 7 : 8;
  }

  /// The test, when taken, decides the starting unit. Self-assessment is the
  /// fallback when the learner skips it.
  static PlacementResult result({
    required PathCurriculum curriculum,
    required PlacementLevel selfLevel,
    required List<String> interests,
    required int correct,
    required int total,
    String notes = '',
  }) {
    final kana = hasKana(curriculum);
    final order = total <= 0
        ? selfOrder(selfLevel, kana)
        : _scoreOrder(correct, total, kana);
    var unit = curriculum.units.first;
    for (final candidate in curriculum.units) {
      if (candidate.order <= order) unit = candidate;
    }
    return PlacementResult(
      startUnit: unit,
      level: levelForOrder(order, kana: kana),
      interests: List.unmodifiable(interests),
      correct: correct,
      total: total,
      notes: notes,
    );
  }

  static PlacementLevel levelForOrder(int order, {bool kana = true}) =>
      switch (order) {
        >= 7 => PlacementLevel.advanced,
        >= 5 => PlacementLevel.basics,
        >= 3 when !kana => PlacementLevel.basics,
        >= 2 when kana => PlacementLevel.kana,
        _ => PlacementLevel.beginner,
      };

  /// Ten code-built questions: kana recognition, vocabulary and particles.
  /// Nothing here is generated by a model.
  static List<PlacementQuestion> questions(PathCurriculum curriculum) {
    if (!hasKana(curriculum)) return _wordQuestions(curriculum);
    final questions = <PlacementQuestion>[];

    const kanaRowIds = ['a', 'ka', 'sa'];
    for (final rowId in kanaRowIds) {
      final kana = KanaData.forRow(rowId, KanaScript.hiragana);
      for (final item in kana.take(1)) {
        final options = _window(
          kana.map((candidate) => candidate.romaji).toList(growable: false),
          kana.indexOf(item),
        );
        questions.add(
          PlacementQuestion(
            prompt: item.char,
            options: options,
            answerIndex: options.indexOf(item.romaji),
          ),
        );
      }
    }

    final vocabWords = <PathWord>[];
    for (final lessonId in ['u2_l1', 'u2_l2', 'u3_l1']) {
      final lesson = curriculum.lessonById(lessonId);
      if (lesson != null && lesson.words.isNotEmpty) {
        vocabWords.add(lesson.words.first);
      }
    }
    final meaningPool = [
      for (final lessonId in ['u2_l1', 'u2_l2', 'u3_l1'])
        for (final word in curriculum.lessonById(lessonId)?.words ?? const <PathWord>[])
          word.meaning,
    ];
    for (var index = 0; index < vocabWords.length; index++) {
      final word = vocabWords[index];
      final options = _rotateUnique(meaningPool, index * 2, word.meaning);
      if (options == null) continue;
      questions.add(
        PlacementQuestion(
          prompt: word.writing,
          hint: word.reading == word.writing ? null : word.reading,
          options: options,
          answerIndex: options.indexOf(word.meaning),
        ),
      );
    }

    const particles = [
      ('わたし＿がくせいです。', 'は'),
      ('ごはん＿たべます。', 'を'),
      ('がっこう＿いきます。', 'に'),
    ];
    for (final particle in particles.take(2)) {
      final options = _rotateUnique(
        ['は', 'を', 'に', 'で'],
        particle.$2.codeUnitAt(0),
        particle.$2,
      );
      if (options == null) continue;
      questions.add(
        PlacementQuestion(
          prompt: particle.$1,
          options: options,
          answerIndex: options.indexOf(particle.$2),
        ),
      );
    }
    return questions;
  }

  /// For courses without kana: one word from two of every three units, so
  /// the questions get harder along the course.
  static List<PlacementQuestion> _wordQuestions(PathCurriculum curriculum) {
    final words = [
      for (final (index, unit) in curriculum.units.take(testedUnits).indexed)
        if (index % 3 != 0)
          ?unit.nodes
              .where((node) => node.isLesson)
              .firstOrNull
              ?.lesson
              ?.words
              .firstOrNull,
    ];
    final meanings = [for (final word in words) word.meaning];
    return [
      for (final (index, word) in words.indexed)
        if (_rotateUnique(meanings, index * 2, word.meaning) case final options?)
          PlacementQuestion(
            prompt: word.writing,
            hint: word.reading == word.writing ? null : word.reading,
            options: options,
            answerIndex: options.indexOf(word.meaning),
          ),
    ];
  }

  static List<String> _window(List<String> values, int centre) {
    final options = <String>[];
    for (var offset = 0; offset < 4; offset++) {
      final value = values[(centre + offset) % values.length];
      if (!options.contains(value)) options.add(value);
    }
    return options;
  }

  /// Four options starting at [start], containing [answer] exactly once.
  static List<String>? _rotateUnique(
    List<String> pool,
    int start,
    String answer,
  ) {
    final unique = <String>[];
    for (var index = 0; index < pool.length; index++) {
      final value = pool[(start + index) % pool.length];
      if (value == answer || unique.contains(value)) continue;
      unique.add(value);
    }
    if (unique.length < 3) return null;
    final options = unique.take(3).toList()..insert(start % 4, answer);
    return options;
  }
}
