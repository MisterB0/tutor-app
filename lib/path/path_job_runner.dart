import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../ai/generation_coordinator.dart';
import '../data/local_learning_store.dart';
import '../data/power_status.dart';
import 'path_generator.dart';
import 'path_job_queue.dart';
import 'path_models.dart';
import 'path_progress.dart';
import 'path_settings.dart';

/// Prepares upcoming lessons one at a time.
///
/// The queue lives in the `path_jobs` table, so it survives a restart. Every
/// failure is silent: the lesson simply keeps its fixed content.
class PathJobRunner extends ChangeNotifier {
  PathJobRunner({
    required this.store,
    required this.curriculum,
    required this.coordinator,
    required this.modelId,
    required this.isForeground,
    required this.onContentSaved,
    this.readPower = PowerStatus.read,
  });

  final LocalLearningStore store;
  /// Replaced when the learner's goal changes the order of the units.
  PathCurriculum curriculum;
  final GenerationCoordinator coordinator;

  /// The installed model for lessons, or null when there is none to use.
  final String? Function() modelId;
  final bool Function() isForeground;
  final Future<void> Function() onContentSaved;
  final Future<PowerStatus?> Function() readPower;

  String? _openNodeId;
  String? _activeLessonId;
  Future<void> _planning = Future<void>.value();
  Future<void>? _running;
  bool _runAgain = false;
  bool _paused = false;
  bool _disposed = false;

  /// True while the model writes a lesson.
  bool get isPreparing => _activeLessonId != null;

  /// Last known job of each lesson, kept in step with the database.
  final Map<String, PathJob> _jobs = {};

  /// What the path shows for a lesson. [progress] is its stored row.
  PathPreparation preparationOf(PathNode node, PathLessonProgress? progress) {
    if (!node.isPersonalizable || (progress?.flagged ?? false)) {
      return PathPreparation.none;
    }
    if (progress?.hasAiContent ?? false) return PathPreparation.ready;
    if (_activeLessonId == node.id) return PathPreparation.writing;
    final job = _jobs[node.id];
    final waiting =
        job != null &&
        !job.isFinished &&
        job.attempts < PathJobQueue.maxAttempts &&
        modelId() != null &&
        !(progress?.isDone ?? false);
    return waiting ? PathPreparation.waiting : PathPreparation.none;
  }

  Future<void> _reloadJobs() async {
    final jobs = await store.getPathJobs();
    _jobs
      ..clear()
      ..addAll(jobs);
    _notify();
  }

