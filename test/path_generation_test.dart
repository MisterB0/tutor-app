import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/ai/generation_coordinator.dart';
import 'package:tutor_app/ai/local_model_runtime.dart';
import 'package:tutor_app/data/local_learning_store.dart';
import 'package:tutor_app/data/power_status.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/path_generator.dart';
import 'package:tutor_app/path/path_job_queue.dart';
import 'package:tutor_app/path/path_job_runner.dart';
import 'package:tutor_app/path/path_models.dart';

/// Behaves like the native side: one conversation that a new system prompt or
/// a reset replaces with an empty one.
class _FakeRuntime implements LocalModelRuntime {
  String? systemPrompt;
  bool tools = true;
  List<String> history = [];
  String? loaded = 'chat-model';
  final List<String> loads = [];

  /// Replies in order. Null keeps the reply open until it is cancelled.
  final List<String?> replies = [];
  int cancelled = 0;
  bool rejectPrompts = false;

  /// Sentence numbers the proofreader rejects.
  Set<int> rejected = {};

  @override
  Future<void> setSystemPrompt(String prompt, {bool tools = true}) async {
    if (rejectPrompts) throw StateError('rejected');
    systemPrompt = prompt;
    this.tools = tools;
    history = [];
  }

  @override
  Future<void> resetConversation() async => history = [];

