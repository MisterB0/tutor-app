import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/lesson_builder.dart';
import 'package:tutor_app/path/path_models.dart';
import 'package:tutor_app/path/placement.dart';

PathCurriculum _curriculum() =>
    Curriculum.parse(File(Curriculum.assetPath).readAsStringSync());

List<PathExercise> _build(
  PathCurriculum curriculum,
  String nodeId, {
  bool listening = true,
}) {
  final node = curriculum.nodeById(nodeId)!;
  return LessonBuilder.build(
    node: node,
    words: curriculum.wordsFor(node),
    sentences: curriculum.sentencesFor(node),
    dialogue: curriculum.dialogueFor(node),
    knownWords: curriculum.knownWordsBefore(node),
    listeningAvailable: listening,
  );
}

void main() {
  late PathCurriculum curriculum;

  setUpAll(() {
    curriculum = _curriculum();
  });

  group('lesson builder', () {
    test('builds a full lesson with unique ids and a word card start', () {
      final exercises = _build(curriculum, 'u3_l1');
      expect(exercises.length, greaterThanOrEqualTo(8));
      expect(exercises.first, isA<PathWordCardsExercise>());
      expect(
        exercises.map((exercise) => exercise.id).toSet().length,
        exercises.length,
      );
      expect(
        exercises.whereType<PathMatchExercise>().first.pairs.length,
        3,
      );
      expect(exercises.whereType<PathSentenceExercise>().length, 2);
      expect(exercises.whereType<PathClozeExercise>().length, greaterThan(0));
      expect(exercises.whereType<PathDialogueExercise>().length, 1);
      expect(exercises.last, isA<PathDialogueExercise>());
    });

    test('graded exercises have exactly one valid answer', () {
      for (final node in curriculum.nodes.where((node) => node.isLesson)) {
        final exercises = _build(curriculum, node.id);
        for (final exercise in exercises.where((exercise) => exercise.graded)) {
          switch (exercise) {
            case PathChoiceExercise():
              _expectOptions(exercise.options, exercise.answer);
            case PathListenExercise():
              _expectOptions(exercise.options, exercise.answer);
            case PathClozeExercise():
              _expectOptions(exercise.options, exercise.answer);
              expect(exercise.display, contains('＿＿'));
              expect(exercise.display, isNot(contains(exercise.answer)));
            case PathTypeExercise():
              expect(exercise.accepts(exercise.word.writing), isTrue);
            case PathMatchExercise():
              expect(
                exercise.pairs.map((pair) => pair.left).toSet().length,
                exercise.pairs.length,
              );
              expect(
                exercise.pairs.map((pair) => pair.right).toSet().length,
                exercise.pairs.length,
              );
            case PathSentenceExercise():
              expect(exercise.answer, isNotEmpty);
              expect(
                [...exercise.tiles]..sort(),
                [...exercise.answer]..sort(),
              );
              expect(exercise.answer.join(' '), exercise.sentence.ja);
            case PathWordCardsExercise() ||
                PathDialogueExercise() ||
                PathSpeakExercise():
              fail('${exercise.id} should not be graded');
          }
        }
      }
    });

    test('speaking comes last, is not scored and only when possible', () {
      final node = curriculum.nodes.firstWhere((node) => node.id == 'u2_l1');
      List<PathExercise> build(bool speaking) => LessonBuilder.build(
        node: node,
        words: curriculum.wordsFor(node),
        sentences: curriculum.sentencesFor(node),
        dialogue: curriculum.dialogueFor(node),
        knownWords: curriculum.knownWordsBefore(node),
        listeningAvailable: true,
        speakingAvailable: speaking,
      );
      expect(build(false).whereType<PathSpeakExercise>(), isEmpty);
      final spoken = build(true).skip(build(false).length).toList();
      expect(spoken, hasLength(2));
      expect(spoken.every((e) => e is PathSpeakExercise && !e.graded), isTrue);
    });

    test('options never merely contain the answer', () {
      for (final node in curriculum.nodes.where((node) => node.isLesson)) {
        for (final exercise in _build(curriculum, node.id)) {
          if (exercise is PathChoiceExercise) {
            for (final option in exercise.options) {
              if (option == exercise.answer) continue;
              expect(
                option.contains(exercise.answer) ||
                    exercise.answer.contains(option),
                isFalse,
                reason: '${exercise.id}: $option vs ${exercise.answer}',
              );
            }
          }
        }
      }
    });

    test('a word answered right twice is typed from memory', () {
      final node = curriculum.nodes.firstWhere((node) => node.id == 'u2_l1');
      final word = curriculum.wordsFor(node)[1];
      final exercises = LessonBuilder.build(
        node: node,
        words: curriculum.wordsFor(node),
        sentences: const [],
        dialogue: const [],
        knownWords: curriculum.knownWordsBefore(node),
        listeningAvailable: false,
        wordStats: {
          word.id: PathWordStat(wordId: word.id, seen: 2, correctStreak: 2),
        },
      );
      final typed = exercises.whereType<PathTypeExercise>().single;
      expect(typed.word.id, word.id);
      expect(
        exercises.whereType<PathChoiceExercise>().any(
          (choice) => choice.wordIds.contains(word.id),
        ),
        isFalse,
      );
    });

    test('typed answers accept kana, katakana and romaji', () {
      PathTypeExercise typed(String writing, String reading) => PathTypeExercise(
        id: 't',
        word: PathWord(id: 'w', writing: writing, reading: reading, meaning: 'x'),
      );
      final hello = typed('こんにちは', 'こんにちは');
      for (final input in ['こんにちは', 'Konnichiwa!', 'konnichiha', 'コンニチハ']) {
        expect(hello.accepts(input), isTrue, reason: input);
      }
      expect(typed('コーヒー', 'コーヒー').accepts('koohii'), isTrue);
      expect(typed('水', 'みず').accepts('mizu'), isTrue);
      expect(typed('水', 'みず').accepts('水'), isTrue);
      for (final input in ['', '?', 'misu']) {
        expect(typed('水', 'みず').accepts(input), isFalse, reason: input);
      }
    });

    test('listening exercises are skipped without a voice', () {
      final withVoice = _build(curriculum, 'u2_l1');
      final withoutVoice = _build(curriculum, 'u2_l1', listening: false);
      expect(withVoice.whereType<PathListenExercise>(), isNotEmpty);
      expect(withoutVoice.whereType<PathListenExercise>(), isEmpty);
    });

    test('review lessons rehearse all four source lessons', () {
      final exercises = _build(curriculum, 'u3_r1');
      final cards = exercises.whereType<PathWordCardsExercise>().single;
      expect(cards.words.length, 6);
      expect(exercises.whereType<PathDialogueExercise>().single.lines.length, 4);
      expect(
        exercises.whereType<PathSentenceExercise>().length,
        2,
      );
    });

    test('the same node builds the same plan every time', () {
      final first = _build(curriculum, 'u3_l2');
      final second = _build(curriculum, 'u3_l2');
      expect(
        first.map((exercise) => exercise.id),
        second.map((exercise) => exercise.id),
      );
      for (var index = 0; index < first.length; index++) {
        if (first[index] case PathChoiceExercise choice) {
          final other = second[index] as PathChoiceExercise;
          expect(choice.options, other.options);
          expect(choice.answerIndex, other.answerIndex);
        }
      }
    });
  });

  group('placement', () {
    test('builds eight unique questions with one correct option each', () {
      final questions = Placement.questions(curriculum);
      expect(questions.length, 8);
      for (final question in questions) {
        expect(question.prompt, isNotEmpty);
        expect(question.options.length, 4);
        expect(question.options.toSet().length, 4);
        expect(question.options.where((option) => option == question.answer),
            hasLength(1));
        expect(question.answerIndex, question.options.indexOf(question.answer));
      }
    });

    test('the test decides the starting unit when it is taken', () {
      final none = Placement.result(
        curriculum: curriculum,
        selfLevel: PlacementLevel.advanced,
        interests: const [],
        correct: 0,
        total: 8,
      );
      expect(none.startUnit.id, 'u1');
      expect(none.level, PlacementLevel.beginner);

      final half = Placement.result(
        curriculum: curriculum,
        selfLevel: PlacementLevel.beginner,
        interests: const [],
        correct: 4,
        total: 8,
      );
      expect(half.startUnit.id, 'u2');

      final all = Placement.result(
        curriculum: curriculum,
        selfLevel: PlacementLevel.beginner,
        interests: const [],
        correct: 8,
        total: 8,
      );
      expect(all.startUnit.id, 'u7');
      expect(all.level, PlacementLevel.advanced);
    });

    test('skipping the test keeps the self assessment', () {
      for (final level in PlacementLevel.values) {
        final result = Placement.result(
          curriculum: curriculum,
          selfLevel: level,
          interests: const ['food'],
          correct: 0,
          total: 0,
        );
        expect(result.usedTest, isFalse);
        expect(result.interests, ['food']);
      }
      final basics = Placement.result(
        curriculum: curriculum,
        selfLevel: PlacementLevel.basics,
        interests: const [],
        correct: 0,
        total: 0,
      );
      expect(basics.startUnit.id, 'u5');
      expect(basics.level, PlacementLevel.basics);
    });
  });
}

void _expectOptions(List<String> options, String answer) {
  expect(options.length, 4);
  expect(options.toSet().length, 4);
  expect(options.where((option) => option == answer), hasLength(1));
  expect(options.indexOf(answer), isNonNegative);
}
