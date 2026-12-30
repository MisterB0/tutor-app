// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/data/local_learning_store.dart';
import 'package:tutor_app/path/path_models.dart';
import 'package:tutor_app/screens/quiz_screen.dart';
import 'package:tutor_app/study/learning_language.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/widgets/expressive_components.dart';
import 'package:tutor_app/widgets/hangul_builder.dart';
import 'package:tutor_app/widgets/hangul_letter.dart';
import 'package:tutor_app/widgets/hangul_playground.dart';

void main() {
  // A cached asset would wait for the clock of the test before.
  setUp(rootBundle.clear);

  Future<void> show(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(393, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(body: child),
      ),
    );
    // The course is a real asset.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
  }

  Finder letter(String char) => find.byWidgetPredicate(
    (widget) => widget is HangulLetter && widget.letter == char,
  );

  group('playground', () {
    Future<void> type(WidgetTester tester, String letters) async {
      for (final char in letters.split('')) {
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is ExpressiveTile && w.semanticLabel == char,
          ),
        );
      }
      await tester.pump(const Duration(milliseconds: 300));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('joins letters and says what the word means', (tester) async {
      await show(
        tester,
        HangulPlayground(store: _FakeStore(), onOpenDictionary: () {}),
      );
      // A single letter already shows how it sounds.
      await type(tester, 'ㄱ');
      expect(find.text('g / k'), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await type(tester, 'ㅁㅜㄹ');
      expect(find.text('물'), findsOneWidget);
      expect(find.text('water'), findsOneWidget);
      // Only the dictionary knows this one.
      await tester.longPress(find.byIcon(Icons.backspace_outlined));
      await tester.pumpAndSettle();
      await type(tester, 'ㄴㅏㅁㅜ');
      expect(find.text('나'), findsOneWidget);
      expect(find.text('tree; wood'), findsOneWidget);
      await type(tester, 'ㄱㄱ');
      expect(find.text('namukg'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await type(tester, 'ㅇ');
      expect(find.text('namuk'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await type(tester, 'ㅋ');
      expect(find.text('tree; wood'), findsNothing);
      expect(
        find.textContaining('This word is not in the dictionary'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('puts a word with a meaning on a flashcard', (tester) async {
      final store = _FakeStore();
      String? opened;
      await show(
        tester,
        HangulPlayground(
          store: store,
          onOpenDictionary: () {},
          onOpenDeck: (id) => opened = id,
        ),
      );
      final add = find.byIcon(Icons.add_card_rounded);
      await type(tester, 'ㅋㅡ');
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Korean'), findsNothing);
      await tester.longPress(find.byIcon(Icons.backspace_outlined));
      await type(tester, 'ㅁㅜㄹ');
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Korean'));
      await tester.pumpAndSettle();
      expect(store.cards, [('deck', '물', 'mul\nwater')]);
      expect(find.text('Added 물 to Korean'), findsOneWidget);
      await tester.tap(find.text('Open deck'));
      expect(opened, 'deck');
    });

    testWidgets('fits a phone on its side', (tester) async {
      await show(
        tester,
        HangulPlayground(store: _FakeStore(), onOpenDictionary: () {}),
      );
      tester.view.physicalSize = const Size(800, 340);
      await tester.pumpAndSettle();
      await type(tester, 'ㅏ');
      expect(find.textContaining('silent ㅇ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('letters are dragged, tapped and swapped into place', (
    tester,
  ) async {
    String? built;
    await show(
      tester,
      HangulBuilder(
        word: '한국',
        checked: false,
        onChanged: (word) => built = word,
      ),
    );
    final places = find.byType(DragTarget<int>);
    Future<void> drag(String char, int place) async {
      final from = tester.getCenter(letter(char).first);
      // The letter hangs above the finger, and that is what has to hit.
      final to = tester.getCenter(places.at(place)) + const Offset(0, 21);
      await tester.dragFrom(from, to - from);
      await tester.pumpAndSettle();
    }

    // A vowel does not fit where a consonant goes.
    await drag('ㅏ', 0);
    expect(find.descendant(of: places.at(0), matching: letter('ㅏ')), findsNothing);
    // ㅎ ㅏ ㄴ / ㄱ ㅜ ㄱ, with ㅎ and ㄴ the wrong way round at first.
    await drag('ㄴ', 0);
    await drag('ㅏ', 1);
    await drag('ㅎ', 2);
    await drag('ㅜ', 4);
    await tester.tap(letter('ㄱ').first);
    await tester.pumpAndSettle();
    expect(built, isNull);
    await tester.tap(letter('ㄱ').last);
    await tester.pumpAndSettle();
    expect(built, '낳국');
    await drag('ㅎ', 0);
    expect(built, '한국');
    expect(tester.takeException(), isNull);
  });

  testWidgets('quizzes have a round of building words in Korean', (
    tester,
  ) async {
    LearningLanguage.current = LearningLanguage.korean;
    addTearDown(() => LearningLanguage.current = LearningLanguage.japanese);
    await show(tester, QuizScreen(store: _FakeStore(), onBack: () {}));
    // The wavy progress bar never rests.
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump(const Duration(milliseconds: 900));
    }

    await tester.tap(find.text('Build words'));
    // Two files are read, one after the other.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await settle();
    }
    expect(find.text('1 / 8'), findsOneWidget);

    for (var question = 1; question <= 8; question++) {
      // Tapping every letter fills all places, right or wrong.
      final tray = find.byType(Draggable<int>);
      final count = tray.evaluate().length;
      for (var i = 0; i < count; i++) {
        final open = find
            .byType(HangulLetter)
            .evaluate()
            .where(
              (e) => e.findAncestorWidgetOfExactType<DragTarget<int>>() == null,
            )
            .first;
        await tester.ensureVisible(find.byWidget(open.widget));
        await tester.tap(find.byWidget(open.widget));
        await settle();
      }
      await tester.tap(find.text('Check answer'));
      await settle();
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.text(question == 8 ? 'See results' : 'Next question'),
      );
      await settle();
    }
    expect(find.text('Next round'), findsOneWidget);
  });
}

class _FakeStore implements LocalLearningStore {
  @override
  Future<bool> hasDictionaryData() async => true;

  @override
  Future<List<Map<String, Object?>>> searchDictionary(
    String query, {
    int limit = 10,
  }) async => [
    {
      'kanji': ['나무'],
      'senses': [
        ['tree', 'wood'],
      ],
    },
  ];

  final cards = <(String, String, String)>[];

  @override
  Future<List<Map<String, Object?>>> getFlashcardSets() async => [
    {'id': 'deck', 'title': 'Korean', 'card_count': 0},
  ];

  @override
  Future<bool> addFlashcardToSet({
    required String setId,
    required String front,
    required String back,
  }) async {
    cards.add((setId, front, back));
    return true;
  }

  @override
  Future<List<Map<String, Object?>>> getQuizSets() async => [];

  @override
  Future<Map<String, PathWordStat>> getPathWordStats() async => {};

  @override
  Future<void> recordLearningActivity([DateTime? at]) async {}

  @override
  Future<void> addXp(int xp, [DateTime? at]) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
