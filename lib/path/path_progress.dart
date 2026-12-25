import 'dart:math' as math;

import '../data/local_learning_store.dart';
import '../kana/kana_data.dart';
import '../kana/kana_session.dart';
import 'curriculum.dart';
import 'path_mastery.dart';
import 'path_models.dart';

enum PathNodeState { locked, current, done, needsReview }

class PathNodeSnapshot {
  const PathNodeSnapshot({
    required this.node,
    required this.index,
    required this.state,
    required this.stars,
    required this.kanaRatio,
    this.placementSkipped = false,
    this.needsReview = false,
    this.dueWords = 0,
    this.weakWords = 0,
    this.totalWords = 0,
    this.mastery = 0,
  });

  final PathNode node;
  final int index;
  final PathNodeState state;
  final int stars;
  final double kanaRatio;

  /// Done only because placement skipped this node (no stars earned).
  final bool placementSkipped;

  /// Done, but at least one of its words is due or weak again.
  final bool needsReview;
  final int dueWords;
  final int weakWords;
  final int totalWords;

  /// Average word mastery for lessons/reviews, kana ratio for kana rows.
  final double mastery;

  bool get isLocked => state == PathNodeState.locked;
  bool get isCurrent => state == PathNodeState.current;
  bool get isDone =>
      state == PathNodeState.done || state == PathNodeState.needsReview;
  bool get isNeedsReview => state == PathNodeState.needsReview;
  bool get isSkipped => placementSkipped;
}

class PathUnitSnapshot {
  const PathUnitSnapshot({
    required this.unit,
    required this.nodes,
    required this.completed,
    required this.total,
    this.mastery = 0,
    this.wordsMastered = 0,
    this.wordsDue = 0,
    this.wordsWeak = 0,
    this.totalWords = 0,
    this.needsReview = false,
  });

  final PathUnit unit;
  final List<PathNodeSnapshot> nodes;
  final int completed;
  final int total;

  /// Average word mastery in this unit (or kana ratio for kana-only units).
  final double mastery;
  final int wordsMastered;
  final int wordsDue;
  final int wordsWeak;
  final int totalWords;
  final bool needsReview;

  double get progress => total == 0 ? 0 : completed / total;
  bool get isComplete => total > 0 && completed >= total;
}

class PathInProgress {
  const PathInProgress({
    required this.node,
    required this.step,
    required this.total,
    this.updatedAt,
  });

  final PathNodeSnapshot node;
  final int step;
  final int total;
  final int? updatedAt;

  double get progress =>
      total <= 0 ? 0 : (step / total).clamp(0.0, 1.0).toDouble();
}

class PathSnapshot {
  const PathSnapshot({
    required this.units,
    required this.nodes,
    required this.completed,
    required this.total,
    this.lessons = const {},
    this.wordStats = const {},
    this.attempts = const [],
    this.reviewWords = const [],
    this.weakWords = const [],
    this.dueWords = const [],
    this.inProgress,
    this.wordsMastered = 0,
    this.wordsTracked = 0,
    this.wordsMasteredThisWeek = 0,
    this.averageAccuracy = 0,
    this.accuracyTrend = 0,
    this.studySeconds = 0,
  });

  final List<PathUnitSnapshot> units;
  final List<PathNodeSnapshot> nodes;
  final int completed;
  final int total;

  /// Stored rows by lesson id, including generated content.
  final Map<String, PathLessonProgress> lessons;
  final Map<String, PathWordStat> wordStats;
  final List<PathLessonAttempt> attempts;

  /// Adaptive review queue: due, weak and recently learned words.
  final List<PathWord> reviewWords;
  final List<PathWord> weakWords;
  final List<PathWord> dueWords;

  /// Lesson that has a saved session and can be resumed.
  final PathInProgress? inProgress;

  final int wordsMastered;
  final int wordsTracked;
  final int wordsMasteredThisWeek;

  /// Average first-attempt accuracy across recorded lesson attempts (0..1).
  final double averageAccuracy;

  /// `1` improving, `-1` declining, `0` steady / not enough history.
  final int accuracyTrend;
  final int studySeconds;

  int get dueWordCount => dueWords.length;
  int get weakWordCount => weakWords.length;
  int get reviewCount => reviewWords.length;
  int get accuracyPercent => (averageAccuracy * 100).round();

  PathNodeSnapshot? get current =>
      nodes.where((node) => node.isCurrent).firstOrNull;

  PathNodeSnapshot? get lastCompleted => nodes
      .where((node) => node.isDone)
      .fold<PathNodeSnapshot?>(
        null,
        (last, node) => last == null || node.index > last.index ? node : last,
      );

