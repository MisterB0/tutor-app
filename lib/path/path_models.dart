/// Data model for the Story path: units, nodes, lessons, words, sentences and
/// the learner's stored progress.
///
/// The model is deliberately plain Dart so it can be built, validated and
/// tested without Flutter, a database or a model.
library;

import 'dart:convert';

enum PathNodeKind { kana, lesson, review }

class PathWord {
  const PathWord({
    required this.id,
    required this.writing,
    required this.reading,
    required this.meaning,
  });

  /// Stable identifier used by sentences, AI output and word statistics.
  final String id;
  final String writing;
  final String reading;
  final String meaning;

  factory PathWord.fromJson(Map<String, dynamic> json) => PathWord(
    id: '${json['id'] ?? ''}'.trim(),
    writing: '${json['writing'] ?? ''}'.trim(),
    reading: '${json['reading'] ?? ''}'.trim(),
    meaning: '${json['meaning'] ?? ''}'.trim(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'writing': writing,
    'reading': reading,
    'meaning': meaning,
  };
}

class PathGrammarPoint {
  const PathGrammarPoint({required this.title, required this.explanation});

  final String title;
  final String explanation;

  factory PathGrammarPoint.fromJson(Map<String, dynamic> json) =>
      PathGrammarPoint(
        title: '${json['title'] ?? ''}'.trim(),
        explanation: '${json['explanation'] ?? ''}'.trim(),
      );

  Map<String, dynamic> toJson() => {
    'title': title,
    'explanation': explanation,
  };
}

class PathSentence {
  const PathSentence({
    required this.ja,
    required this.reading,
    required this.en,
    this.wordIds = const [],
  });

  final String ja;
  final String reading;
  final String en;

  /// Words from this lesson that the sentence practises.
  final List<String> wordIds;

  factory PathSentence.fromJson(Map<String, dynamic> json) => PathSentence(
    ja: '${json['ja'] ?? ''}'.trim(),
    reading: '${json['reading'] ?? ''}'.trim(),
    en: '${json['en'] ?? ''}'.trim(),
    wordIds: (json['word_ids'] as List<dynamic>? ?? const [])
        .map((value) => '$value'.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false),
  );

  Map<String, dynamic> toJson() => {
    'ja': ja,
    'reading': reading,
    'en': en,
    'word_ids': wordIds,
  };

  bool get isValid =>
      ja.trim().isNotEmpty &&
      reading.trim().isNotEmpty &&
      en.trim().isNotEmpty;
}

class PathDialogueLine {
  const PathDialogueLine({
    required this.speaker,
    required this.ja,
    required this.reading,
    required this.en,
  });

  final String speaker;
  final String ja;
  final String reading;
  final String en;

  factory PathDialogueLine.fromJson(Map<String, dynamic> json) =>
      PathDialogueLine(
        speaker: '${json['speaker'] ?? ''}'.trim(),
        ja: '${json['ja'] ?? ''}'.trim(),
        reading: '${json['reading'] ?? ''}'.trim(),
        en: '${json['en'] ?? ''}'.trim(),
      );

  Map<String, dynamic> toJson() => {
    'speaker': speaker,
    'ja': ja,
    'reading': reading,
    'en': en,
  };

  bool get isValid =>
      ja.trim().isNotEmpty &&
      reading.trim().isNotEmpty &&
      en.trim().isNotEmpty;
}

/// Effective lesson text: fixed content by default, replaced by checked AI
/// sentences when the path generator produced them.
class PathLessonContent {
  const PathLessonContent({required this.sentences, required this.dialogue});

  final List<PathSentence> sentences;
  final List<PathDialogueLine> dialogue;

