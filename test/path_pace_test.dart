import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/kana/kana_data.dart';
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
    // Up to three rows and their review.
    expect(kana.every((unit) => unit.nodes.length <= 4), isTrue);
    expect(paced.units[0].title, 'Hiragana 1');
    expect(paced.units[1].title, 'Hallo und Tschüss');
    expect(paced.units[2].title, 'Hiragana 2');
    expect(
      paced.nodes.where((node) => node.isKana && !node.isKanaReview).length,
      written.nodes.where((node) => node.isKana).length,
    );
    final review = paced.nodeById('u1_k1_r')!;
    expect(review.kanaRowId, 'a,ka,sa');
    expect(KanaData.forRow(review.kanaRowId!, KanaScript.hiragana).length, 15);
  });

  test('a learner past a kana unit does not get its new review', () {
    expect(passedKanaReviews(paced, {}), isEmpty);
    expect(
      passedKanaReviews(paced, {'u1_kana_a', 'u1_kana_ka', 'u1_kana_sa'}),
      ['u1_k1_r'],
    );
    expect(passedKanaReviews(paced, {'u2_l1'}), ['u1_k1_r']);
  });

  test('every new word is asked right after it is shown', () {
    final node = paced.nodeById('u2_l1')!;
    final exercises = LessonBuilder.build(
      node: node,
      words: paced.wordsFor(node),
      sentences: paced.sentencesFor(node),
      dialogue: const [],
      knownWords: paced.distractorWordsFor(node),
      listeningAvailable: false,
    );
    for (var i = 0; i < 2; i++) {
      final card = exercises[i * 2] as PathWordCardsExercise;
      final question = exercises[i * 2 + 1] as PathChoiceExercise;
      expect(question.wordIds, [card.words.single.id]);
    }
  });

  test('the reading of a gap sentence does not contain the answer', () {
    const exercise = PathClozeExercise(
      id: 'c',
      sentence: PathSentence(
        ja: 'わたしは せんせいです。',
        reading: 'わたしは せんせいです',
        en: 'I am a teacher.',
        wordIds: [],
      ),
      display: '＿＿は せんせいです。',
      options: ['わたし'],
      answerIndex: 0,
      wordIds: [],
    );
    expect(exercise.blankedReading, '＿＿は せんせいです');
  });

  test('every lesson has a sentence to build from blocks', () {
    for (final node in paced.nodes.where((node) => node.isLesson)) {
      expect(
        paced.sentencesFor(node).any((s) => s.ja.trim().contains(' ')),
        isTrue,
        reason: node.id,
      );
    }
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
