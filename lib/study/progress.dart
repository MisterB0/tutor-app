/// Points, levels and badges. Everything is worked out from the XP per day and
/// the learning days, so nothing else is stored.
library;

/// What an activity is worth.
abstract final class Xp {
  static const message = 1;
  static const card = 2;
  static const quizAnswer = 2;
  static const quiz = 5;
  static const kana = 10;
  static const lesson = 15;
}

const dailyGoals = [15, 30, 60, 100];
const defaultDailyGoal = 30;

/// Level n starts at 50·(n-1)² XP, so each level takes a little longer.
int levelFor(int total) {
  var level = 1;
  while (total >= levelStart(level + 1)) {
    level++;
  }
  return level;
}

int levelStart(int level) => 50 * (level - 1) * (level - 1);

enum Badge { firstSteps, weekStreak, monthStreak, hundred, thousand, goalTen }

Set<Badge> earnedBadges({
  required Iterable<int> xpPerDay,
  required int longestStreak,
  required int goal,
}) {
  final total = xpPerDay.fold(0, (sum, xp) => sum + xp);
  return {
    if (total > 0) Badge.firstSteps,
    if (longestStreak >= 7) Badge.weekStreak,
    if (longestStreak >= 30) Badge.monthStreak,
    if (total >= 100) Badge.hundred,
    if (total >= 1000) Badge.thousand,
    if (xpPerDay.where((xp) => xp >= goal).length >= 10) Badge.goalTen,
  };
}