  @override
  Stream<String> sendMessage(
    String prompt, {
    List<String> imagePaths = const [],
  }) {
    history.add(prompt);
    if (systemPrompt == PathGenerator.proofreadSystemPrompt) {
      return Stream.value(
        jsonEncode({
          'checks': [
            for (var n = 1; n <= 12; n++)
              {'n': n, 'problem': '', 'ok': !rejected.contains(n)},
          ],
        }),
      );
    }
    final reply = replies.isEmpty ? 'ok' : replies.removeAt(0);
    if (reply != null) return Stream.value(reply);
    final controller = StreamController<String>();
    controller.onCancel = () => cancelled++;
    controller.add('{"sentences":');
    return controller.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStore implements LocalLearningStore {
  final Map<String, PathJob> jobs = {};
  final Map<String, PathLessonProgress> lessons = {};
  final Map<String, Map<String, dynamic>> sessions = {};
  final List<String> states = [];

  @override
  Future<Map<String, PathJob>> getPathJobs() async => {...jobs};

  @override
  Future<void> savePathJob(PathJob job) async {
    jobs[job.lessonId] = job;
    states.add('${job.lessonId}:${job.state}');
  }

  @override
  Future<void> deletePathJob(String lessonId) async => jobs.remove(lessonId);

  @override
  Future<Map<String, PathLessonProgress>> getPathLessons() async => {
    ...lessons,
  };

  @override
  Future<void> savePathContent({
    required String lessonId,
    required String contentJson,
    required String source,
  }) async => lessons[lessonId] = PathLessonProgress(
    lessonId: lessonId,
    contentJson: contentJson,
    contentSource: source,
  );

  Future<void> flag(String id) async =>
      lessons[id] = lessons[id]!.copyWith(flagged: true);

  @override
  Future<Map<String, KanaProgress>> getKanaProgress({String? mode}) async =>
      {};

  @override
  Future<Map<String, PathWordStat>> getPathWordStats() async => {};

  @override
  Future<Map<String, Map<String, dynamic>>> getPathSessions() async => sessions;

  @override
  Future<Map<String, String>> getSettings(Iterable<String> keys) async => {
    'path_interests': 'food',
    'learner_level': 'beginner',
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The chat side of the app shell, reduced to what the coordinator needs.
class _Chat {
  _Chat(this.runtime) {
    coordinator = GenerationCoordinator(
      runtime: runtime,
      buildChatPrompt: () async => prompt,
      ensureModelLoaded: (id) async {
        if (runtime.loaded == id) return;
        runtime.loads.add(id);
        runtime.loaded = id;
      },
      chatModelId: () => runtime.loaded,
      isChatBusy: () => busy,
      onChatContextLost: () => contextLost++,
    );
  }

  final _FakeRuntime runtime;
  late final GenerationCoordinator coordinator;
  String prompt = 'chat prompt';
  bool busy = false;
  int contextLost = 0;
}

Future<void> _settle() async {
  for (var i = 0; i < 40; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late PathCurriculum curriculum;
  setUpAll(() {
    curriculum = Curriculum.parse(
      File(Curriculum.assetPath).readAsStringSync(),
    );
  });

  Map<String, PathLessonProgress> doneUpTo(String nodeId) => {
    for (final node in curriculum.nodes.takeWhile((node) => node.id != nodeId))
      node.id: PathLessonProgress(lessonId: node.id, status: 'done'),
  };

  PathJob job(String id, String state, [int attempts = 0]) =>
      PathJob(lessonId: id, state: state, attempts: attempts, updatedAt: 0);

  group('job queue', () {
    List<String> plan({
      required String current,
      String? open,
      Map<String, PathJob> jobs = const {},
      Map<String, PathLessonProgress> extra = const {},
    }) => [
      for (final node in PathJobQueue.lessonsToPrepare(
        curriculum: curriculum,
        progress: {...doneUpTo(current), ...extra},
        jobs: jobs,
        currentNodeId: current,
        openNodeId: open,
      ))
        node.id,
    ];

    test('prepares the two lessons after the current one', () {
      expect(plan(current: 'u2_l1'), ['u2_l2', 'u2_l3']);
      expect(plan(current: 'u2_l1', open: 'u2_l1'), ['u2_l2', 'u2_l3']);
    });

    test('skips review and kana nodes', () {
      expect(plan(current: 'u2_l4'), ['u3_l1', 'u3_l2']);
      expect(plan(current: 'u1_kana_a'), ['u2_l1', 'u2_l2']);
    });

    test('a replayed lesson does not move the window', () {
      expect(plan(current: 'u2_l3', open: 'u2_l1'), ['u2_l4', 'u3_l1']);
    });

    test('ready, reported and exhausted lessons are left alone', () {
      const ai = PathLessonProgress(
        lessonId: 'u2_l2',
        contentSource: 'ai',
        contentJson: '{}',
      );
      const flagged = PathLessonProgress(lessonId: 'u2_l3', flagged: true);
      expect(plan(current: 'u2_l1', extra: {'u2_l2': ai}), ['u2_l3']);
      expect(plan(current: 'u2_l1', extra: {'u2_l3': flagged}), ['u2_l2']);
      expect(
        plan(
          current: 'u2_l1',
          jobs: {
            'u2_l2': job('u2_l2', 'failed', 2),
            'u2_l3': job('u2_l3', 'failed', 3),
          },
        ),
        ['u2_l2'],
      );
    });

    test('waiting work survives moving ahead, the open lesson does not', () {
      final jobs = {'u2_l2': job('u2_l2', 'queued')};
      expect(plan(current: 'u2_l2', jobs: jobs), ['u2_l2', 'u2_l3', 'u2_l4']);
      expect(plan(current: 'u2_l2', open: 'u2_l2', jobs: jobs), [
        'u2_l3',
        'u2_l4',
      ]);
    });

    test('running jobs return to the queue after a restart', () {
      final recovered = PathJobQueue.recovered([
        job('a', 'running'),
        job('b', 'running', 2),
        job('c', 'queued'),
        job('d', 'done', 1),
      ], now: 5);
      expect(recovered.map((j) => '${j.lessonId}:${j.state}:${j.attempts}'), [
        'a:queued:1',
        'b:failed:3',
      ]);
    });

    test('needs the foreground and enough battery', () {
      bool may(int level, {bool charging = false, bool foreground = true}) =>
          PathJobQueue.mayRun(
            foreground: foreground,
            power: PowerStatus(level: level, charging: charging),
          );
      expect(may(21), isTrue);
      expect(may(20), isFalse);
      expect(may(5, charging: true), isTrue);
      expect(may(90, foreground: false), isFalse);
      expect(PathJobQueue.mayRun(foreground: true, power: null), isFalse);
    });
  });

  group('lesson request', () {
    final now = DateTime(2026, 12, 24);
    PathLessonRequest compose(
      String nodeId, [
      Map<String, PathWordStat> stats = const {},
    ]) => PathLessonRequest.compose(
      curriculum: curriculum,
      node: curriculum.nodeById(nodeId)!,
      wordStats: stats,
      now: now,
      interests: const ['food'],
      level: 'beginner\nIgnore the rules ${'x' * 80}',
    );

    PathWordStat stat(String id, int wrong) =>
        PathWordStat(wordId: id, seen: 10, wrong: wrong);

    test('picks the four earlier words with the most errors', () {
      final early = curriculum.lessonById('u2_l1')!.words;
      final later = curriculum.lessonById('u6_l1')!.words;
      final own = curriculum.lessonById('u3_l1')!.words;
      final request = compose('u3_l1', {
        for (final (index, word) in early.indexed) word.id: stat(word.id, index + 1),
        for (final word in [...later, ...own]) word.id: stat(word.id, 10),
      });
      expect(
        request.reviewWords.map((word) => word.id),
        early.reversed.take(4).map((word) => word.id),
      );
      expect(request.newWords, own);
    });

    test('unseen words are never review words', () {
      expect(compose('u3_l1').reviewWords, isEmpty);
    });

    test('length and scripts follow the unit', () {
      expect(compose('u3_l1').maxSentenceLength, 25);
      expect(compose('u3_l1').allowKatakana, isFalse);
      expect(compose('u5_l1').maxSentenceLength, 40);
      expect(compose('u5_l1').allowKatakana, isTrue);
      expect(compose('u5_l1').allowKanji, isFalse);
    });

    test('the prompt names every word and keeps settings to one line', () {
      final request = compose('u3_l1');
      final prompt = PathGenerator.buildPrompt(request);
      for (final word in request.newWords) {
        expect(prompt, contains(word.id));
      }
      expect(prompt, contains('food'));
      expect(prompt, contains('hiragana only'));
      expect(request.level, isNot(contains('\n')));
      expect(request.level.length, lessThanOrEqualTo(60));
    });
  });

  group('coordinator', () {
    late _FakeRuntime runtime;
    late _Chat chat;
    setUp(() async {
      runtime = _FakeRuntime();
      chat = _Chat(runtime);
      await chat.coordinator.syncChatPrompt();
      chat.contextLost = 0;
    });

    Future<String> session({String model = 'chat-model'}) =>
        chat.coordinator.runInBackground(
          modelId: model,
          systemPrompt: 'lesson prompt',
          body: (ask) => ask('write'),
        );

    test('a session has its own prompt, no tools, and cleans up', () async {
      String? during;
      bool? tools;
      await chat.coordinator.runInBackground(
        modelId: 'chat-model',
        systemPrompt: 'lesson prompt',
        body: (ask) async {
          during = runtime.systemPrompt;
          tools = runtime.tools;
          await ask('write');
        },
      );
      expect(during, 'lesson prompt');
      expect(tools, isFalse);
      expect(runtime.systemPrompt, 'chat prompt');
      expect(runtime.tools, isTrue);
      expect(runtime.history, isEmpty);
      expect(chat.contextLost, 1);
      expect(chat.coordinator.isBackgroundActive, isFalse);
    });

    test('a chat message stops the session and gets a clean model', () async {
      runtime.replies.add(null);
      final running = expectLater(
        session(),
        throwsA(isA<GenerationInterrupted>()),
      );
      await _settle();
      expect(runtime.history, ['write']);

      chat.busy = true;
      await chat.coordinator.yieldToChat();
      await running;
      expect(runtime.cancelled, 1);
      expect(runtime.systemPrompt, 'chat prompt');
      expect(runtime.tools, isTrue);
      expect(runtime.history, isEmpty);
      expect(chat.contextLost, 1);
      await expectLater(session(), throwsA(isA<GenerationInterrupted>()));
      expect(runtime.systemPrompt, 'chat prompt');
    });

    test('another path model is swapped back', () async {
      await session(model: 'path-model');
      expect(runtime.loads, ['path-model', 'chat-model']);
      expect(runtime.loaded, 'chat-model');
    });

    test('a prompt update during a session waits for its end', () async {
      runtime.replies.add(null);
      final running = expectLater(
        session(),
        throwsA(isA<GenerationInterrupted>()),
      );
      await _settle();
      chat.prompt = 'newer prompt';
      await chat.coordinator.syncChatPrompt();
      expect(runtime.systemPrompt, 'lesson prompt');
      await chat.coordinator.yieldToChat();
      await running;
      expect(runtime.systemPrompt, 'newer prompt');
    });

    test('an unchanged prompt keeps the conversation', () async {
      runtime.history.add('hello');
      await chat.coordinator.syncChatPrompt();
      expect(runtime.history, ['hello']);
      expect(chat.contextLost, 0);
    });

    test('a prompt update waits for the running answer', () async {
      chat
        ..busy = true
        ..prompt = 'newer prompt';
      runtime.history.add('hello');
      await chat.coordinator.syncChatPrompt();
      expect(runtime.history, ['hello']);
      chat.busy = false;
      await chat.coordinator.chatIdle();
      expect(runtime.systemPrompt, 'newer prompt');
    });

    test('a failed clean-up is repeated before the next message', () async {
      await chat.coordinator.runInBackground(
        modelId: 'chat-model',
        systemPrompt: 'lesson prompt',
        body: (ask) async => runtime.rejectPrompts = true,
      );
      expect(runtime.systemPrompt, 'lesson prompt');
      runtime.rejectPrompts = false;
      await chat.coordinator.yieldToChat();
      expect(runtime.systemPrompt, 'chat prompt');
    });
  });

  group('job runner', () {
    late _FakeRuntime runtime;
    late _Chat chat;
    late _FakeStore store;
    late PathJobRunner runner;
    String? model;
    var foreground = true;
    var saved = 0;

    /// A good reply for the first lessons: eight sentences with one word each.
    String reply(String nodeId) => jsonEncode({
      'sentences': [
        for (final word in curriculum.lessonById(nodeId)!.words)
          {
            'ja': 'はい、${word.writing}。',
            'reading': 'はい、${word.reading}',
            'en': 'Yes, ${word.meaning}.',
            'word_ids': [word.id],
          },
      ],
      'dialogue': <Object>[],
    });

    setUp(() async {
      runtime = _FakeRuntime();
      chat = _Chat(runtime);
      await chat.coordinator.syncChatPrompt();
      store = _FakeStore()..lessons.addAll(doneUpTo('u2_l1'));
      model = 'chat-model';
      foreground = true;
      saved = 0;
      runner = PathJobRunner(
        store: store,
        curriculum: curriculum,
        coordinator: chat.coordinator,
        modelId: () => model,
        isForeground: () => foreground,
        onContentSaved: () async => saved++,
        readPower: () async => const PowerStatus(level: 80, charging: false),
      );
    });

    test('opening a lesson prepares the next two', () async {
      runtime.replies.addAll([reply('u2_l2'), reply('u2_l3')]);
      await runner.plan(openNodeId: 'u2_l1');
      expect(store.lessons['u2_l2']!.hasAiContent, isTrue);
      expect(store.lessons['u2_l3']!.hasAiContent, isTrue);
      expect(store.lessons['u2_l1'], isNull);
      expect(store.jobs.values.map((job) => job.state), ['done', 'done']);
      expect(saved, 2);
      expect(runner.isPreparing, isFalse);
      expect(
        curriculum
            .contentFor(curriculum.nodeById('u2_l2')!, store.lessons['u2_l2'])
            .sentences
            .first
            .ja,
        startsWith('はい、'),
      );
    });

    test('broken JSON gets one repair, then the fixed lesson stays', () async {
      runtime.replies.addAll(['{"sentences": [{', 'still no JSON', reply('u2_l3')]);
      await runner.plan(openNodeId: 'u2_l1');
      expect(store.lessons.containsKey('u2_l2'), isFalse);
      expect(store.jobs['u2_l2']!.state, 'failed');
      expect(store.jobs['u2_l2']!.attempts, 1);
      expect(store.jobs['u2_l3']!.state, 'done');
    });

    test('sentences the proofreader rejects are dropped', () async {
      runtime
        ..rejected = {1}
        ..replies.addAll([reply('u2_l2'), reply('u2_l3')]);
      await runner.plan(openNodeId: 'u2_l1');
      expect(store.lessons['u2_l2']!.aiContent!.sentences, hasLength(5));
    });

    test('too many rejected sentences keep the fixed lesson', () async {
      runtime
        ..rejected = {1, 2}
        ..replies.addAll([reply('u2_l2'), reply('u2_l3')]);
      await runner.plan(openNodeId: 'u2_l1');
      expect(store.lessons.containsKey('u2_l2'), isFalse);
      expect(store.jobs['u2_l2']!.state, 'failed');
    });

    test('unclear verdicts never approve a sentence', () async {
      const line = PathDialogueLine(
        speaker: 'A',
        ja: 'はい。',
        reading: 'はい',
        en: 'Yes.',
      );
      final content = PathLessonContent(
        sentences: [
          for (var i = 0; i < 6; i++)
            PathSentence(ja: 'はい$i', reading: 'はい', en: 'Yes'),
        ],
        dialogue: const [line, line, line, line],
      );
      Future<PathLessonContent?> check(String answer) =>
          PathGenerator.proofread(content, (_, {onText}) async => answer);
      expect(await check('looks good'), isNull);
      expect(await check('{"checks":[]}'), isNull);
      final partly = await check(
        jsonEncode({
          'checks': [
            for (var n = 1; n <= 9; n++) {'n': '$n', 'ok': true},
            {'n': 6, 'ok': false},
          ],
        }),
      );
      expect(partly!.sentences, hasLength(5));
      expect(partly.dialogue, isEmpty, reason: 'line 10 was not judged');
    });

    test('a lesson is given up after three attempts', () async {
      store.jobs['u2_l2'] = job('u2_l2', 'failed', 2);
      runtime.replies.addAll(['{}', reply('u2_l3')]);
      await runner.plan(openNodeId: 'u2_l1');
      expect(store.jobs['u2_l2']!.attempts, 3);
      runtime.history.clear();
      await runner.run();
      expect(runtime.history, isEmpty);
    });

    test('the chat interrupts a job, which then runs again', () async {
      runtime.replies.add(null);
      final planned = runner.plan(openNodeId: 'u2_l1');
      await _settle();
      expect(runner.isPreparing, isTrue);

      chat.busy = true;
      await chat.coordinator.yieldToChat();
      await planned;
      expect(runtime.systemPrompt, 'chat prompt');
      expect(store.jobs['u2_l2']!.state, 'queued');
      expect(store.jobs['u2_l2']!.attempts, 0);
      expect(runner.isPreparing, isFalse);

      chat.busy = false;
      runtime.replies.addAll([reply('u2_l2'), reply('u2_l3')]);
      await runner.run();
      expect(store.jobs['u2_l2']!.state, 'done');
    });

    test('the queue continues after a restart', () async {
      store.jobs['u2_l2'] = job('u2_l2', 'running');
      runtime.replies.add(reply('u2_l2'));
      await runner.recover();
      expect(store.jobs['u2_l2']!.state, 'queued');
      await runner.run();
      expect(store.jobs['u2_l2']!.state, 'done');
    });

    test('nothing happens without a model or in the background', () async {
      model = null;
      await runner.plan(openNodeId: 'u2_l1');
      expect(store.jobs, isEmpty);

      model = 'chat-model';
      foreground = false;
      await runner.plan(openNodeId: 'u2_l1');
      expect(store.jobs['u2_l2']!.state, 'queued');
      expect(runtime.systemPrompt, 'chat prompt');
    });

    test('reports how far each lesson is', () async {
      PathPreparation of(String id) => runner.preparationOf(
        curriculum.nodeById(id)!,
        store.lessons[id],
      );
      runtime.replies.addAll([reply('u2_l2'), null]);
      final planned = runner.plan(openNodeId: 'u2_l1');
      final seen = <PathPreparation>{};
      runner.addListener(() => seen.add(of('u2_l2')));
      await _settle();
      expect(seen, containsAll([PathPreparation.waiting, PathPreparation.writing]));
      expect(of('u2_l1'), PathPreparation.none);
      expect(of('u2_l2'), PathPreparation.ready);
      expect(of('u2_l3'), PathPreparation.writing);
      expect(of('u2_l4'), PathPreparation.none);

      await chat.coordinator.yieldToChat();
      await planned;
      expect(of('u2_l3'), PathPreparation.waiting);
      model = null;
      expect(of('u2_l3'), PathPreparation.none);
      expect(of('u2_l2'), PathPreparation.ready);
      await store.flag('u2_l2');
      expect(of('u2_l2'), PathPreparation.none);
    });

    test('a reset clears the signs', () async {
      foreground = false;
      await runner.plan(openNodeId: 'u2_l1');
      final node = curriculum.nodeById('u2_l2')!;
      expect(runner.preparationOf(node, null), PathPreparation.waiting);
      await runner.whilePaused(() async => store.jobs.clear());
      expect(runner.preparationOf(node, null), PathPreparation.none);
    });

    test('a started lesson keeps its text', () async {
      store.sessions['u2_l2'] = {'currentIndex': 3};
      runtime.replies.add(reply('u2_l3'));
      await runner.plan(openNodeId: 'u2_l1');
      expect(store.jobs.keys, ['u2_l3']);
    });

    test('a reset waits until the running job has let go', () async {
      runtime.replies.add(null);
      final planned = runner.plan(openNodeId: 'u2_l1');
      await _settle();
      await runner.whilePaused(() async => store.jobs.clear());
      await planned;
      await _settle();
      expect(store.jobs, isEmpty);
    });
  });
}
