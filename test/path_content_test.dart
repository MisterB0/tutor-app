import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/ai/ai_json.dart';
import 'package:tutor_app/data/local_learning_store.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/lesson_builder.dart';
import 'package:tutor_app/path/lesson_validator.dart';
import 'package:tutor_app/path/path_models.dart';
import 'package:tutor_app/screens/lesson_screen.dart';
import 'package:tutor_app/theme/app_theme.dart';

const _words = [
  PathWord(id: 'w1', writing: 'みず', reading: 'みず', meaning: 'water'),
  PathWord(id: 'w2', writing: '本', reading: 'ほん', meaning: 'book'),
];

Map<String, Object?> _sentence(String ja, {String? reading, Object? ids}) => {
  'ja': ja,
  'reading': reading ?? ja,
  'en': 'Text',
  'word_ids': ids ?? ['w1'],
};

List<Map<String, Object?>> _good(int count) => [
  for (final start in ['これ', 'それ', 'あれ', 'ここ', 'そこ', 'あそこ'].take(count))
    _sentence('$startは みずです。'),
];

List<Map<String, Object?>> _dialogue() => [
  for (final speaker in ['A', 'B', 'a', 'B'])
    {'speaker': speaker, 'ja': 'みずです。', 'reading': 'みずです', 'en': 'Water.'},
];

PathLessonContent? _validate(Object? json, {bool allowKanji = true}) =>
    LessonValidator.validate(
      json: json,
      allowedWords: _words,
      maxSentenceLength: 25,
      allowKanji: allowKanji,
    );

/// True when [sentence] is dropped while five good ones survive.
bool _drops(Map<String, Object?> sentence, {bool allowKanji = true}) {
  final result = _validate({
    'sentences': [sentence, ..._good(5)],
  }, allowKanji: allowKanji);
  expect(result, isNotNull);
  return result!.sentences.length == 5;
}

/// Records what the lesson player stores. Everything else has no data.
class _FakeStore implements LocalLearningStore {
  final List<String> flagged = [];

  @override
  Future<void> flagPathLesson(String lessonId) async => flagged.add(lessonId);

  @override
  Future<Map<String, String>> getSettings(Iterable<String> keys) async => {};

  @override
  Future<Map<String, dynamic>?> getPathSession(String lessonId) async => null;

  @override
  Future<void> savePathSession(
    String lessonId,
    Map<String, dynamic> session,
  ) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late PathCurriculum curriculum;
  setUpAll(() {
    curriculum = Curriculum.parse(
      File(Curriculum.assetPath).readAsStringSync(),
    );
  });