  bool get isComplete => total > 0 && completed >= total;

  double get progress => total == 0 ? 0 : completed / total;

  PathNodeSnapshot? snapshotFor(String id) =>
      nodes.where((node) => node.node.id == id).firstOrNull;

  PathUnitSnapshot? unitSnapshotFor(String id) =>
      units.where((unit) => unit.unit.id == id).firstOrNull;
}

abstract final class PathProgress {
  /// A row counts as mastered when at least this share of it has reached the
  /// Kana trainer's mastered state.
  static const double kanaMasteryThreshold = KanaSessionManager.unlockThreshold;

  /// Recognition, listening and writing all count towards a kana row. A mode
  /// with no stored progress yet is left out of the average, so learners who
  /// have only practised recognition are not held back by untouched modes.
  static const double kanaRecognizeWeight = 0.45;
  static const double kanaListeningWeight = 0.25;
  static const double kanaWriteWeight = 0.30;

  /// Stars are earned from first-attempt mistakes: none is 3, up to two is 2,
  /// more is 1.
  static int starsForMistakes(int firstTryMistakes) {
    if (firstTryMistakes <= 0) return 3;
    if (firstTryMistakes <= 2) return 2;
    return 1;
  }

  /// Every node up to the furthest finished one. Lessons added to the path
  /// later must not pull a learner back who is already past them.
  static List<String> nodesUpToLastDone(
    PathCurriculum curriculum,
    Map<String, PathLessonProgress> progress,
  ) {
    final ids = [for (final node in curriculum.nodes) node.id];
    final last = ids.lastIndexWhere((id) => progress[id]?.isDone ?? false);
    return ids.sublist(0, last + 1);
  }