  factory PathLessonContent.fromJson(Map<String, dynamic> json) =>
      PathLessonContent(
        sentences: (json['sentences'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PathSentence.fromJson)
            .where((sentence) => sentence.isValid)
            .toList(growable: false),
        dialogue: (json['dialogue'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PathDialogueLine.fromJson)
            .where((line) => line.isValid)
            .toList(growable: false),
      );

  Map<String, dynamic> toJson() => {
    'sentences': sentences.map((sentence) => sentence.toJson()).toList(),
    'dialogue': dialogue.map((line) => line.toJson()).toList(),
  };
}

/// A hand-written grammar question: fill the gap `＿` of [prompt], or with no
/// prompt pick the sentence that is right.
class PathDrill {
  const PathDrill({
    required this.prompt,
    required this.options,
    required this.en,
  });

  final String prompt;

  /// The right one comes first.
  final List<String> options;
  final String en;

  factory PathDrill.fromJson(Map<String, dynamic> json) => PathDrill(
    prompt: '${json['prompt'] ?? ''}',
    options: [for (final option in json['options'] as List) '$option'],
    en: '${json['en'] ?? ''}',
  );
}

class PathLesson {
  const PathLesson({
    required this.id,
    required this.unitId,
    required this.title,
    this.words = const [],
    this.grammar = const [],
    this.sentences = const [],
    this.dialogue = const [],
    this.drills = const [],
    this.reviewOf = const [],
  });

  final String id;
  final String unitId;
  final String title;
  final List<PathWord> words;
  final List<PathGrammarPoint> grammar;
  final List<PathSentence> sentences;
  final List<PathDialogueLine> dialogue;
  final List<PathDrill> drills;

  /// For review nodes: ids of the lessons whose words and sentences are
  /// rehearsed. Review nodes have no words or sentences of their own.
  final List<String> reviewOf;

  bool get isReview => reviewOf.isNotEmpty;

  factory PathLesson.fromJson(Map<String, dynamic> json) => PathLesson(
    id: '${json['id'] ?? ''}'.trim(),
    unitId: '${json['unit_id'] ?? ''}'.trim(),
    title: '${json['title'] ?? ''}'.trim(),
    words: (json['words'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PathWord.fromJson)
        .toList(growable: false),
    grammar: (json['grammar'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PathGrammarPoint.fromJson)
        .toList(growable: false),
    sentences: (json['sentences'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PathSentence.fromJson)
        .toList(growable: false),
    dialogue: (json['dialogue'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PathDialogueLine.fromJson)
        .toList(growable: false),
    drills: (json['drills'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PathDrill.fromJson)
        .toList(growable: false),
    reviewOf: (json['review_of'] as List<dynamic>? ?? const [])
        .map((value) => '$value'.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false),
  );
}

class PathNode {
  const PathNode({
    required this.id,
    required this.unitId,
    required this.kind,
    required this.title,
    required this.order,
    this.lesson,
    this.kanaRowId,
    this.kanaScript,
  });

  final String id;
  final String unitId;
  final PathNodeKind kind;
  final String title;
  final int order;
  final PathLesson? lesson;

  /// Kana nodes open the existing Kana trainer at this row and script.
  final String? kanaRowId;
  final String? kanaScript;

  bool get isKana => kind == PathNodeKind.kana;

  /// Practises several kana rows at once; [kanaRowId] lists them with commas.
  bool get isKanaReview => isKana && (kanaRowId?.contains(',') ?? false);
  bool get isLesson => kind == PathNodeKind.lesson;
  bool get isReview => kind == PathNodeKind.review;
  bool get isPersonalizable => kind == PathNodeKind.lesson;

  String get iconLabel => switch (kind) {
    PathNodeKind.kana => 'あ',
    PathNodeKind.review => '↺',
    PathNodeKind.lesson => '本',
  };
}

class PathUnit {
  const PathUnit({
    required this.id,
    required this.order,
    required this.title,
    required this.subtitle,
    required this.nodes,
  });

  final String id;
  final int order;
  final String title;
  final String subtitle;
  final List<PathNode> nodes;
}

class PathCurriculum {
  const PathCurriculum({required this.units, this.language = 'de'});

  final List<PathUnit> units;

  /// Language of titles, meanings and translations: `de` or `en`.
  final String language;

  List<PathNode> get nodes => [
    for (final unit in units) ...unit.nodes,
  ];

  PathUnit? unitById(String id) =>
      units.where((unit) => unit.id == id).firstOrNull;

  PathNode? nodeById(String id) =>
      nodes.where((node) => node.id == id).firstOrNull;

  PathLesson? lessonById(String id) => nodeById(id)?.lesson;

  /// Every unique word in the curriculum, in teaching order.
  List<PathWord> get allWords {
    final seen = <String>{};
    final words = <PathWord>[];
    for (final node in nodes) {
      final lesson = node.lesson;
      if (lesson == null) continue;
      final nodeWords = <PathWord>[];
      if (lesson.isReview) {
        for (final id in lesson.reviewOf) {
          final source = lessonById(id);
          if (source != null) nodeWords.addAll(source.words);
        }
      } else {
        nodeWords.addAll(lesson.words);
      }
      for (final word in nodeWords) {
        if (seen.add(word.id)) words.add(word);
      }
    }
    return words;
  }

  /// Looks up a curriculum word by its stable id.
  PathWord? wordById(String id) {
    for (final word in allWords) {
      if (word.id == id) return word;
    }
    return null;
  }

  /// Words learned in the lessons before [node], used for distractors.
  List<PathWord> wordsBefore(PathNode node) {
    final result = <PathWord>[];
    for (final unit in units) {
      for (final candidate in unit.nodes) {
        if (identical(candidate, node)) return result;
        final words = candidate.lesson?.words ?? const <PathWord>[];
        for (final word in words) {
          if (!result.any((existing) => existing.id == word.id)) {
            result.add(word);
          }
        }
      }
    }
    return result;
  }
}

class PathLessonProgress {
  const PathLessonProgress({
    required this.lessonId,
    this.status = 'ready',
    this.stars = 0,
    this.contentJson,
    this.contentSource = 'static',
    this.generatedAt,
    this.flagged = false,
    this.completedAt,
  });

  final String lessonId;

  /// `locked`, `ready` or `done`.
  final String status;
  final int stars;
  final String? contentJson;
  final String contentSource;
  final int? generatedAt;
  final bool flagged;
  final int? completedAt;

  bool get isDone => status == 'done';
  bool get hasAiContent => contentSource == 'ai' && contentJson != null;

  PathLessonProgress copyWith({
    String? status,
    int? stars,
    String? contentJson,
    String? contentSource,
    int? generatedAt,
    bool? flagged,
    int? completedAt,
  }) => PathLessonProgress(
    lessonId: lessonId,
    status: status ?? this.status,
    stars: stars ?? this.stars,
    contentJson: contentJson ?? this.contentJson,
    contentSource: contentSource ?? this.contentSource,
    generatedAt: generatedAt ?? this.generatedAt,
    flagged: flagged ?? this.flagged,
    completedAt: completedAt ?? this.completedAt,
  );

  PathLessonContent? get aiContent {
    final raw = contentJson;
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return PathLessonContent.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}

/// The skill a path exercise practises. Used to adapt exercise selection and to
/// keep separate mastery scores for recognition, listening and production.
enum PathSkill {
  recognition('recognition'),
  listening('listening'),
  production('production');

  const PathSkill(this.wire);

  /// Stable key used in the stored skill statistics JSON.
  final String wire;

  static PathSkill fromWire(String? value) {
    for (final skill in values) {
      if (skill.wire == value) return skill;
    }
    return recognition;
  }
}

/// Per-skill answer history for one path word.
class PathSkillStat {
  const PathSkillStat({
    this.seen = 0,
    this.wrong = 0,
    this.correctStreak = 0,
    this.lastSeenAt,
    this.lastWrongAt,
  });

  final int seen;
  final int wrong;
  final int correctStreak;
  final int? lastSeenAt;
  final int? lastWrongAt;

  double get errorRate => seen == 0 ? 0 : wrong / seen;

  factory PathSkillStat.fromJson(Map<String, dynamic> json) => PathSkillStat(
    seen: (json['seen'] as num?)?.toInt() ?? 0,
    wrong: (json['wrong'] as num?)?.toInt() ?? 0,
    correctStreak: (json['correct_streak'] as num?)?.toInt() ?? 0,
    lastSeenAt: (json['last_seen_at'] as num?)?.toInt(),
    lastWrongAt: (json['last_wrong_at'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'seen': seen,
    'wrong': wrong,
    'correct_streak': correctStreak,
    'last_seen_at': lastSeenAt,
    'last_wrong_at': lastWrongAt,
  };
}

class PathWordStat {
  const PathWordStat({
    required this.wordId,
    this.seen = 0,
    this.wrong = 0,
    this.lastWrongAt,
    this.correctStreak = 0,
    this.lastSeenAt,
    this.dueAt,
    this.intervalDays = 0,
    this.ease = 2.5,
    this.reps = 0,
    this.lapses = 0,
    this.skills = const {},
  });

  final String wordId;
  final int seen;
  final int wrong;
  final int? lastWrongAt;

  /// Consecutive correct answers since the last mistake.
  final int correctStreak;

  /// Last time the word was answered, in milliseconds since epoch.
  final int? lastSeenAt;

  /// Next scheduled review, in milliseconds since epoch.
  final int? dueAt;

  /// SM-2 scheduling fields shared with the flashcard and kana schedulers.
  final double intervalDays;
  final double ease;
  final int reps;
  final int lapses;

  /// Answer history split by practised skill.
  final Map<PathSkill, PathSkillStat> skills;

  double get errorRate => seen == 0 ? 0 : wrong / seen;

  PathSkillStat? skillStat(PathSkill skill) => skills[skill];
}

/// One completed path lesson attempt, used for accuracy trends and study time.
class PathLessonAttempt {
  const PathLessonAttempt({
    this.id,
    required this.lessonId,
    required this.stars,
    required this.accuracy,
    required this.mistakes,
    required this.totalExercises,
    required this.durationSeconds,
    required this.completedAt,
  });

  final int? id;
  final String lessonId;
  final int stars;

  /// Share of graded exercises answered correctly on the first attempt (0..1).
  final double accuracy;
  final int mistakes;
  final int totalExercises;
  final int durationSeconds;

  /// Completion time, in milliseconds since epoch.
  final int completedAt;
}

/// How far the personal text of an upcoming lesson is.
enum PathPreparation {
  /// Nothing planned; the lesson uses its fixed text.
  none,

  /// In the queue.
  waiting,

  /// Being written right now.
  writing,

  /// Written and checked.
  ready,
}

class PathJob {
  const PathJob({
    required this.lessonId,
    required this.state,
    required this.attempts,
    required this.updatedAt,
  });

  final String lessonId;

  /// `queued`, `running`, `done` or `failed`.
  final String state;
  final int attempts;
  final int updatedAt;

  bool get isFinished => state == 'done';
  bool get canRetry => state != 'done' && attempts < 3;
}