  group('lesson validator', () {
    test('keeps good sentences and a complete dialogue', () {
      final result = _validate({
        'sentences': _good(6),
        'dialogue': _dialogue(),
      })!;
      expect(result.sentences, hasLength(6));
      expect(result.sentences.first.reading, 'これは みずです');
      expect(result.dialogue.map((line) => line.speaker), ['A', 'B', 'A', 'B']);
    });

    test('rejects unusable shapes', () {
      expect(_validate(null), isNull);
      expect(_validate(['x']), isNull);
      expect(_validate({'sentences': 'みず'}), isNull);
      expect(_validate({'sentences': [1, null, 'x']}), isNull);
    });

    test('needs five good sentences', () {
      expect(_validate({'sentences': _good(4)}), isNull);
      expect(_validate({'sentences': _good(5)}), isNotNull);
    });

    test('drops sentences that break a rule', () {
      expect(_drops(_sentence('みずを のみます。', ids: ['w9'])), isTrue);
      expect(_drops(_sentence('みずを のみます。', ids: ['w1', 'w9'])), isTrue);
      expect(_drops(_sentence('みずを のみます。', ids: <String>[])), isTrue);
      expect(_drops(_sentence('みずを のみます。', ids: 'w1')), isTrue);
      expect(_drops(_sentence('おちゃを のみます。')), isTrue);
      expect(_drops(_sentence('みずを nomimasu。')), isTrue);
      expect(_drops(_sentence('みずを のみます。', reading: 'mizu')), isTrue);
      expect(_drops(_sentence('みずを ＡＢ。')), isTrue);
      expect(
        _drops(_sentence('本です。', reading: '本です', ids: ['w2'])),
        isTrue,
      );
      expect(_drops(_sentence('みず ${'あ' * 30}')), isTrue);
      expect(_drops(_sentence('みずをのみますからだいじょうぶです')), isTrue);
      expect(_drops(_sentence('これは　みずです。')), isTrue, reason: 'duplicate');
      expect(_drops({..._sentence('みずを のみます。'), 'en': ' '}), isTrue);
      expect(_drops(_sentence('みずを のみます。')), isFalse);
    });

    test('accepts a word by its reading and kanji only where allowed', () {
      final book = _sentence('本です。', reading: 'ほんです', ids: ['w2']);
      expect(_drops(book), isFalse);
      expect(_drops(book, allowKanji: false), isTrue);
      expect(_drops(_sentence('ほんです。', ids: ['w2'])), isFalse);
    });

    test('recognises conjugated verbs', () {
      final result = LessonValidator.validate(
        json: {
          'sentences': [
            _sentence('ごはんを たべます。', ids: ['v1']),
            _sentence('えきへ いきました。', ids: ['v2']),
            _sentence('みずは のみません。', ids: ['v1']),
            ..._good(5),
          ],
        },
        allowedWords: const [
          ..._words,
          PathWord(id: 'v1', writing: 'たべる', reading: 'たべる', meaning: 'eat'),
          PathWord(id: 'v2', writing: 'いく', reading: 'いく', meaning: 'go'),
        ],
        maxSentenceLength: 25,
      )!;
      expect(result.sentences.take(2).map((s) => s.wordIds), [
        ['v1'],
        ['v2'],
      ]);
      expect(result.sentences, hasLength(7));
    });

    test('attaches loose particles and drops sentences with a gap', () {
      final result = _validate({
        'sentences': [
          _sentence('これ は みず です か。'),
          _sentence('みず の なまえ は です。'),
          _sentence('みず は。'),
          ..._good(5),
        ],
      })!;
      expect(result.sentences.first.ja, 'これは みずですか。');
      expect(result.sentences, hasLength(6));
    });

    test('credits only words that occur in the sentence', () {
      final result = _validate({
        'sentences': [
          _sentence('みずを のみます。', ids: ['w1', 'w2']),
          ..._good(5),
        ],
      })!;
      expect(result.sentences.first.wordIds, ['w1']);
    });

    test('an invalid dialogue is dropped without losing the sentences', () {
      for (final dialogue in [
        _dialogue().take(3).toList(),
        [..._dialogue().take(3), {..._dialogue().first, 'speaker': 'C'}],
        [..._dialogue().take(3), {..._dialogue().first, 'ja': 'water'}],
        'x',
      ]) {
        final result = _validate({
          'sentences': _good(5),
          'dialogue': dialogue,
        });
        expect(result?.dialogue, isEmpty);
      }
    });

    test('broken JSON never becomes content', () {
      expect(_validate(decodeJsonObject('{"sentences":[{"ja":"みず"')), isNull);
    });
  });

