// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/data/local_learning_store.dart';
import 'package:tutor_app/theme/app_theme.dart';
import 'package:tutor_app/util/streak_stats.dart';
import 'package:tutor_app/widgets/xp_earned_card.dart';

class _FakeStore implements LocalLearningStore {
  _FakeStore(this.settings, this.today);

  final Map<String, String> settings;
  final int today;

  @override
  Future<String?> getSetting(String key) async => settings[key];

  @override
  Future<Map<String, int>> xpDays() async => {
    streakDayKey(DateTime.now()): today,
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> show(
    WidgetTester tester, {
    Map<String, String> settings = const {},
    int today = 50,
    int ai = 0,
  }) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: MediaQuery.withClampedTextScaling(
            minScaleFactor: 1.6,
            maxScaleFactor: 1.6,
            child: SingleChildScrollView(
              child: XpEarnedCard(
                store: _FakeStore(settings, today),
                earned: 15,
                aiExercises: ai,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows points, a passed goal and a new level', (tester) async {
    await show(tester, settings: {'daily_goal': '40'}, ai: 3);
    expect(find.text('+15 XP'), findsOneWidget);
    expect(find.textContaining('50 of 40 XP'), findsOneWidget);
    expect(find.text('Daily goal reached'), findsOneWidget);
    expect(find.text('Level 2 reached'), findsOneWidget);
    expect(find.textContaining('AI wrote for you: 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says goal and level only once', (tester) async {
    await show(tester, today: 80);
    expect(find.text('+15 XP'), findsOneWidget);
    expect(find.text('Daily goal reached'), findsNothing);
    expect(find.textContaining('reached'), findsNothing);
  });

  testWidgets('stays silent about points that are off', (tester) async {
    await show(tester, settings: {'gamification': 'false'});
    expect(find.textContaining('XP'), findsNothing);
    await show(tester, settings: {'gamification': 'false'}, ai: 2);
    expect(find.textContaining('XP'), findsNothing);
  });
}
