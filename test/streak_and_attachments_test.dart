// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/chat/chat_attachment.dart';
import 'package:tutur_app/screens/chat_screen.dart';
import 'package:tutur_app/screens/streak_screen.dart';
import 'package:tutur_app/theme/app_theme.dart';
import 'package:tutur_app/util/streak_stats.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('streak statistics', () {
    test('counts a streak ending today', () {
      final stats = computeStreakStats({
        '2026-11-23',
        '2026-11-24',
        '2026-11-25',
      }, DateTime(2026, 11, 25, 18, 30));

      expect(stats.current, 3);
      expect(stats.longest, 3);
      expect(stats.todayActive, isTrue);
      expect(stats.totalDays, 3);
      expect(stats.daysThisMonth, 3);
    });

    test('keeps a streak alive until the end of the following day', () {
      final stats = computeStreakStats({
        '2026-11-23',
        '2026-11-24',
      }, DateTime(2026, 11, 25, 9));

      expect(stats.current, 2);
      expect(stats.todayActive, isFalse);
    });

    test('breaks the streak after a missed day', () {
      final stats = computeStreakStats({
        '2026-11-20',
        '2026-11-21',
      }, DateTime(2026, 11, 25, 9));

      expect(stats.current, 0);
      expect(stats.longest, 2);
    });

    test('finds the longest run across gaps and months', () {
      final stats = computeStreakStats({
        '2026-10-30',
        '2026-10-31',
        '2026-11-01',
        '2026-11-02',
        '2026-11-05',
        '2026-11-06',
      }, DateTime(2026, 11, 20));

      expect(stats.longest, 4);
      expect(stats.current, 0);
      expect(stats.daysThisMonth, 4);
      expect(stats.totalDays, 6);
    });

    test('handles empty and malformed days', () {
      expect(computeStreakStats(const [], DateTime(2026, 11, 25)).current, 0);
      final stats = computeStreakStats({
        'not-a-date',
        '2026-11-25',
      }, DateTime(2026, 11, 25));
      expect(stats.current, 1);
      expect(stats.totalDays, 1);
    });

    test('day keys are zero padded', () {
      expect(streakDayKey(DateTime(2026, 1, 5)), '2026-01-05');
      expect(streakDayKey(DateTime(2026, 11, 25)), '2026-11-25');
    });
  });

  group('calendar grid', () {
    test('lays out a Sunday-first month', () {
      final cells = monthGrid(DateTime(2026, 11));
      expect(cells.length, 35);
      expect(cells.first, DateTime.utc(2026, 11, 1));
      expect(cells[29], DateTime.utc(2026, 11, 30));
      expect(cells.last, isNull);
    });

    test('pads the first week and grows to six rows', () {
      final cells = monthGrid(DateTime(2026, 8));
      expect(cells.length % 7, 0);
      // 1 August 2026 is a Saturday, so six leading empty slots.
      expect(cells.take(6), everyElement(isNull));
      expect(cells[6], DateTime.utc(2026, 8, 1));
    });
  });

  group('chat attachments', () {
    test('round-trips through JSON', () {
      const attachments = [
        ChatAttachment(
          path: '/data/user/0/app/attachments/a.jpg',
          name: 'a.jpg',
        ),
        ChatAttachment(path: '/tmp/b.png', name: 'b.png'),
      ];
      final encoded = ChatAttachment.encodeList(attachments);
      final decoded = ChatAttachment.listFromJson(encoded);

      expect(decoded, hasLength(2));
      expect(decoded.first.path, attachments.first.path);
      expect(decoded.last.name, 'b.png');
    });

    test('tolerates missing or broken storage values', () {
      expect(ChatAttachment.encodeList(const []), isNull);
      expect(ChatAttachment.listFromJson(null), isEmpty);
      expect(ChatAttachment.listFromJson(''), isEmpty);
      expect(ChatAttachment.listFromJson('not json'), isEmpty);
      expect(ChatAttachment.listFromJson('[{"path": 3}]'), isEmpty);
    });
  });

  testWidgets('tapping the streak badge opens the streak page', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
        home: Scaffold(
          body: ChatScreen(
            designHeight: 860,
            streakCount: 7,
            onOpenMenu: () {},
            onOpenStreak: () => opened++,
            onOpenStudySet: (_, _) {},
            messages: const [],
          ),
        ),
      ),
    );

    await tester.tap(find.text('7'));
    await tester.pump();
    expect(opened, 1);
  });

  group('streak page', () {
    final stats = computeStreakStats({
      '2026-11-20',
      '2026-11-21',
      '2026-11-22',
      '2026-11-23',
      '2026-11-24',
      '2026-11-25',
    }, DateTime(2026, 11, 25));

    for (final id in AppThemeId.values) {
      for (final brightness in Brightness.values) {
        testWidgets('renders ${id.name} ${brightness.name} without overflow', (
          tester,
        ) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppThemes.build(id, brightness),
              home: Scaffold(
                body: SizedBox(
                  width: 402,
                  height: 860,
                  child: StreakView(
                    stats: stats,
                    goal: 30,
                    initialMonth: DateTime(2026, 11),
                    onClose: () {},
                    onGoalChanged: (_) {},
                  ),
                ),
              ),
            ),
          );
          // The wavy goal bar animates forever, so pump fixed frames instead of
          // waiting for the tree to settle.
          await tester.pump(const Duration(milliseconds: 800));

          expect(find.text('Streak'), findsOneWidget);
          expect(find.text('CURRENT STREAK'), findsOneWidget);
          expect(find.text('days streak!'), findsOneWidget);
          expect(find.text('November 2026'), findsOneWidget);
          expect(find.text('Streak goal'), findsOneWidget);
          expect(find.text('Best streak'), findsOneWidget);
          expect(find.text('6 / 30 days'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('goal chips report the chosen goal', (tester) async {
      int? chosen;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(AppThemeId.sea, Brightness.dark),
          home: Scaffold(
            body: SizedBox(
              width: 402,
              height: 860,
              child: StreakView(
                stats: stats,
                goal: 30,
                initialMonth: DateTime(2026, 11),
                onClose: () {},
                onGoalChanged: (goal) => chosen = goal,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      final chip = find.byKey(const ValueKey('streak-goal-7'));
      await tester.ensureVisible(chip);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(chip);
      await tester.pump();
      expect(chosen, 7);
    });

    testWidgets('the month stat follows the calendar', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(AppThemeId.sakura, Brightness.light),
          home: Scaffold(
            body: SizedBox(
              width: 402,
              height: 860,
              child: StreakView(
                stats: stats,
                goal: 30,
                initialMonth: DateTime(2026, 11),
                now: DateTime(2026, 11, 25),
                onClose: () {},
                onGoalChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('This month'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));

      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('October'), findsOneWidget);
      expect(find.text('This month'), findsNothing);
      expect(find.text('0'), findsOneWidget);
    });

    testWidgets('shows the fallback count while loading', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(AppThemeId.olive, Brightness.light),
          home: Scaffold(
            body: SizedBox(
              width: 402,
              height: 860,
              child: StreakView(
                stats: StreakStats.empty,
                goal: 7,
                loading: true,
                streakFallback: 42,
                onClose: () {},
                onGoalChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));

      expect(find.text('42'), findsOneWidget);
      expect(find.text('Checking your learning days…'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