  static PathSnapshot build({
    required PathCurriculum curriculum,
    required Map<String, PathLessonProgress> progress,
    Map<String, KanaProgress> kanaProgress = const {},
    Map<String, PathWordStat> wordStats = const {},
    List<PathLessonAttempt> attempts = const [],
    Map<String, Map<String, dynamic>> sessions = const {},
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final flatNodes = curriculum.nodes;
    final snapshots = <PathNodeSnapshot>[];
    var currentAssigned = false;
    var completed = 0;

    for (var index = 0; index < flatNodes.length; index++) {
      final node = flatNodes[index];
      final stored = progress[node.id];
      final ratio = node.isKana
          ? kanaRatioFor(node, kanaProgress, now: reference)
          : 0.0;
      final done =
          (stored?.isDone ?? false) ||
          (node.isKana && ratio >= kanaMasteryThreshold);
      final placementSkipped =
          done && (stored?.isDone ?? false) && (stored?.stars ?? 0) == 0;
      final stars = !done || placementSkipped
          ? 0
          : node.isKana
          ? (stored?.stars ?? 0) > 0
                ? stored!.stars
                : 3
          : (stored?.stars ?? 0);

      final nodeWords = curriculum.wordsFor(node);
      var dueWords = 0;
      var weakWords = 0;
      var masterySum = 0.0;
      for (final word in nodeWords) {
        final stat = wordStats[word.id];
        if (stat == null || stat.seen <= 0) continue;
        if (stat.isDueAt(reference)) dueWords++;
        if (stat.isWeakAt(reference)) weakWords++;
        masterySum += stat.masteryAt(reference);
      }
      final mastery = node.isKana
          ? ratio
          : nodeWords.isEmpty
          ? (done ? 1.0 : 0.0)
          : masterySum / nodeWords.length;

      var needsReview = false;
      if (done) {
        if (node.isKana) {
          needsReview = _kanaNeedsReview(node, kanaProgress, reference);
        } else {
          needsReview = nodeWords.any((word) {
            final stat = wordStats[word.id];
            return stat != null && stat.needsReviewAt(reference);
          });
        }
      }

      PathNodeState state;
      if (done) {
        state = needsReview
            ? PathNodeState.needsReview
            : PathNodeState.done;
        completed++;
      } else if (!currentAssigned) {
        state = PathNodeState.current;
        currentAssigned = true;
      } else {
        state = PathNodeState.locked;
      }

      snapshots.add(
        PathNodeSnapshot(
          node: node,
          index: index,
          state: state,
          stars: stars,
          kanaRatio: ratio,
          placementSkipped: placementSkipped,
          needsReview: needsReview,
          dueWords: dueWords,
          weakWords: weakWords,
          totalWords: nodeWords.length,
          mastery: mastery,
        ),
      );
    }

    final unitSnapshots = <PathUnitSnapshot>[];
    for (final unit in curriculum.units) {
      final unitNodes = snapshots
          .where((snapshot) => snapshot.node.unitId == unit.id)
          .toList(growable: false);
      final unitCompleted = unitNodes.where((node) => node.isDone).length;
      final unitWords = curriculum.wordsInUnit(unit);
      var wordsMastered = 0;
      var wordsDue = 0;
      var wordsWeak = 0;
      var masterySum = 0.0;
      for (final word in unitWords) {
        final stat = wordStats[word.id];
        if (stat == null || stat.seen <= 0) continue;
        masterySum += stat.masteryAt(reference);
        if (stat.isMasteredAt(reference)) wordsMastered++;
        if (stat.isDueAt(reference)) wordsDue++;
        if (stat.isWeakAt(reference)) wordsWeak++;
      }
      double unitMastery;
      if (unitWords.isNotEmpty) {
        unitMastery = masterySum / unitWords.length;
      } else {
        final kanaNodes = unitNodes
            .where((snapshot) => snapshot.node.isKana)
            .toList(growable: false);
        unitMastery = kanaNodes.isEmpty
            ? 0
            : kanaNodes
                      .map((snapshot) => snapshot.kanaRatio)
                      .reduce((a, b) => a + b) /
                  kanaNodes.length;
      }
      unitSnapshots.add(
        PathUnitSnapshot(
          unit: unit,
          nodes: unitNodes,
          completed: unitCompleted,
          total: unitNodes.length,
          mastery: unitMastery,
          wordsMastered: wordsMastered,
          wordsDue: wordsDue,
          wordsWeak: wordsWeak,
          totalWords: unitWords.length,
          needsReview: unitNodes.any((node) => node.needsReview),
        ),
      );
    }

    final sortedAttempts = [...attempts]
      ..sort((a, b) => a.completedAt.compareTo(b.completedAt));
    final studySeconds = sortedAttempts.fold<int>(
      0,
      (sum, attempt) => sum + attempt.durationSeconds,
    );
    final accuracyStats = _accuracyStats(sortedAttempts, wordStats);

    final allWords = curriculum.allWords;
    var wordsMastered = 0;
    var wordsTracked = 0;
    var wordsMasteredThisWeek = 0;
    for (final word in allWords) {
      final stat = wordStats[word.id];
      if (stat == null || stat.seen <= 0) continue;
      wordsTracked++;
      if (stat.isMasteredAt(reference)) {
        wordsMastered++;
        final seenAt = stat.lastSeenAt;
        if (seenAt != null &&
            reference.millisecondsSinceEpoch - seenAt <=
                PathReviewPlanner.recentlyCompletedWindow.inMilliseconds) {
          wordsMasteredThisWeek++;
        }
      }
    }

    final reviewWords = PathReviewPlanner.adaptiveQueue(
      curriculum: curriculum,
      wordStats: wordStats,
      progress: progress,
      attempts: sortedAttempts,
      now: reference,
    );
    final weakWords = PathReviewPlanner.weakWords(
      curriculum: curriculum,
      wordStats: wordStats,
      now: reference,
    );
    final dueWords = PathReviewPlanner.dueWords(
      curriculum: curriculum,
      wordStats: wordStats,
      now: reference,
    );

    PathInProgress? inProgress;
    var bestUpdated = -1;
    for (final entry in sessions.entries) {
      final node = snapshots
          .where((snapshot) => snapshot.node.id == entry.key)
          .firstOrNull;
      if (node == null || node.isDone) continue;
      final data = entry.value;
      final updatedAt = (data['updated_at'] as num?)?.toInt() ?? 0;
      final step =
          (data['step'] as num?)?.toInt() ??
          ((data['currentIndex'] as num?)?.toInt() ?? 0) + 1;
      final total = (data['total'] as num?)?.toInt() ?? 0;
      if (inProgress == null || updatedAt > bestUpdated) {
        bestUpdated = updatedAt;
        inProgress = PathInProgress(
          node: node,
          step: math.max(1, step),
          total: math.max(step, total),
          updatedAt: updatedAt,
        );
      }
    }

    return PathSnapshot(
      units: unitSnapshots,
      nodes: snapshots,
      completed: completed,
      total: flatNodes.length,
      lessons: Map.unmodifiable(progress),
      wordStats: Map.unmodifiable(wordStats),
      attempts: List.unmodifiable(sortedAttempts),
      reviewWords: reviewWords,
      weakWords: weakWords,
      dueWords: dueWords,
      inProgress: inProgress,
      wordsMastered: wordsMastered,
      wordsTracked: wordsTracked,
      wordsMasteredThisWeek: wordsMasteredThisWeek,
      averageAccuracy: accuracyStats.average,
      accuracyTrend: accuracyStats.trend,
      studySeconds: studySeconds,
    );
  }

  static ({double average, int trend}) _accuracyStats(
    List<PathLessonAttempt> attempts,
    Map<String, PathWordStat> wordStats,
  ) {
    if (attempts.isNotEmpty) {
      final average =
          attempts
              .map((attempt) => attempt.accuracy)
              .reduce((a, b) => a + b) /
          attempts.length;
      var trend = 0;
      if (attempts.length >= 4) {
        final recent = attempts.sublist(math.max(0, attempts.length - 3));
        final previousEnd = attempts.length - 3;
        final previous = attempts.sublist(
          math.max(0, previousEnd - 3),
          previousEnd,
        );
        if (previous.isNotEmpty) {
          final recentAverage =
              recent
                  .map((attempt) => attempt.accuracy)
                  .reduce((a, b) => a + b) /
              recent.length;
          final previousAverage =
              previous
                  .map((attempt) => attempt.accuracy)
                  .reduce((a, b) => a + b) /
              previous.length;
          final delta = recentAverage - previousAverage;
          if (delta > 0.03) {
            trend = 1;
          } else if (delta < -0.03) {
            trend = -1;
          }
        }
      }
      return (average: average, trend: trend);
    }
    var seen = 0;
    var wrong = 0;
    for (final stat in wordStats.values) {
      if (stat.seen <= 0) continue;
      seen += stat.seen;
      wrong += stat.wrong;
    }
    return (
      average: seen == 0 ? 0.0 : (seen - wrong) / seen,
      trend: 0,
    );
  }

  static bool _kanaNeedsReview(
    PathNode node,
    Map<String, KanaProgress> kanaProgress,
    DateTime now,
  ) {
    final rowId = node.kanaRowId;
    if (rowId == null || rowId.isEmpty) return false;
    final script = node.kanaScript == 'katakana'
        ? KanaScript.katakana
        : KanaScript.hiragana;
    for (final kana in KanaData.forRow(rowId, script)) {
      for (final mode in const [
        KanaModes.recognize,
        KanaModes.listening,
        KanaModes.write,
      ]) {
        final progress = kanaProgress['${kana.char}-$mode'];
        if (progress != null && progress.isMastered && progress.isDue(now)) {
          return true;
        }
      }
    }
    return false;
  }

  static double kanaProgressScore(KanaProgress? progress) {
    if (progress == null) return 0;
    if (progress.isMastered) return 1;
    if (progress.reps > 0 || progress.reviewedAt != null) return 0.45;
    return 0;
  }

  static double kanaRatioFor(
    PathNode node,
    Map<String, KanaProgress> kanaProgress, {
    DateTime? now,
  }) {
    final rowId = node.kanaRowId;
    if (rowId == null || rowId.isEmpty) return 0;
    final script = node.kanaScript == 'katakana'
        ? KanaScript.katakana
        : KanaScript.hiragana;
    final items = KanaData.forRow(rowId, script);
    if (items.isEmpty) return 0;
    var mastered = 0.0;
    for (final kana in items) {
      final modes = <(KanaProgress?, double)>[
        (kanaProgress['${kana.char}-${KanaModes.recognize}'], kanaRecognizeWeight),
        (kanaProgress['${kana.char}-${KanaModes.listening}'], kanaListeningWeight),
        (kanaProgress['${kana.char}-${KanaModes.write}'], kanaWriteWeight),
      ];
      var weightSum = 0.0;
      var scoreSum = 0.0;
      for (final (progress, weight) in modes) {
        if (progress == null) continue;
        weightSum += weight;
        scoreSum += weight * kanaProgressScore(progress);
      }
      if (weightSum > 0) mastered += scoreSum / weightSum;
    }
    return mastered / items.length;
  }

  /// Ids of every node in a unit before [startUnitId]. Placement marks these
  /// done without stars so the learner starts at the assessed place.
  static List<String> nodesBeforeUnit(
    PathCurriculum curriculum,
    String startUnitId,
  ) {
    final target = curriculum.unitById(startUnitId);
    if (target == null) return const [];
    return [
      for (final unit in curriculum.units)
        if (unit.order < target.order)
          for (final node in unit.nodes) node.id,
    ];
  }

  static String effectiveStartUnit(
    PathCurriculum curriculum,
    String? startUnitId,
  ) {
    if (startUnitId != null && curriculum.unitById(startUnitId) != null) {
      return startUnitId;
    }
    return curriculum.units.firstOrNull?.id ?? 'u1';
  }
}
