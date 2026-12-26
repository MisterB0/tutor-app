import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/path/curriculum.dart';
import 'package:tutor_app/path/path_models.dart';
import 'package:tutor_app/path/path_progress.dart';
import 'package:tutor_app/path/path_settings.dart';
import 'package:tutor_app/screens/path_screen.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/mode_toggle.dart';
import 'package:tutor_app/widgets/path_node.dart';

PathCurriculum _curriculum() =>
    Curriculum.parse(File(Curriculum.assetPath).readAsStringSync());

Widget _wrap(Widget child, {AppThemeId theme = AppThemeId.sakura}) {
  return MaterialApp(
    theme: AppThemes.build(theme, Brightness.light),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: Scaffold(body: child),
      ),
    ),
  );
}

PathScreen _screen(
  PathCurriculum curriculum,
  PathSnapshot snapshot, {
  void Function(PathNode node)? onStartKana,
  void Function(PathNode node)? onStartLesson,
  bool personalizationOff = false,
  bool preparingNext = false,
  PathPreparation Function(PathNode node)? preparationOf,
}) {
  return PathScreen(
    curriculum: curriculum,
    snapshot: snapshot,
    onStartKana: onStartKana ?? (_) {},
    onStartLesson: onStartLesson,
    showPersonalizationOff: personalizationOff,
    preparingNext: preparingNext,
    preparationOf: preparationOf,
  );
}

