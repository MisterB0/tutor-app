import '../data/local_learning_store.dart';
import '../kana/kana_data.dart';
import '../kana/kana_session.dart';
import 'path_models.dart';

enum PathNodeState { locked, current, done }

class PathNodeSnapshot {
  const PathNodeSnapshot({
    required this.node,
    required this.index,
    required this.state,
    required this.stars,
    required this.kanaRatio,
  });

  final PathNode node;
  final int index;
  final PathNodeState state;
  final int stars;
  final double kanaRatio;

  bool get isLocked => state == PathNodeState.locked;
  bool get isCurrent => state == PathNodeState.current;
  bool get isDone => state == PathNodeState.done;
}

class PathUnitSnapshot {
  const PathUnitSnapshot({
    required this.unit,
    required this.nodes,
    required this.completed,
    required this.total,
  });

  final PathUnit unit;
  final List<PathNodeSnapshot> nodes;
  final int completed;
  final int total;

  double get progress => total == 0 ? 0 : completed / total;
  bool get isComplete => total > 0 && completed >= total;
}

class PathSnapshot {
  const PathSnapshot({
    required this.units,
    required this.nodes,
    required this.completed,
    required this.total,
  });

  final List<PathUnitSnapshot> units;
  final List<PathNodeSnapshot> nodes;
  final int completed;
  final int total;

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

  /// Stars are earned from first-attempt mistakes: none is 3, up to two is 2,
  /// more is 1.
  static int starsForMistakes(int firstTryMistakes) {
    if (firstTryMistakes <= 0) return 3;
    if (firstTryMistakes <= 2) return 2;
    return 1;
  }

  static PathSnapshot build({
    required PathCurriculum curriculum,
    required Map<String, PathLessonProgress> progress,
    Map<String, KanaProgress> kanaProgress = const {},
  }) {
    final flatNodes = curriculum.nodes;
    final snapshots = <PathNodeSnapshot>[];
    var currentAssigned = false;
    var completed = 0;

    for (var index = 0; index < flatNodes.length; index++) {
      final node = flatNodes[index];
      final stored = progress[node.id];
      final ratio = node.isKana ? kanaRatioFor(node, kanaProgress) : 0.0;
      final done =
          (stored?.isDone ?? false) ||
          (node.isKana && ratio >= kanaMasteryThreshold);
      PathNodeState state;
      if (done) {
        state = PathNodeState.done;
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
          stars: done
              ? node.isKana
                    ? (stored?.stars ?? 0) > 0
                          ? stored!.stars
                          : 3
                    : (stored?.stars ?? 0)
              : 0,
          kanaRatio: ratio,
        ),
      );
    }

    final unitSnapshots = <PathUnitSnapshot>[];
    for (final unit in curriculum.units) {
      final unitNodes = snapshots
          .where((snapshot) => snapshot.node.unitId == unit.id)
          .toList(growable: false);
      final unitCompleted = unitNodes.where((node) => node.isDone).length;
      unitSnapshots.add(
        PathUnitSnapshot(
          unit: unit,
          nodes: unitNodes,
          completed: unitCompleted,
          total: unitNodes.length,
        ),
      );
    }

    return PathSnapshot(
      units: unitSnapshots,
      nodes: snapshots,
      completed: completed,
      total: flatNodes.length,
    );
  }

  static double kanaRatioFor(
    PathNode node,
    Map<String, KanaProgress> kanaProgress,
  ) {
    final rowId = node.kanaRowId;
    if (rowId == null || rowId.isEmpty) return 0;
    final script = node.kanaScript == 'katakana'
        ? KanaScript.katakana
        : KanaScript.hiragana;
    final items = KanaData.forRow(rowId, script);
    if (items.isEmpty) return 0;
    var mastered = 0;
    for (final kana in items) {
      final progress = kanaProgress['${kana.char}-${KanaModes.recognize}'];
      if (progress?.isMastered ?? false) mastered++;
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