  /// Puts jobs that a closed app left running back into the queue.
  Future<void> recover() => _plan(() async {
    final jobs = await store.getPathJobs();
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final job in PathJobQueue.recovered(jobs.values, now: now)) {
      await store.savePathJob(job);
    }
    await _reloadJobs();
  });

  /// Re-evaluates which lessons to prepare, then works on them. Called when a
  /// node is opened ([openNodeId]) or finished (null).
  Future<void> plan({String? openNodeId}) async {
    _openNodeId = openNodeId;
    if (openNodeId != null && _activeLessonId == openNodeId) {
      await coordinator.yieldToChat();
    }
    if (modelId() == null) return;
    await _plan(() async {
      final jobs = await store.getPathJobs();
      final wanted = {for (final node in await _wanted(jobs)) node.id};
      for (final job in jobs.values) {
        if (!wanted.contains(job.lessonId) &&
            job.state != 'done' &&
            job.lessonId != _activeLessonId) {
          await store.deletePathJob(job.lessonId);
        }
      }
      for (final id in wanted) {
        if (!jobs.containsKey(id)) await _save(id, 'queued', 0);
      }
      await _reloadJobs();
    });
    await run();
  }

  /// Works through the queue until it is empty or something else needs the
  /// phone. Safe to call at any time.
  Future<void> run() {
    final running = _running;
    if (running != null) {
      _runAgain = true;
      return running;
    }
    return _running = _runAll().whenComplete(() => _running = null);
  }

  /// Runs [action] while no job can read or write lesson data.
  Future<T> whilePaused<T>(Future<T> Function() action) async {
    _paused = true;
    try {
      await coordinator.yieldToChat();
      await _planning;
      await _running;
      final result = await action();
      await _reloadJobs();
      return result;
    } finally {
      _paused = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _plan(Future<void> Function() action) =>
      _planning = _planning.then((_) async {
        if (_paused || _disposed) return;
        try {
          await action();
        } catch (error) {
          debugPrint('[path] planning failed: $error');
        }
      });

  Future<List<PathNode>> _wanted(Map<String, PathJob> jobs) async {
    final progress = await store.getPathLessons();
    // A started lesson keeps its text, so it can be resumed where it stopped.
    final started = await store.getPathSessions();
    final snapshot = PathProgress.build(
      curriculum: curriculum,
      progress: progress,
      kanaProgress: await store.getKanaProgress(),
    );
    return PathJobQueue.lessonsToPrepare(
      curriculum: curriculum,
      progress: progress,
      jobs: jobs,
      currentNodeId: snapshot.current?.node.id,
      openNodeId: _openNodeId,
    ).where((node) => !started.containsKey(node.id)).toList();
  }

  Future<void> _runAll() async {
    // One try per lesson and run. A failed lesson waits for the next occasion
    // instead of using up its attempts, and the battery, in a row.
    final tried = <String>{};
    try {
      do {
        _runAgain = false;
        while (await _mayRun()) {
          final jobs = await store.getPathJobs();
          final next = (await _wanted(jobs))
              .where((n) => jobs.containsKey(n.id) && !tried.contains(n.id))
              .firstOrNull;
          if (next == null || !coordinator.canStart) break;
          if (!await _prepare(next, jobs[next.id]!.attempts)) break;
          tried.add(next.id);
        }
      } while (_runAgain);
    } catch (error) {
      debugPrint('[path] job queue stopped: $error');
    }
  }

  Future<bool> _mayRun() async =>
      !_paused &&
      !_disposed &&
      modelId() != null &&
      coordinator.canStart &&
      PathJobQueue.mayRun(
        foreground: isForeground(),
        power: await readPower(),
      );

  /// Returns false when the job was interrupted and went back to the queue.
  Future<bool> _prepare(PathNode node, int attempts) async {
    final model = modelId();
    if (model == null || _paused || node.id == _openNodeId) return false;
    _setActive(node.id);
    try {
      await _save(node.id, 'running', attempts);
      final settings = await store.getSettings(const [
        'path_interests',
        'path_notes',
        'learner_level',
      ]);
      final request = PathLessonRequest.compose(
        curriculum: curriculum,
        node: node,
        wordStats: await store.getPathWordStats(),
        now: DateTime.now(),
        interests: PathPreferences.fromSettings(settings).interests,
        level: settings['learner_level'] ?? '',
        notes: settings['path_notes'] ?? '',
      );
      final draft = await coordinator.runInBackground(
        modelId: model,
        systemPrompt: PathGenerator.systemPrompt,
        body: (ask) => PathGenerator.generate(request, ask),
      );
      final content = draft == null
          ? null
          : await coordinator.runInBackground(
              modelId: model,
              systemPrompt: PathGenerator.proofreadSystemPrompt,
              body: (ask) => PathGenerator.proofread(draft, ask),
            );
      if (content == null) {
        await _save(node.id, 'failed', attempts + 1);
      } else {
        await store.savePathContent(
          lessonId: node.id,
          contentJson: jsonEncode(content.toJson()),
          source: 'ai',
        );
        await _save(node.id, 'done', attempts + 1);
        await onContentSaved();
      }
      return true;
    } on GenerationInterrupted {
      await _save(node.id, 'queued', attempts);
      return false;
    } catch (error) {
      debugPrint('[path] could not prepare ${node.id}: $error');
      await _save(node.id, 'failed', attempts + 1);
      return true;
    } finally {
      _setActive(null);
    }
  }

  Future<void> _save(String id, String state, int attempts) async {
    final job = PathJob(
      lessonId: id,
      state: state,
      attempts: attempts,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await store.savePathJob(job);
    _jobs[id] = job;
    _notify();
  }

  void _setActive(String? id) {
    _activeLessonId = id;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