void main() {
  late PathCurriculum curriculum;

  setUpAll(() {
    curriculum = _curriculum();
  });

  testWidgets('shows unit headers, the current node and its start bubble', (
    tester,
  ) async {
    final snapshot = PathProgress.build(
      curriculum: curriculum,
      progress: const {},
    );
    await tester.pumpWidget(_wrap(_screen(curriculum, snapshot)));
    await tester.pump();

    expect(find.text('Your path'), findsOneWidget);
    expect(find.text('Hiragana'), findsOneWidget);
    expect(find.text('UNIT 1'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('0/100'), findsOneWidget);
    expect(find.text('0 of 100 steps complete'), findsOneWidget);
    expect(find.byType(PathNodeButton), findsWidgets);
  });

  testWidgets('finished lessons show stars and open the next node', (
    tester,
  ) async {
    final progress = <String, PathLessonProgress>{
      for (final node in curriculum.nodes.where((node) => node.unitId == 'u1'))
        node.id: PathLessonProgress(lessonId: node.id, status: 'done'),
      'u2_l1': const PathLessonProgress(
        lessonId: 'u2_l1',
        status: 'done',
        stars: 2,
      ),
    };
    final snapshot = PathProgress.build(
      curriculum: curriculum,
      progress: progress,
    );
    await tester.pumpWidget(_wrap(_screen(curriculum, snapshot)));
    await tester.pump();

    expect(find.bySemanticsLabel('Hallo und Tschüss, done, 2 stars'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Danke und Entschuldigung, current'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Wie geht es dir?, locked'),
      findsOneWidget,
    );
  });

  testWidgets('tapping a locked node explains how to unlock it', (
    tester,
  ) async {
    final snapshot = PathProgress.build(
      curriculum: curriculum,
      progress: const {},
    );
    await tester.pumpWidget(_wrap(_screen(curriculum, snapshot)));
    await tester.pump();

    final locked = find.bySemanticsLabel('Im Alltag, locked');
    await tester.ensureVisible(locked);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 100));
    await tester.pump();
    await tester.tap(locked);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Locked'), findsOneWidget);
    expect(find.text('Finish the previous lesson first.'), findsOneWidget);
    expect(find.text('Got it'), findsOneWidget);
  });

  testWidgets('current kana node opens the Kana trainer', (tester) async {
    PathNode? opened;
    final snapshot = PathProgress.build(
      curriculum: curriculum,
      progress: const {},
    );
    await tester.pumpWidget(
      _wrap(_screen(curriculum, snapshot, onStartKana: (node) => opened = node)),
    );
    await tester.pump();

    await tester.tap(
      find.bySemanticsLabel('A-Reihe, current, 0 percent mastered'),
    );
    await tester.pump();

    expect(opened?.id, 'u1_kana_a');
    expect(opened?.kanaRowId, 'a');
    expect(opened?.kanaScript, 'hiragana');
  });

  testWidgets('lesson preview lists words and starts the lesson', (
    tester,
  ) async {
    final progress = <String, PathLessonProgress>{
      for (final node in curriculum.nodes.where((node) => node.unitId == 'u1'))
        node.id: PathLessonProgress(lessonId: node.id, status: 'done'),
    };
    final snapshot = PathProgress.build(
      curriculum: curriculum,
      progress: progress,
    );
    PathNode? started;
    await tester.pumpWidget(
      _wrap(
        _screen(
          curriculum,
          snapshot,
          onStartLesson: (node) => started = node,
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.bySemanticsLabel('Hallo und Tschüss, current'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Words'), findsOneWidget);
    expect(find.text('Grammar'), findsOneWidget);
    expect(find.text('Start lesson'), findsOneWidget);

    await tester.tap(find.text('Start lesson'));
    await tester.pump();
    expect(started?.id, 'u2_l1');
  });

  testWidgets('personalization chip is subtle and only shown when off', (
    tester,
  ) async {
    final snapshot = PathProgress.build(
      curriculum: curriculum,
      progress: const {},
    );
    await tester.pumpWidget(
      _wrap(_screen(curriculum, snapshot, personalizationOff: true)),
    );
    await tester.pump();
    expect(find.text('Personalization is off'), findsOneWidget);

    await tester.pumpWidget(_wrap(_screen(curriculum, snapshot)));
    await tester.pump();
    expect(find.text('Personalization is off'), findsNothing);
  });

  testWidgets('a finished node morphs instead of being rebuilt', (
    tester,
  ) async {
    Widget page(Set<String> done) => MaterialApp(
      theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
      home: Scaffold(
        body: _screen(
          curriculum,
          PathProgress.build(
            curriculum: curriculum,
            progress: {
              for (final id in done)
                id: PathLessonProgress(lessonId: id, status: 'done', stars: 3),
            },
          ),
        ),
      ),
    );
    final first = find.byKey(const ValueKey('u1_kana_a'));
    // The progress wave never stops, so wait for fixed times.
    bool scaling() => tester
        .widgetList<ScaleTransition>(
          find.descendant(of: first, matching: find.byType(ScaleTransition)),
        )
        .any((transition) => transition.scale.value != 1);
    await tester.pumpWidget(page({}));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(scaling(), isFalse);
    final before = tester.element(
      find.descendant(of: first, matching: find.byType(PathNodeButton)),
    );
    await tester.pumpWidget(page({'u1_kana_a'}));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(scaling(), isTrue);
    expect(
      tester.element(
        find.descendant(of: first, matching: find.byType(PathNodeButton)),
      ),
      same(before),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(scaling(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nodes and sheets show how far a lesson is', (tester) async {
    final snapshot = PathProgress.build(
      curriculum: curriculum,
      progress: {
        for (final node in curriculum.nodes.where((n) => n.unitId == 'u1'))
          node.id: PathLessonProgress(lessonId: node.id, status: 'done'),
      },
    );
    await tester.pumpWidget(
      _wrap(
        _screen(
          curriculum,
          snapshot,
          preparationOf: (node) => switch (node.id) {
            'u2_l1' => PathPreparation.ready,
            'u2_l2' => PathPreparation.writing,
            'u2_l3' => PathPreparation.waiting,
            // Finished nodes show their stars, not this.
            'u1_kana_a' => PathPreparation.ready,
            _ => PathPreparation.none,
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PathNodeButton),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.bySemanticsLabel(
        'Hallo und Tschüss, current, Personal sentences are ready',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Personal sentences are ready'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel(
        'Danke und Entschuldigung, locked, '
        'Personal sentences are being written',
      ),
    );
    // The sheet is outside the reduced-motion wrapper, so its sign breathes.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Personal sentences are being written'), findsOneWidget);
  });

  testWidgets('a lesson in preparation shows a quiet chip', (tester) async {
    final snapshot = PathProgress.build(
      curriculum: curriculum,
      progress: const {},
    );
    await tester.pumpWidget(
      _wrap(_screen(curriculum, snapshot, preparingNext: true)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Preparing the next lesson'), findsOneWidget);

    await tester.pumpWidget(_wrap(_screen(curriculum, snapshot)));
    await tester.pump();
    expect(find.text('Preparing the next lesson'), findsNothing);
  });

  testWidgets('mode toggle reports the selected mode', (tester) async {
    final selected = <HomeMode>[];
    await tester.pumpWidget(
      _wrap(
        Center(
          child: ModeToggle(
            mode: HomeMode.chat,
            onChanged: selected.add,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Path'));
    await tester.pump();
    expect(selected, [HomeMode.path]);

    await tester.tap(find.text('Chat'));
    await tester.pump();
    expect(selected, [HomeMode.path, HomeMode.chat]);
  });
}
