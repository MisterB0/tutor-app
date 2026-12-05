import 'dart:math' as math;

/// Calendar-day helpers and statistics shared by the store and the streak page.
///
/// Days are handled as UTC midnights so daylight-saving changes can never make
/// two neighbouring days look like 23 or 25 hours and break a streak.

String streakDayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

DateTime? parseStreakDay(String key) {
  final parsed = DateTime.tryParse(key);
  if (parsed == null) return null;
  return DateTime.utc(parsed.year, parsed.month, parsed.day);
}

DateTime _dayOnly(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

/// Everything the streak page shows about the stored learning days.
class StreakStats {
  const StreakStats({
    required this.current,
    required this.longest,
    required this.daysThisMonth,
    required this.totalDays,
    required this.todayActive,
    required this.activeDays,
  });

  /// Consecutive days ending today (or yesterday, while today is still open).
  final int current;

  /// Longest run of consecutive days ever recorded.
  final int longest;

  /// Days studied in the month of the reference date.
  final int daysThisMonth;

  final int totalDays;

  /// Whether the reference day itself has been studied.
  final bool todayActive;

  /// Normalised UTC day keys, ready for calendar lookups.
  final Set<DateTime> activeDays;

  static const empty = StreakStats(
    current: 0,
    longest: 0,
    daysThisMonth: 0,
    totalDays: 0,
    todayActive: false,
    activeDays: {},
  );
}

/// Computes [StreakStats] from stored day keys such as `2026-11-25`.
StreakStats computeStreakStats(Iterable<String> dayKeys, DateTime now) {
  final days = dayKeys.map(parseStreakDay).whereType<DateTime>().toSet();
  if (days.isEmpty) return StreakStats.empty;

  final today = _dayOnly(now);
  DateTime previousDay(DateTime d) => DateTime.utc(d.year, d.month, d.day - 1);

  var cursor = days.contains(today) ? today : previousDay(today);
  var current = 0;
  while (days.contains(cursor)) {
    current++;
    cursor = previousDay(cursor);
  }

  final sorted = days.toList()..sort();
  var longest = 1;
  var run = 1;
  for (var i = 1; i < sorted.length; i++) {
    final gap = sorted[i].difference(sorted[i - 1]).inDays;
    run = gap == 1 ? run + 1 : 1;
    longest = math.max(longest, run);
  }

  final daysThisMonth = days
      .where((day) => day.year == today.year && day.month == today.month)
      .length;

  return StreakStats(
    current: current,
    longest: longest,
    daysThisMonth: daysThisMonth,
    totalDays: days.length,
    todayActive: days.contains(today),
    activeDays: days,
  );
}

/// Days of [month] laid out in Sunday-first weeks. Leading and trailing cells
/// are `null` so the caller can draw them as empty slots.
List<DateTime?> monthGrid(DateTime month) {
  final first = DateTime.utc(month.year, month.month, 1);
  final daysInMonth = DateTime.utc(month.year, month.month + 1, 0).day;
  // Sunday = 0 ... Saturday = 6.
  final leading = first.weekday % 7;
  final cells = ((leading + daysInMonth + 6) ~/ 7) * 7;
  return List<DateTime?>.generate(cells, (index) {
    final day = index - leading + 1;
    if (day < 1 || day > daysInMonth) return null;
    return DateTime.utc(month.year, month.month, day);
  });
}
