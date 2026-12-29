import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/data/local_learning_store.dart';
import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/lesson_builder.dart';
import 'package:tutor_app/path/path_pace.dart';
import 'package:tutor_app/screens/lesson_screen.dart';
import 'package:tutor_app/theme/app_theme.dart';

class _FakeStore implements LocalLearningStore {
  _FakeStore(this.session);

  Map<String, dynamic>? session;

  @override
  Future<String?> getSetting(String key) async => null;

  @override
  Future<Map<String, String>> getSettings(Iterable<String> keys) async => {};

  @override
  Future<Map<String, dynamic>?> getPathSession(String lessonId) async =>
      session;

  @override
  Future<void> savePathSession(
    String lessonId,
    Map<String, dynamic> session,
  ) async => this.session = session;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final curriculum = pacePath(
    Curriculum.parse(File(Curriculum.assetPath).readAsStringSync()),
  );
  final node = curriculum.nodeById('u2_l1')!;
  final ids = [
    for (final exercise in LessonBuilder.build(
      node: node,
      words: curriculum.wordsFor(node),
      sentences: curriculum.sentencesFor(node),
      dialogue: curriculum.dialogueFor(node),
      drills: curriculum.drillsFor(node),
      knownWords: curriculum.distractorWordsFor(node),
      listeningAvailable: true,
      speakingAvailable: true,
    ))
      exercise.id,
  ];

  Future<_FakeStore> resume(
    WidgetTester tester,
    Map<String, dynamic> session,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = _FakeStore({'attemptCount': 0, ...session});
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(420, 1400),
            disableAnimations: true,
          ),
          child: LessonScreen(
            node: node,
            curriculum: curriculum,
            store: store,
            onBack: () {},
            onRecordActivity: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return store;
  }

  testWidgets('a lesson continued later still knows its mistakes', (
    tester,
  ) async {
    // The first step only introduces a word, so Next leads on at once.
    final store = await resume(tester, {
      'currentIndex': 0,
      'exerciseId': ids.first,
      'mistakes': 2,
      'totalMistakes': 3,
      'missedWords': ['w_u2_l1_1'],
      'repeats': [ids[2], ids[3]],
    });
    await tester.tap(find.byType(FilledButton).last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.session!['currentIndex'], 1);
    expect(store.session!['mistakes'], 2);
    expect(store.session!['totalMistakes'], 3);
    expect(store.session!['missedWords'], ['w_u2_l1_1']);
    expect(store.session!['repeats'], [ids[2], ids[3]]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the round of repeats goes on where it stopped', (tester) async {
    await resume(tester, {
      'currentIndex': ids.length + 1,
      'repeatStart': ids.length,
      'exerciseId': ids[3],
      'mistakes': 2,
      'repeats': [ids[2], ids[3]],
    });
    final state = tester.state(find.byType(LessonScreen)) as dynamic;
    expect(state.debugPlace, (ids.length + 1, ids.length + 2));
  });
}
