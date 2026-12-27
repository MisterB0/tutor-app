import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/lesson_builder.dart';
import 'package:tutor_app/path/path_models.dart';
import 'package:tutor_app/path/path_pace.dart';
import 'package:tutor_app/study/learning_language.dart';

void main() {
  final texts =
      jsonDecode(File(Curriculum.textsPath).readAsStringSync()) as Map;

  for (final language in LearningLanguage.values) {
    if (language.isJapanese) continue;
    test('the ${language.englishName} course builds exercises', () {
      final written = Curriculum.parse(
        File(Curriculum.assetFor(language)).readAsStringSync(),
        texts: Map<String, String>.from(texts['de'] as Map),
      );
      final course = pacePath(written);
      final lessons = course.nodes.where((node) => node.isLesson).toList();
      expect(lessons.length, greaterThanOrEqualTo(20));
      final kinds = <PathExerciseKind>{};
      for (final node in lessons) {
        final lesson = node.lesson!;
        final exercises = LessonBuilder.build(
          node: node,
          words: lesson.words,
          sentences: lesson.sentences,
          dialogue: lesson.dialogue,
          drills: lesson.drills,
          knownWords: course.allWords,
          listeningAvailable: true,
        );
        expect(exercises, isNotEmpty, reason: node.id);
        kinds.addAll(exercises.map((exercise) => exercise.kind));
      }
      expect(
        kinds,
        containsAll([PathExerciseKind.choice, PathExerciseKind.cloze]),
      );
    });
  }

  test('the Korean and Spanish courses are fully translated to English', () {
    final english = (texts['en'] as Map).keys.toSet();
    const shown = {'title', 'subtitle', 'explanation', 'meaning', 'en'};
    for (final language in [
      LearningLanguage.korean,
      LearningLanguage.spanish,
    ]) {
      final missing = <String>{};
      jsonDecode(
        File(Curriculum.assetFor(language)).readAsStringSync(),
        reviver: (key, value) {
          if (shown.contains(key) && !english.contains(value)) {
            missing.add('$value');
          }
          return value;
        },
      );
      expect(missing, isEmpty, reason: language.englishName);
    }
  });

  test('typing accepts Spanish without accents', () {
    final exercise = PathTypeExercise(
      id: 't',
      word: const PathWord(
        id: 'w',
        writing: 'adiós',
        reading: 'adiós',
        meaning: 'auf Wiedersehen',
      ),
    );
    expect(exercise.accepts('Adios'), isTrue);
    expect(exercise.accepts('adio'), isFalse);
  });
}
