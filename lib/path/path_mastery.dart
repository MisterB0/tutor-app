import 'dart:math' as math;

import 'curriculum.dart';
import 'path_models.dart';

/// Recency-aware mastery scoring for path words.
///
/// Lifetime `wrong / seen` alone would keep a word "weak" forever after one
/// early mistake and would never notice that a word has become due again. The
/// score below combines recent accuracy, the current correct streak, the SM-2
/// interval and review count, and decays when a word has not been seen for a
/// while or is due for review.
abstract final class PathMastery {
  /// Mastery at or above this value counts a word as mastered (when not due).
  static const double masteredThreshold = 0.75;

  /// Mastery below this value counts a word as weak.
  static const double weakThreshold = 0.5;

  static const double _recentWindowDays = 14;
  static const double _decayHorizonDays = 60;
  static const double _recentMistakeHours = 48;

  static DateTime _fromMillis(int millis) =>
      DateTime.fromMillisecondsSinceEpoch(millis);
}

extension PathWordStatMastery on PathWordStat {
  /// Blends lifetime accuracy with the current correct streak so recent
  /// answers move the score faster than old mistakes.
  double get recentAccuracy {
    if (seen <= 0) return 0;
    final accuracy = ((seen - wrong) / seen).clamp(0.0, 1.0).toDouble();
    final streak = (correctStreak / 4).clamp(0.0, 1.0).toDouble();
    return (accuracy * 0.65 + streak * 0.35).clamp(0.0, 1.0).toDouble();
  }

  bool isDueAt(DateTime now) {
    if (seen <= 0) return false;
    final due = dueAt;
    if (due == null) return true;
    return due <= now.millisecondsSinceEpoch;
  }

  /// Mastery in the range 0..1 at [now].
  double masteryAt(DateTime now) {
    if (seen <= 0) return 0;
    final recent = recentAccuracy;
    final stability = (intervalDays / 14).clamp(0.0, 1.0).toDouble();
    final repsFactor = (reps / 4).clamp(0.0, 1.0).toDouble();
    var score = 0.50 * recent + 0.30 * stability + 0.20 * repsFactor;

    final seenAt = lastSeenAt;
    if (seenAt != null) {
      final ageDays =
          now.difference(PathMastery._fromMillis(seenAt)).inHours / 24.0;
      if (ageDays > PathMastery._recentWindowDays) {
        final decay =
            ((ageDays - PathMastery._recentWindowDays) /
                    PathMastery._decayHorizonDays)
                .clamp(0.0, 0.35)
                .toDouble();
        score *= 1 - decay;
      }
    }

    final wrongAt = lastWrongAt;
    if (wrongAt != null) {
      final hoursSinceWrong =
          now.difference(PathMastery._fromMillis(wrongAt)).inHours;
      if (hoursSinceWrong >= 0 &&
          hoursSinceWrong < PathMastery._recentMistakeHours) {
        score *= 0.75;
      }
    }

    if (isDueAt(now)) score = math.min(score, 0.6);
    return score.clamp(0.0, 1.0).toDouble();
  }

  bool isMasteredAt(DateTime now) =>
      seen > 0 && masteryAt(now) >= PathMastery.masteredThreshold && !isDueAt(now);

  bool isWeakAt(DateTime now) {
    if (seen <= 0) return false;
    return recentAccuracy < 0.6 || masteryAt(now) < PathMastery.weakThreshold;
  }

  bool needsReviewAt(DateTime now) =>
      seen > 0 && (isDueAt(now) || isWeakAt(now));

  /// Ordering score for adaptive review: due and weak words come first, with
  /// extra weight for errors and recent mistakes.
  double priorityAt(DateTime now) {
    if (seen <= 0) return 0;
    var score = 0.0;
    if (isDueAt(now)) score += 60;
    if (isWeakAt(now)) score += 40;
    score += errorRate * 20;
    score += (1 - masteryAt(now)) * 30;
    final wrongAt = lastWrongAt;
    if (wrongAt != null) {
      final hours = now.difference(PathMastery._fromMillis(wrongAt)).inHours;
      if (hours >= 0 && hours < PathMastery._recentMistakeHours) score += 15;
    }
    return score;
  }

  /// Mastery for one practised skill. Falls back to overall mastery when no
  /// per-skill answers have been recorded yet.
  double skillMasteryAt(PathSkill skill, DateTime now) {
    final stat = skills[skill];
    if (stat == null || stat.seen <= 0) return masteryAt(now);
    final accuracy = ((stat.seen - stat.wrong) / stat.seen)
        .clamp(0.0, 1.0)
        .toDouble();
    final streak = (stat.correctStreak / 4).clamp(0.0, 1.0).toDouble();
    return (accuracy * 0.65 + streak * 0.35).clamp(0.0, 1.0).toDouble();
  }

  double skillErrorRate(PathSkill skill) {
    final stat = skills[skill];
    if (stat == null || stat.seen <= 0) return errorRate;
    return stat.errorRate;
  }
}

/// Picks the next review words from due words, weak words and words from
/// recently completed lessons.
abstract final class PathReviewPlanner {
  static const int defaultQueueLimit = 12;
  static const Duration recentlyCompletedWindow = Duration(days: 7);

