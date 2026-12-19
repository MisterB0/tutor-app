import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/path/lesson_builder.dart';
import 'package:tutor_app/path/path_models.dart';

void main() {
  group('Path Word Stats Recording Logic', () {
    test('PathExercise provides wordIds for single-word and sentence exercises', () {
      const choiceEx = PathChoiceExercise(
        id: 'ex1',
        prompt: 'こんにちは',
        options: ['Hello', 'Goodbye', 'Thanks'],
        answerIndex: 0,
        wordIds: ['w_u2_l1_2'],
      );

      expect(choiceEx.wordIds, equals(['w_u2_l1_2']));
      expect(choiceEx.graded, isTrue);

      const sentenceEx = PathSentenceExercise(
        id: 'ex2',
        sentence: PathSentence(
          ja: 'こんにちは。',
          reading: 'こんにちは。',
          en: 'Hello.',
          wordIds: ['w1', 'w2'],
        ),
        tiles: ['こんにちは'],
        answer: ['こんにちは'],
        wordIds: ['w1', 'w2'],
      );

      expect(sentenceEx.wordIds, containsAll(['w1', 'w2']));
    });

    test('Fake store tracks word result calls', () {
      final recordedResults = <String, bool>{};

      void fakeRecordWordResult(String wordId, bool correct) {
        recordedResults[wordId] = correct;
      }

      const exercise = PathChoiceExercise(
        id: 'ex1',
        prompt: 'おはよう',
        options: ['Good morning', 'Good night'],
        answerIndex: 0,
        wordIds: ['w_u2_l1_1'],
      );

      // Simulate correct answer
      for (final id in exercise.wordIds) {
        fakeRecordWordResult(id, true);
      }
      expect(recordedResults['w_u2_l1_1'], isTrue);

      // Simulate wrong answer
      for (final id in exercise.wordIds) {
        fakeRecordWordResult(id, false);
      }
      expect(recordedResults['w_u2_l1_1'], isFalse);
    });
  });
}
