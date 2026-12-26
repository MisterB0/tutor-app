import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/lesson_builder.dart';
import 'package:tutor_app/path/path_models.dart';
import 'package:tutor_app/path/path_pace.dart';

void main() {
  final written = Curriculum.parse(
    File(Curriculum.assetPath).readAsStringSync(),
  );
  final paced = pacePath(written);

  test('a lesson teaches two words and every word is still taught once', () {
    final taught = [
      for (final node in paced.nodes) ...?node.lesson?.words,
    ];
    for (final node in paced.nodes) {
      expect(node.lesson?.words.length ?? 0, lessThanOrEqualTo(2));
    }
    expect(
      taught.map((word) => word.id).toSet(),
      written.allWords.map((word) => word.id).toSet(),
    );
    expect(taught.length, written.allWords.length);
    expect(
      paced.nodes.map((node) => node.id).toSet().length,
      paced.nodes.length,
    );
  });

  test('kana comes in short units between the word units', () {
    final kana = [
      for (final unit in paced.units)
        if (unit.nodes.first.isKana) unit,
    ];
    expect(kana.length, 18);
    expect(kana.every((unit) => unit.nodes.length <= 3), isTrue);
    expect(paced.units[0].title, 'Hiragana 1');
    expect(paced.units[1].title, 'Hallo und Tschüss');
    expect(paced.units[2].title, 'Hiragana 2');
    expect(
      paced.nodes.where((node) => node.isKana).length,
      written.nodes.where((node) => node.isKana).length,
    );
  });

  test('the first lesson already has questions with wrong answers', () {
    final node = paced.lessonById('u2_l1') == null
        ? null
        : paced.nodeById('u2_l1')!;
    final exercises = LessonBuilder.build(
      node: node!,
      words: paced.wordsFor(node),
      sentences: paced.sentencesFor(node),
      dialogue: paced.dialogueFor(node),
      knownWords: paced.distractorWordsFor(node),
      listeningAvailable: true,
    );
    expect(exercises.whereType<PathChoiceExercise>(), isNotEmpty);
    expect(exercises.whereType<PathListenExercise>(), isNotEmpty);
    expect(exercises.first, isA<PathWordCardsExercise>());
  });

  test('a finished written lesson covers all its parts', () {
    expect(pacedIds(written, 'u2_l1'), [
      'u2_l1',
      'u2_l1_2',
      'u2_l1_3',
      'u2_l1_r',
    ]);
    expect(pacedIds(written, 'u1_kana_a'), ['u1_kana_a']);
    final review = paced.nodeById('u2_l1_r')!;
    expect(review.kind, PathNodeKind.review);
    expect(paced.wordsFor(review).length, 6);
  });
}
