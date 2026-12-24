import '../data/power_status.dart';
import 'path_models.dart';

/// Rules for preparing lessons in the background. Pure functions, so they can
/// be tested without a database or a model.
abstract final class PathJobQueue {
  /// How many lessons after the current one should be prepared.
  static const int lookahead = 2;
  static const int maxAttempts = 3;
  static const int minBatteryLevel = 20;

  /// Lessons that still need generated content, in path order.
  ///
  /// The path is seen from the open node, or from [currentNodeId] when no
  /// unfinished node is open. Unfinished jobs from that point on stay in the
  /// list, so moving ahead quickly does not throw away waiting work. The open
  /// lesson itself never changes under the learner.
  static List<PathNode> lessonsToPrepare({
    required PathCurriculum curriculum,
    required Map<String, PathLessonProgress> progress,
    required Map<String, PathJob> jobs,
    required String? currentNodeId,
    String? openNodeId,
  }) {
    final nodes = curriculum.nodes;
    bool isDone(String id) => progress[id]?.isDone ?? false;
    var anchor = openNodeId == null || isDone(openNodeId)
        ? -1
        : nodes.indexWhere((node) => node.id == openNodeId);
    if (anchor < 0) {
      anchor = nodes.indexWhere((node) => node.id == currentNodeId);
    }
    if (anchor < 0) return const [];

    final upcoming = nodes
        .skip(anchor + 1)
        .where((node) => node.isPersonalizable && !isDone(node.id))
        .take(lookahead)
        .map((node) => node.id)
        .toSet();
    return [
      for (final node in nodes.skip(anchor))
        if (node.isPersonalizable &&
            node.id != openNodeId &&
            !isDone(node.id) &&
            (upcoming.contains(node.id) || jobs.containsKey(node.id)) &&
            _needsContent(progress[node.id], jobs[node.id]))
          node,
    ];
  }

  static bool _needsContent(PathLessonProgress? progress, PathJob? job) {
    if (progress != null && (progress.hasAiContent || progress.flagged)) {
      return false;
    }
    return job == null || (!job.isFinished && job.attempts < maxAttempts);
  }

  /// Jobs to rewrite after an app start. A job that was running goes back into
  /// the queue. It counts as an attempt, so a job that takes the app down is
  /// not repeated forever.
  static List<PathJob> recovered(Iterable<PathJob> jobs, {required int now}) => [
    for (final job in jobs)
      if (job.state == 'running')
        PathJob(
          lessonId: job.lessonId,
          state: job.attempts + 1 >= maxAttempts ? 'failed' : 'queued',
          attempts: job.attempts + 1,
          updatedAt: now,
        ),
  ];

  /// Whether the phone is in a state for background work. An unknown battery
  /// state counts as no.
  static bool mayRun({required bool foreground, required PowerStatus? power}) =>
      foreground &&
      power != null &&
      (power.charging || power.level > minBatteryLevel);
}