  group('effective content', () {
    PathLessonProgress row(
      String id, {
      int sentences = 5,
      bool flagged = false,
      String? raw,
    }) => PathLessonProgress(
      lessonId: id,
      contentSource: 'ai',
      flagged: flagged,
      contentJson:
          raw ??
          jsonEncode(
            _validate({
              'sentences': _good(sentences),
              'dialogue': _dialogue(),
            })!.toJson(),
          ),
    );

    test('AI sentences lead and fixed ones fill the gap', () {
      final node = curriculum.nodeById('u3_l1')!;
      final fixed = curriculum.sentencesFor(node);
      final content = curriculum.contentFor(node, row('u3_l1'));
      expect(content.sentences, hasLength(fixed.length));
      expect(content.sentences.first.ja, 'これは みずです。');
      expect(
        fixed.map((sentence) => sentence.ja),
        contains(content.sentences.last.ja),
      );
      expect(content.dialogue.first.ja, 'みずです。');
    });

    test('everything else keeps the fixed content', () {
      final node = curriculum.nodeById('u3_l1')!;
      final fixed = curriculum.sentencesFor(node);
      for (final progress in [
        null,
        const PathLessonProgress(lessonId: 'u3_l1'),
        row('u3_l1', flagged: true),
        row('u3_l2'),
        row('u3_l1', raw: '{"sentences": [{'),
        row('u3_l1', raw: '{"sentences": 5}'),
      ]) {
        expect(curriculum.contentFor(node, progress).sentences, fixed);
      }
      final review = curriculum.nodeById('u3_r1')!;
      expect(
        curriculum.contentFor(review, row('u3_r1')).sentences.map((s) => s.ja),
        curriculum.sentencesFor(review).map((s) => s.ja),
      );
    });

    test('exercises are built from the AI sentences', () {
      final node = curriculum.nodeById('u3_l1')!;
      final content = curriculum.contentFor(node, row('u3_l1'));
      final exercises = LessonBuilder.build(
        node: node,
        words: curriculum.wordsFor(node),
        sentences: content.sentences,
        dialogue: content.dialogue,
        knownWords: curriculum.knownWordsBefore(node),
        listeningAvailable: false,
      );
      expect(
        exercises.whereType<PathSentenceExercise>().first.answer,
        ['これは', 'みずです。'],
      );
    });

    Future<_FakeStore> openLesson(
      WidgetTester tester,
      PathLessonProgress? progress,
    ) async {
      final store = _FakeStore();
      // A single-step lesson makes the dialogue reachable with one tap.
      const node = PathNode(
        id: 'x',
        unitId: 'u',
        kind: PathNodeKind.lesson,
        title: 'Test',
        order: 0,
        lesson: PathLesson(
          id: 'x',
          unitId: 'u',
          title: 'Test',
          dialogue: [
            PathDialogueLine(
              speaker: 'A',
              ja: 'おはよう。',
              reading: 'おはよう',
              en: 'Fixed line',
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(800, 600),
              disableAnimations: true,
            ),
            child: LessonScreen(
              node: node,
              curriculum: const PathCurriculum(
                units: [
                  PathUnit(
                    id: 'u',
                    order: 1,
                    title: 'U',
                    subtitle: '',
                    nodes: [node],
                  ),
                ],
              ),
              store: store,
              onBack: () {},
              onRecordActivity: () {},
              progress: progress,
            ),
          ),
        ),
      );
      await tester.pump();
      return store;
    }

    // Only the dialogue is left in this lesson: its AI sentences are single
    // tokens and there are no words for other exercises.
    PathLessonProgress dialogueOnly() => PathLessonProgress(
      lessonId: 'x',
      contentSource: 'ai',
      contentJson: jsonEncode({
        'sentences': [
          for (final text in ['あ', 'い', 'う', 'え', 'お'])
            {'ja': text, 'reading': text, 'en': text, 'word_ids': ['w']},
        ],
        'dialogue': _dialogue(),
      }),
    );

    testWidgets('a lesson shows fixed text without AI content', (tester) async {
      await openLesson(tester, null);
      expect(find.text('Fixed line'), findsOneWidget);
      expect(find.text('Report a mistake'), findsNothing);
    });

    testWidgets('broken stored JSON silently shows the fixed lesson', (
      tester,
    ) async {
      await openLesson(
        tester,
        const PathLessonProgress(
          lessonId: 'x',
          contentSource: 'ai',
          contentJson: '{"sentences": [{"ja"',
        ),
      );
      expect(find.text('Fixed line'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reporting AI text flags it and restores the fixed text', (
      tester,
    ) async {
      final store = await openLesson(tester, dialogueOnly());
      expect(find.text('Water.'), findsNWidgets(4));
      expect(find.text('Fixed line'), findsNothing);

      await tester.ensureVisible(find.text('Report a mistake'));
      await tester.tap(find.text('Report a mistake'));
      await tester.pump();

      expect(store.flagged, ['x']);
      expect(find.text('Fixed line'), findsOneWidget);
      expect(find.text('Water.'), findsNothing);
      expect(find.text('Report a mistake'), findsNothing);
    });
  });
}
