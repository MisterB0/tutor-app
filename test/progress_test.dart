import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/study/progress.dart';

void main() {
  test('levels take longer and longer', () {
    expect(levelFor(0), 1);
    expect(levelFor(49), 1);
    expect(levelFor(50), 2);
    expect(levelFor(200), 3);
  });

  test('badges come from the days', () {
    expect(earnedBadges(xpPerDay: [], longestStreak: 0, goal: 30), isEmpty);
    expect(
      earnedBadges(
        xpPerDay: List.filled(10, 30),
        longestStreak: 7,
        goal: 30,
      ),
      {Badge.firstSteps, Badge.weekStreak, Badge.hundred, Badge.goalTen},
    );
  });
}
