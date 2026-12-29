import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tutor_app/data/local_learning_store.dart';
import 'package:tutor_app/kana/kana_data.dart';
import 'package:tutor_app/kana/kana_session.dart';
import 'package:tutor_app/kana/kana_strokes.dart';
import 'package:tutor_app/screens/kana_screen.dart';
import 'package:tutor_app/study/spaced_repetition.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/stroke_canvas.dart';

void main() {
  group('KanaData Integrity', () {
    test('contains all hiragana and katakana without duplicates', () {
      expect(KanaData.hiragana.length, equals(104));
      expect(KanaData.katakana.length, equals(104));
      expect(KanaData.all.length, equals(208));

      final charSet = <String>{};
      for (final k in KanaData.all) {
        expect(
          charSet.contains(k.char),
          isFalse,
          reason: 'Duplicate char ${k.char}',
        );
        charSet.add(k.char);
        expect(k.romaji, isNotEmpty);
        expect(k.rowId, isNotEmpty);
      }
    });

    test(
      'every row has characters in both scripts and an increasing order',
      () {
        for (final row in KanaData.rows) {
          final hiragana = KanaData.forRow(row.id, KanaScript.hiragana);
          final katakana = KanaData.forRow(row.id, KanaScript.katakana);
          expect(hiragana, isNotEmpty, reason: '${row.id} has no hiragana');
          expect(katakana, isNotEmpty, reason: '${row.id} has no katakana');
          expect(hiragana.length, katakana.length);
          for (var i = 1; i < hiragana.length; i++) {
            expect(hiragana[i].order, greaterThan(hiragana[i - 1].order));
          }
        }
      },
    );

    test('row filtering returns correct characters', () {
      final aHiragana = KanaData.forRow('a', KanaScript.hiragana);
      expect(aHiragana.map((k) => k.char), equals(['あ', 'い', 'う', 'え', 'お']));

      final kaKatakana = KanaData.forRow('ka', KanaScript.katakana);
      expect(kaKatakana.map((k) => k.char), equals(['カ', 'キ', 'ク', 'ケ', 'コ']));
    });

    test('findByChar resolves both scripts and unknown input', () {
      expect(KanaData.findByChar('ん')?.romaji, 'n');
      expect(KanaData.findByChar('ン')?.romaji, 'n');
      expect(KanaData.findByChar('x'), isNull);
    });
  });

  group('KanaSessionManager Unlocking Logic', () {
    test('a-row is always unlocked by default', () {
      final status = KanaSessionManager.computeUnlockStatus(
        script: KanaScript.hiragana,
        progressMap: const {},
      );

      expect(status.isRowUnlocked('a'), isTrue);
      expect(status.isRowUnlocked('ka'), isFalse);
      expect(status.masteredRatioPerRow['a'], 0.0);
    });

    test('ka-row unlocks when 80% (4/5) of a-row is mastered', () {
      final progress = <String, KanaProgress>{
        'あ-recognize': const KanaProgress(
          char: 'あ',
          mode: 'recognize',
          intervalDays: 1.5,
        ),
        'い-recognize': const KanaProgress(
          char: 'い',
          mode: 'recognize',
          intervalDays: 2.0,
        ),
        'う-recognize': const KanaProgress(
          char: 'う',
          mode: 'recognize',
          intervalDays: 1.0,
        ),
        'え-recognize': const KanaProgress(
          char: 'え',
          mode: 'recognize',
          intervalDays: 3.0,
        ),
      };

      final status = KanaSessionManager.computeUnlockStatus(
        script: KanaScript.hiragana,
        progressMap: progress,
      );

      expect(status.isRowUnlocked('a'), isTrue);
      expect(status.isRowUnlocked('ka'), isTrue);
      expect(status.isRowUnlocked('sa'), isFalse);
      expect(status.masteredRatioPerRow['a'], 0.8);
    });

    test('a locked row stops the unlock chain', () {
      // The ka-row is empty, but the ta-row is fully mastered. Without the
      // chain guard this would unlock the na-row even though ka stays locked.
      final progress = <String, KanaProgress>{
        for (final k in KanaData.forRow('ta', KanaScript.hiragana))
          '${k.char}-recognize': KanaProgress(
            char: k.char,
            mode: 'recognize',
            intervalDays: 4,
          ),
      };

      final status = KanaSessionManager.computeUnlockStatus(
        script: KanaScript.hiragana,
        progressMap: progress,
      );

      expect(status.isRowUnlocked('a'), isTrue);
      expect(status.isRowUnlocked('ka'), isFalse);
      expect(status.isRowUnlocked('na'), isFalse);
    });

    test('write-mode progress does not unlock rows', () {
      final progress = <String, KanaProgress>{
        for (final k in KanaData.forRow('a', KanaScript.hiragana))
          '${k.char}-write': KanaProgress(
            char: k.char,
            mode: 'write',
            intervalDays: 10,
          ),
      };

      final status = KanaSessionManager.computeUnlockStatus(
        script: KanaScript.hiragana,
        progressMap: progress,
      );

      expect(status.isRowUnlocked('ka'), isFalse);
    });
  });

  group('Kana writing ratings', () {
    test('maps drawing mistakes onto SM-2 ratings', () {
      expect(KanaSessionManager.writeRatingForErrors(0), ReviewRating.good);
      expect(KanaSessionManager.writeRatingForErrors(1), ReviewRating.hard);
      expect(KanaSessionManager.writeRatingForErrors(2), ReviewRating.again);
      expect(KanaSessionManager.writeRatingForErrors(9), ReviewRating.again);
    });
  });

  group('Kana Quiz Creation', () {
    test('creates four distinct options with the correct index', () {
      final items = KanaData.forRow('a', KanaScript.hiragana);
      final session = KanaSessionManager.createQuizSession(
        items: items,
        script: KanaScript.hiragana,
        unlockedRowIds: const {'a'},
        random: math.Random(7),
      );

      expect(session.length, equals(5));
      for (final s in session) {
        final q = s.question;
        expect(q.options.length, equals(4));
        expect(q.options.toSet().length, equals(4), reason: 'duplicate option');
        expect(q.correctIndex, inInclusiveRange(0, 3));

        final expected = q.type == KanaQuestionType.charToRomaji
            ? q.target.romaji
            : q.target.char;
        expect(q.options[q.correctIndex], expected);
      }
    });

    test(
      'generator produces every question type with character audio answers',
      () {
        final seen = <KanaQuestionType>{};
        for (var seed = 0; seed < 40; seed++) {
          final session = KanaSessionManager.createQuizSession(
            items: KanaData.hiragana,
            script: KanaScript.hiragana,
            unlockedRowIds: KanaData.rows.map((r) => r.id).toSet(),
            random: math.Random(seed),
          );
          for (final s in session) {
            seen.add(s.question.type);
            if (s.question.type == KanaQuestionType.audioToChar) {
              expect(
                s.question.options[s.question.correctIndex],
                s.question.target.char,
              );
            }
          }
          if (seen.length == KanaQuestionType.values.length) break;
        }

        expect(seen, containsAll(KanaQuestionType.values));
      },
    );
  });

  group('Stroke data', () {
    testWidgets('every kana can be written, voiced and combined too', (
      tester,
    ) async {
      await KanaStrokes.load();
      for (final kana in KanaData.all) {
        expect(KanaStrokes.hasStrokes(kana.char), isTrue, reason: kana.char);
      }
      int strokes(String char) => KanaStrokes.getParsedPaths(char).length;
      expect(strokes('が'), strokes('か') + 2);
      expect(strokes('ぱ'), strokes('は') + 1);
      expect(strokes('キャ'), strokes('キ') + strokes('ヤ'));
    });

    testWidgets('bundled strokes parse for the 92 basic kana', (tester) async {
      await KanaStrokes.load();
      for (final kana in KanaData.all.where((k) => k.order <= 46)) {
        expect(
          KanaStrokes.hasStrokes(kana.char),
          isTrue,
          reason: 'No stroke data for ${kana.char}',
        );
        expect(
          KanaStrokes.getParsedPaths(kana.char),
          isNotEmpty,
          reason: 'Stroke paths failed to parse for ${kana.char}',
        );
      }
    });

    testWidgets('StrokeCanvasPreview renders with a replay button', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: StrokeCanvasPreview(char: 'あ', size: 180)),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(StrokeCanvasPreview), findsOneWidget);
      expect(find.byTooltip('Replay stroke order'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('StrokeCanvasWriter reports skipped characters', (
      tester,
    ) async {
      int? errors;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: StrokeCanvasWriter(
                char: 'あ',
                size: 220,
                onCompleted: (value) => errors = value,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Skip'));
      await tester.pump();
      expect(errors, isNotNull);
      expect(errors!, greaterThanOrEqualTo(3));
      expect(find.text('Reset'), findsOneWidget);
    });
  });

  group('KanaScreen', () {
    testWidgets('overview renders in every theme', (tester) async {
      for (final id in AppThemeId.values) {
        for (final brightness in Brightness.values) {
          await _pumpKanaScreen(tester, theme: AppThemes.build(id, brightness));
          expect(find.text('Kana & Kanji'), findsOneWidget);
          expect(find.textContaining('A-Row'), findsOneWidget);
          expect(find.textContaining('Hiragana Mastery'), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: '${id.name} ${brightness.name}',
          );
        }
      }
    });

    testWidgets('a lesson from the path goes back to the path', (tester) async {
      var left = 0;
      await _pumpKanaScreen(tester, initialRowId: 'a', onBack: () => left++);
      await tester.tap(find.byTooltip('Back').first);
      await tester.pump(const Duration(milliseconds: 500));
      expect(left, 1);
    });

    testWidgets('practice action opens the quiz, not the lesson', (
      tester,
    ) async {
      await _pumpKanaScreen(tester);
      await tester.tap(find.byTooltip('Kana Practice'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.byType(StrokeCanvasPreview), findsNothing);
      expect(find.byType(GridView), findsOneWidget);
      expect(find.text('Kana Practice'), findsOneWidget);
    });

    testWidgets('an answer left behind does not move the next round', (
      tester,
    ) async {
      await _pumpKanaScreen(tester);
      Future<void> practice() async {
        await tester.tap(find.byTooltip('Kana Practice'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
      }

      await practice();
      await tester.tap(
        find
            .descendant(
              of: find.byType(GridView),
              matching: find.byType(Text),
            )
            .first,
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byTooltip('Back').first);
      await tester.pump(const Duration(milliseconds: 400));
      await practice();
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining(RegExp(r'^1 / ')), findsOneWidget);
    });

    testWidgets('write action opens the tracing canvas', (tester) async {
      await _pumpKanaScreen(tester);
      await tester.tap(find.byTooltip('Write'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      expect(find.byType(StrokeCanvasWriter), findsOneWidget);
      // The title sits in the middle of the screen, not of the space left over.
      expect(tester.getCenter(find.text('Write')).dx, closeTo(201, 0.5));
      expect(find.text('Skip'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('script toggle morphs the mastery card', (tester) async {
      await _pumpKanaScreen(tester);
      expect(find.textContaining('Hiragana Mastery'), findsOneWidget);

      await tester.tap(find.text('ア'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.textContaining('Katakana Mastery'), findsOneWidget);
      expect(find.textContaining('Hiragana Mastery'), findsNothing);

      await tester.tap(find.text('あ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.textContaining('Hiragana Mastery'), findsOneWidget);
      expect(find.textContaining('Katakana Mastery'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lesson ends on a finish page with stats', (tester) async {
      var activity = 0;
      await _pumpKanaScreen(tester, onRecordActivity: () => activity++);
      await tester.tap(find.textContaining('A-Row'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // First all characters at a glance.
      expect(find.text('あ'), findsWidgets);
      expect(find.text('お'), findsOneWidget);
      await tester.tap(find.text('Start'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(StrokeCanvasPreview), findsOneWidget);

      // The a-row has five characters; page through to the last one.
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byTooltip('Lesson'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.byTooltip('Write'), findsNothing);
      await tester.tap(find.text('Write'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));

      // Writing is part of the lesson. A skipped character comes back until
      // its third try.
      var tries = 0;
      while (find.text('Skip').evaluate().isNotEmpty && tries < 30) {
        await tester.ensureVisible(find.text('Skip'));
        await tester.pump();
        await tester.tap(find.text('Skip'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pump(const Duration(milliseconds: 800));
        tries++;
      }
      expect(tries, 15);
      await tester.pump(const Duration(milliseconds: 1200));

      await KanaStrokes.load();
      final row = KanaData.forRow('a', KanaScript.hiragana);
      final strokes = row.fold<int>(
        0,
        (sum, kana) => sum + KanaStrokes.getParsedPaths(kana.char).length,
      );

      expect(find.text('Lesson Complete'), findsNWidgets(2));
      expect(find.textContaining('A-Row'), findsOneWidget);
      expect(find.text('Characters'), findsOneWidget);
      expect(find.text('Strokes'), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('${row.length}'), findsOneWidget);
      expect(find.text('$strokes'), findsOneWidget);
      expect(find.text('Kana Practice'), findsOneWidget);
      expect(find.text('Write'), findsOneWidget);
      expect(activity, equals(1));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Back to Overview'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Kana & Kanji'), findsOneWidget);
    });
  });
}

Future<void> _pumpKanaScreen(
  WidgetTester tester, {
  ThemeData? theme,
  VoidCallback? onRecordActivity,
  VoidCallback? onBack,
  String? initialRowId,
}) async {
  await tester.binding.setSurfaceSize(const Size(402, 874));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: KanaScreen(
        store: _FakeKanaStore(),
        onBack: onBack ?? () {},
        initialRowId: initialRowId,
        onRecordActivity: onRecordActivity ?? () {},
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 900));
}

/// Only the kana progress API is implemented; everything else throws if the
/// screen ever touches it.
class _FakeKanaStore implements LocalLearningStore {
  @override
  Future<Map<String, KanaProgress>> getKanaProgress({String? mode}) async => {
    for (final entry in _progress.entries)
      if (mode == null || entry.value.mode == mode) entry.key: entry.value,
  };

  @override
  Future<int> getDueKanaCount({
    String? mode,
    List<String>? chars,
    DateTime? now,
  }) async => 0;

  @override
  Future<void> saveKanaReview({
    required String char,
    required String mode,
    required ReviewRating rating,
    DateTime? now,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  final Map<String, KanaProgress> _progress = {};
}
