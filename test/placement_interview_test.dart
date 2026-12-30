import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/path_generator.dart';
import 'package:tutor_app/path/path_models.dart';
import 'package:tutor_app/path/path_order.dart';
import 'package:tutor_app/path/placement.dart';
import 'package:tutor_app/path/placement_interview.dart';
import 'package:tutor_app/screens/placement_chat_screen.dart';
import 'package:tutor_app/study/learning_language.dart';
import 'package:tutor_app/theme/app_theme.dart';

/// Answers requests in order. An Exception in the list is thrown.
class _FakeTutor {
  final List<Object> replies = [];
  final List<String> prompts = [];
  final List<String> systemPrompts = [];

  Future<String> ask({
    required String systemPrompt,
    required String prompt,
    void Function(String text)? onText,
  }) async {
    systemPrompts.add(systemPrompt);
    prompts.add(prompt);
    final reply = replies.isEmpty
        ? 'Question ${prompts.length}?'
        : replies.removeAt(0);
    if (reply is Exception) throw reply;
    onText?.call('$reply');
    return '$reply';
  }
}

void main() {
  late PathCurriculum curriculum;
  setUpAll(() {
    curriculum = Curriculum.parse(
      File(Curriculum.assetPath).readAsStringSync(),
    );
  });

  PlacementResult resultFrom(Map<String, dynamic> json) =>
      PlacementInterview.resultFrom(curriculum, json);

  test('the chat ends with the path already in order', () async {
    final tutor = _FakeTutor()
      ..replies.addAll([
        'Why?',
        'What do you know?',
        'And?',
        '{"goal":"travel to Japan","interests":["travel"]}',
        '{"order":["u15","u16"]}',
      ]);
    final interview = PlacementInterview(
      curriculum: curriculum,
      language: 'English',
      ask: tutor.ask,
    );
    await interview.start();
    await interview.answer('a trip');
    await interview.answer('Nothing yet');
    await interview.finish();
    expect(interview.result!.order, ['u15', 'u16']);
    expect(tutor.prompts.last, contains('travel to Japan'));
    interview.dispose();
  });

  group('courses without kana', () {
    for (final learning in LearningLanguage.values) {
      if (learning.isJapanese) continue;
      late PathCurriculum course;
      setUp(() {
        course = Curriculum.parse(
          File(Curriculum.assetFor(learning)).readAsStringSync(),
        );
      });

      test('${learning.englishName} can be placed by test and chat', () {
        final questions = Placement.questions(course);
        expect(questions.length, 8);
        for (final question in questions) {
          expect(question.options.toSet().length, 4);
        }
        PlacementResult tested(int correct) => Placement.result(
          curriculum: course,
          selfLevel: PlacementLevel.basics,
          interests: const [],
          correct: correct,
          total: 8,
        );
        expect(tested(0).startUnit.order, 1);
        expect(tested(8).startUnit.order, 8);
        expect(tested(8).level, PlacementLevel.advanced);

        final checks = PlacementInterview.checksFor(course);
        expect(checks.map((check) => check.unit.order), [2, 5, 8, 11]);
        // Knowing every asked word does not lead into the travel topics.
        final all = PlacementInterview.resultFrom(course, {
          'known_words': [for (final check in checks) check.word.writing],
        });
        expect(all.startUnit.order, 12);
        final known = PlacementInterview.resultFrom(course, {
          'known_words': [checks[1].word.writing],
        });
        expect(known.startUnit.order, 6);
      });

      test(
        'the ${learning.englishName} chat asks about that language',
        () async {
          final tutor = _FakeTutor();
          final interview = PlacementInterview(
            curriculum: course,
            language: 'English',
            learning: learning,
            ask: tutor.ask,
          );
          await interview.start();
          await interview.answer('travel');
          expect(tutor.prompts.first, contains(learning.englishName));
          for (final text in [...tutor.prompts, ...tutor.systemPrompts]) {
            expect(text, isNot(contains('Japanese')));
            expect(text, isNot(contains('hiragana')));
          }
          interview.dispose();
        },
      );

      test('the ${learning.englishName} chat ends with the topics', () async {
        final tutor = _FakeTutor();
        final interview = PlacementInterview(
          curriculum: course,
          language: 'English',
          learning: learning,
          ask: tutor.ask,
        );
        await interview.start();
        await interview.answer('travel');
        // The second button: knows a little.
        await interview.answer(interview.choices[1]);
        for (var check = 0; check < 3; check++) {
          await interview.answer('I don’t know');
        }
        expect(interview.choices, isEmpty);
        expect(tutor.prompts.last, contains('topics'));
        interview.dispose();
      });
    }
  });

  group('starting point', () {
    String start(Map<String, dynamic> json) => resultFrom(json).startUnit.id;

    test('is the first unit the learner does not know', () {
      final words = [
        for (final check in PlacementInterview.checksFor(curriculum))
          check.word.writing,
      ];
      expect(
        PlacementInterview.checksFor(curriculum).map((check) => check.unit.id),
        ['u3', 'u6', 'u8'],
      );
      expect(start({'hiragana': 'some', 'known_words': words}), 'u1');
      expect(start({'hiragana': 'all'}), 'u2');
      expect(
        start({
          'hiragana': 'all',
          'known_words': ['ねこ'],
        }),
        'u2',
      );
      final one = {'hiragana': 'all', 'known_words': words.take(1).toList()};
      expect(start({...one, 'katakana': 'some'}), 'u4');
      expect(start({...one, 'katakana': 'all'}), 'u5');
      expect(
        start({
          ...one,
          'katakana': 'all',
          'known_words': [words[1]],
        }),
        'u7',
      );
    });

    test('counts what the learner says about their level', () {
      final korean = Curriculum.parse(
        File('assets/path/curriculum_ko.json').readAsStringSync(),
      );
      List<String> ahead(
        PathCurriculum course,
        Map<String, dynamic> json, {
        Map<String, String> answers = const {},
        String said = '',
      }) => [
        for (final unit in unitsAhead(
          course,
          PlacementInterview.resultFrom(
            course,
            json,
            answers: answers,
            said: said,
          ),
        ))
          unit.id,
      ];
      const trip = 'Ich will nach Korea reisen';
      // The summary forgot the trip, the learner's own words still have it.
      expect(ahead(korean, {'level': 'advanced'}, said: trip).take(2), [
        'ko13',
        'ko14',
      ]);
      expect(ahead(korean, {'level': 'none'}, said: trip).take(3), [
        'ko1',
        'ko2',
        'ko7',
      ]);
      // A wrong answer limits the claim, but not back to the greetings.
      expect(
        ahead(korean, {'level': 'advanced'}, answers: {'가족': 'Hund'}).first,
        'ko3',
      );
      // The model may name the word by its reading.
      expect(
        ahead(
          korean,
          {
            'level': 'some',
            'known_words': ['Gajok'],
          },
          answers: {'가족': 'Familie'},
        ).first,
        'ko6',
      );
      // Only the sound says nothing about the meaning, also not a wrong one.
      const sound = {'가족': 'gajok'};
      final heard = {
        'known_words': ['gajok'],
      };
      expect(
        ahead(korean, {...heard, 'level': 'some'}, answers: sound).first,
        'ko3',
      );
      expect(
        ahead(korean, {...heard, 'level': 'advanced'}, answers: sound).first,
        'ko8',
      );
      expect(start({'level': 'advanced'}), 'u7');
      expect(start({'level': 'advanced', 'hiragana': 'some'}), 'u1');
    });

    test('ends at the last unit', () {
      final result = resultFrom({
        'hiragana': 'ALL',
        'katakana': 'all',
        'known_words': [
          for (final check in PlacementInterview.checksFor(curriculum))
            check.word.writing,
        ],
      });
      // The first topic unit, which the interview does not test.
      expect(result.startUnit.id, 'u9');
      expect(result.level, PlacementLevel.advanced);
    });

    test('is the beginning when the summary is empty or odd', () {
      for (final json in <Map<String, dynamic>>[
        {},
        {'hiragana': 3, 'known_words': 'わたし', 'interests': 'food', 'goal': 1},
        {
          'hiragana': 'yes',
          'known_words': [null, 7],
        },
      ]) {
        final result = resultFrom(json);
        expect(result.startUnit.id, 'u1');
        expect(result.level, PlacementLevel.beginner);
        expect(result.interests, isEmpty);
      }
    });

    test('keeps interests and notes short and safe to store', () {
      final result = resultFrom({
        'interests': ['food, drinks', '', 'a', 'b', 'c', 'd', 'e'],
        'goal': 'watch anime\nwithout subtitles',
        'difficulties': 'x' * 500,
        'learning_style': 'examples',
      });
      expect(result.interests, hasLength(5));
      expect(result.interests.every((topic) => !topic.contains(',')), isTrue);
      expect(result.goal, 'watch anime without subtitles');
      expect(result.notes.length, lessThan(260));
      expect(result.notes, contains('examples'));
    });

    test('the notes reach the lesson prompt', () {
      final prompt = PathGenerator.buildPrompt(
        PathLessonRequest.compose(
          curriculum: curriculum,
          node: curriculum.nodeById('u3_l1')!,
          wordStats: const {},
          now: DateTime(2026, 12, 24),
          notes: 'Finds difficult: particles',
        ),
      );
      expect(prompt, contains('Finds difficult: particles'));
    });
  });

  group('interview', () {
    late _FakeTutor tutor;
    late PlacementInterview interview;
    setUp(() {
      tutor = _FakeTutor();
      interview = PlacementInterview(
        curriculum: curriculum,
        language: 'German',
        ask: tutor.ask,
      );
    });

    test('carries every answer and ends with a result', () async {
      await interview.start();
      expect(interview.phase, InterviewPhase.waiting);
      expect(tutor.systemPrompts.first, contains('German'));
      await interview.answer('a trip');
      expect(tutor.prompts.last, contains('Learner: a trip'));
      expect(interview.messages.last.text, endsWith('Katakana?'));
      await interview.answer('I can read Hiragana');
      // The check words are asked without the model, the first one rightly
      // answered, the others not.
      final asked = tutor.prompts.length;
      expect(interview.messages.last.text, contains('わたし'));
      expect(interview.choices, hasLength(4));
      await interview.answer('I');
      expect(interview.messages.last.text, startsWith('Right!'));
      await interview.answer('I don’t know');
      expect(interview.messages.last.text, contains('means “'));
      expect(tutor.prompts, hasLength(asked));
      await interview.answer('I don’t know');
      expect(interview.choices, isEmpty);
      expect(tutor.prompts.last, contains('which topics'.substring(6)));
      tutor.replies.add('{"hiragana":"none"}');
      await interview.answer('food');
      expect(interview.phase, InterviewPhase.finished);
      // The buttons count, not the summary: Hiragana is known.
      expect(interview.result!.startUnit.id, 'u4');
      expect(interview.progress, 1);
    });

    test('does not test someone who knows nothing yet', () async {
      await interview.start();
      await interview.answer('a trip');
      await interview.answer('Nothing yet');
      for (final text in ['food', 'kanji', 'examples']) {
        expect(interview.choices, isEmpty);
        await interview.answer(text);
      }
      expect(tutor.prompts.last, contains('topics'));
      tutor.replies.add('{"hiragana":"all"}');
      await interview.answer('travel');
      expect(interview.result!.startUnit.id, 'u1');
    });

    test('cleans up the role name and markdown', () async {
      tutor.replies.add('Tutor: **Hallo!** Warum Japanisch?');
      await interview.start();
      expect(interview.messages.single.text, 'Hallo! Warum Japanisch?');
    });

    test('can be ended early, but not before two answers', () async {
      await interview.start();
      await interview.answer('one');
      expect(interview.canFinish, isFalse);
      await interview.answer('two');
      expect(interview.canFinish, isTrue);
      tutor.replies.add('{}');
      await interview.finish();
      expect(interview.result!.startUnit.id, 'u1');
    });

    test('a failed question is repeated without losing answers', () async {
      await interview.start();
      tutor.replies.add(Exception('out of memory'));
      await interview.answer('kept');
      expect(interview.phase, InterviewPhase.failed);
      await interview.retry();
      expect(interview.phase, InterviewPhase.waiting);
      expect(interview.answers, 1);
      expect(tutor.prompts.last, contains('Learner: kept'));
    });

    test('a broken summary gets one repair and can be retried', () async {
      await interview.start();
      await interview.answer('one');
      await interview.answer('two');
      tutor.replies.addAll(['no JSON', 'still none']);
      await interview.finish();
      expect(interview.phase, InterviewPhase.failed);
      tutor.replies.addAll(['no JSON', '{}']);
      await interview.retry();
      expect(interview.result!.startUnit.id, 'u1');
    });
  });

  group('placement chat', () {
    Widget app(
      _FakeTutor tutor, {
      ValueChanged<PlacementResult>? onCompleted,
      VoidCallback? onQuick,
      double textScale = 1,
      Size size = const Size(402, 860),
    }) => MaterialApp(
      theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          disableAnimations: true,
          textScaler: TextScaler.linear(textScale),
        ),
        child: PlacementChatScreen(
          curriculum: curriculum,
          ask: tutor.ask,
          onCompleted: onCompleted ?? (_) {},
          onUseQuickTest: onQuick ?? () {},
          onBack: () {},
        ),
      ),
    );

    testWidgets('leads from the first question to the path', (tester) async {
      final tutor = _FakeTutor();
      PlacementResult? done;
      await tester.pumpWidget(app(tutor, onCompleted: (r) => done = r));
      await tester.pumpAndSettle();
      expect(find.text('Question 1?'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Hallo');
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('I can read Hiragana'));
      await tester.pumpAndSettle();
      tutor.replies.add('{}');
      await tester.tap(find.text('Finish now'));
      await tester.pumpAndSettle();
      expect(find.text('Unit 2: Begrüßungen'), findsOneWidget);
      await tester.tap(find.text('Start my path'));
      expect(done?.startUnit.id, 'u2');
    });

    testWidgets('offers the quick test at the start and after an error', (
      tester,
    ) async {
      final tutor = _FakeTutor()..replies.add(Exception('no model'));
      var quick = 0;
      await tester.pumpWidget(app(tutor, onQuick: () => quick++));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      await tester.tap(find.text('Take the quick test instead'));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Question 2?'), findsOneWidget);
      await tester.tap(find.text('Take the quick test instead'));
      expect(quick, 2);
    });

    testWidgets('fits a small screen with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final tutor = _FakeTutor()..replies.add('Lange Frage ' * 30);
      await tester.pumpWidget(
        app(tutor, textScale: 2, size: const Size(320, 560)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