  static List<PathWord> adaptiveQueue({
    required PathCurriculum curriculum,
    required Map<String, PathWordStat> wordStats,
    Map<String, PathLessonProgress> progress = const {},
    List<PathLessonAttempt> attempts = const [],
    DateTime? now,
    int limit = defaultQueueLimit,
  }) {
    final reference = now ?? DateTime.now();
    final recentWordIds = _recentlyCompletedWordIds(
      curriculum,
      progress,
      attempts,
      reference,
    );
    final words = curriculum.allWords;
    final scored = <({PathWord word, double score, int index})>[];
    for (var index = 0; index < words.length; index++) {
      final word = words[index];
      final stat = wordStats[word.id];
      var score = 0.0;
      if (stat != null && stat.seen > 0) {
        if (stat.isDueAt(reference)) score += 100;
        if (stat.isWeakAt(reference)) score += 80;
        score += stat.priorityAt(reference);
        final seenAt = stat.lastSeenAt;
        if (seenAt != null &&
            reference.millisecondsSinceEpoch - seenAt <=
                recentlyCompletedWindow.inMilliseconds) {
          score += 12;
        }
      }
      if (recentWordIds.contains(word.id)) score += 45;
      if (score > 0) scored.add((word: word, score: score, index: index));
    }
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.index.compareTo(b.index);
    });
    return scored.take(limit).map((entry) => entry.word).toList(growable: false);
  }

  static List<PathWord> weakWords({
    required PathCurriculum curriculum,
    required Map<String, PathWordStat> wordStats,
    DateTime? now,
    int limit = 20,
  }) {
    final reference = now ?? DateTime.now();
    final scored = <({PathWord word, double score, int index})>[];
    final words = curriculum.allWords;
    for (var index = 0; index < words.length; index++) {
      final word = words[index];
      final stat = wordStats[word.id];
      if (stat == null || stat.seen <= 0 || !stat.isWeakAt(reference)) continue;
      scored.add((
        word: word,
        score: stat.priorityAt(reference) + stat.errorRate * 30,
        index: index,
      ));
    }
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.index.compareTo(b.index);
    });
    return scored.take(limit).map((entry) => entry.word).toList(growable: false);
  }

  static List<PathWord> dueWords({
    required PathCurriculum curriculum,
    required Map<String, PathWordStat> wordStats,
    DateTime? now,
    int limit = 20,
  }) {
    final reference = now ?? DateTime.now();
    final words = curriculum.allWords;
    final due = <({PathWord word, double score, int index})>[];
    for (var index = 0; index < words.length; index++) {
      final word = words[index];
      final stat = wordStats[word.id];
      if (stat == null || stat.seen <= 0 || !stat.isDueAt(reference)) continue;
      due.add((word: word, score: stat.priorityAt(reference), index: index));
    }
    due.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.index.compareTo(b.index);
    });
    return due.take(limit).map((entry) => entry.word).toList(growable: false);
  }

  static Set<String> _recentlyCompletedWordIds(
    PathCurriculum curriculum,
    Map<String, PathLessonProgress> progress,
    List<PathLessonAttempt> attempts,
    DateTime now,
  ) {
    final cutoff =
        now.millisecondsSinceEpoch - recentlyCompletedWindow.inMilliseconds;
    final upperBound = now.millisecondsSinceEpoch + Duration.millisecondsPerDay;
    final lessonIds = <String>{};
    for (final entry in progress.entries) {
      final completedAt = entry.value.completedAt;
      if (entry.value.isDone &&
          completedAt != null &&
          completedAt >= cutoff &&
          completedAt <= upperBound) {
        lessonIds.add(entry.key);
      }
    }
    for (final attempt in attempts) {
      if (attempt.completedAt >= cutoff && attempt.completedAt <= upperBound) {
        lessonIds.add(attempt.lessonId);
      }
    }
    final ids = <String>{};
    for (final lessonId in lessonIds) {
      final node = curriculum.nodeById(lessonId);
      if (node == null) continue;
      for (final word in curriculum.wordsFor(node)) {
        ids.add(word.id);
      }
    }
    return ids;
  }
}

/// Builds a temporary review node containing [words] and matching sentences
/// from the fixed curriculum. It is fed to the regular lesson player so
/// adaptive reviews use the same exercise UI as path lessons.
PathNode buildAdaptiveReviewNode({
  required PathCurriculum curriculum,
  required List<PathWord> words,
  required String title,
  String? id,
  int maxSentences = 4,
}) {
  final wordIds = words.map((word) => word.id).toSet();
  final writings = words
      .map((word) => word.writing.trim())
      .where((writing) => writing.isNotEmpty)
      .toList(growable: false);
  final seenSentences = <String>{};
  final sentences = <PathSentence>[];
  for (final node in curriculum.nodes) {
    final lesson = node.lesson;
    if (lesson == null || lesson.isReview) continue;
    for (final sentence in lesson.sentences) {
      final matches =
          sentence.wordIds.any(wordIds.contains) ||
          writings.any(sentence.ja.contains);
      if (matches && seenSentences.add(sentence.ja)) {
        sentences.add(sentence);
        if (sentences.length >= maxSentences) break;
      }
    }
    if (sentences.length >= maxSentences) break;
  }
  final nodeId = id ?? 'review_${words.map((word) => word.id).join('_')}';
  return PathNode(
    id: nodeId,
    unitId: 'review',
    kind: PathNodeKind.review,
    title: title,
    order: 9999,
    lesson: PathLesson(
      id: nodeId,
      unitId: 'review',
      title: title,
      words: List.unmodifiable(words),
      sentences: List.unmodifiable(sentences),
    ),
  );
}
