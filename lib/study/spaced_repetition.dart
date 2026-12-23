import 'dart:math' as math;

import '../l10n/app_localizations.dart';

/// How well a card was recalled. The four buttons map to the four grades of
/// the classic SM-2 algorithm, which this scheduler is modelled on.
enum ReviewRating { again, hard, good, easy }

extension ReviewRatingLabel on ReviewRating {
  String get label => switch (this) {
    ReviewRating.again => 'Again',
    ReviewRating.hard => 'Hard',
    ReviewRating.good => 'Good',
    ReviewRating.easy => 'Easy',
  };
}

/// The state a card should have after a review.
class ReviewSchedule {
  const ReviewSchedule({
    required this.dueAt,
    required this.intervalDays,
    required this.ease,
    required this.reps,
    required this.lapses,
    required this.known,
  });

  final DateTime dueAt;
  final double intervalDays;
  final double ease;
  final int reps;
  final int lapses;

  /// True once the card is scheduled at least a day out, which is what the
  /// "mastered" progress in the UI counts.
  final bool known;
}

const double minimumEase = 1.3;
const double maximumEase = 3.2;
const double maximumIntervalDays = 365;

/// Shortest delay before a forgotten card comes back in the same session.
const Duration _againDelay = Duration(minutes: 10);
const Duration _newAgainDelay = Duration(minutes: 1);
const Duration _hardDelay = Duration(minutes: 10);

double _clampEase(double value) =>
    value.clamp(minimumEase, maximumEase).toDouble();

/// SM-2 style scheduling.
///
/// New cards (`reps == 0`) get a short learning step for Again/Hard and a real
/// interval for Good/Easy. Reviewed cards grow by the card's ease factor; a
/// lapse resets the interval and lowers the ease so the card returns sooner.
/// Every value is clamped, so a corrupt row can never produce a `NaN` due date.
ReviewSchedule scheduleReview({
  required ReviewRating rating,
  required int reps,
  required double intervalDays,
  required double ease,
  required int lapses,
  required DateTime now,
}) {
  final safeReps = reps < 0 ? 0 : reps;
  final safeInterval = intervalDays.isFinite && intervalDays > 0
      ? intervalDays
      : 0.0;
  final safeEase = _clampEase(ease.isFinite && ease > 0 ? ease : 2.5);
  final safeLapses = lapses < 0 ? 0 : lapses;
  final isNew = safeReps == 0;

  var nextEase = safeEase;
  var nextInterval = safeInterval;
  var nextLapses = safeLapses;
  Duration? subDayDelay;

  if (isNew) {
    switch (rating) {
      case ReviewRating.again:
        nextEase = _clampEase(safeEase - 0.2);
        nextInterval = 0;
        subDayDelay = _newAgainDelay;
      case ReviewRating.hard:
        nextEase = _clampEase(safeEase - 0.15);
        nextInterval = 0;
        subDayDelay = _hardDelay;
      case ReviewRating.good:
        nextInterval = 1;
      case ReviewRating.easy:
        nextEase = _clampEase(safeEase + 0.15);
        nextInterval = 4;
    }
  } else {
    switch (rating) {
      case ReviewRating.again:
        nextEase = _clampEase(safeEase - 0.2);
        nextLapses += 1;
        nextInterval = 0;
        subDayDelay = _againDelay;
      case ReviewRating.hard:
        nextEase = _clampEase(safeEase - 0.15);
        nextInterval = math.max(1, safeInterval * 1.2);
      case ReviewRating.good:
        nextInterval = math.max(1, safeInterval * nextEase);
      case ReviewRating.easy:
        nextInterval = math.max(2, safeInterval * safeEase * 1.3);
        nextEase = _clampEase(safeEase + 0.15);
    }
  }

  nextInterval = nextInterval.clamp(0.0, maximumIntervalDays).toDouble();
  final delay =
      subDayDelay ??
      Duration(
        microseconds: (nextInterval * Duration.microsecondsPerDay).round(),
      );

  return ReviewSchedule(
    dueAt: now.add(delay),
    intervalDays: nextInterval,
    ease: nextEase,
    reps: isNew && rating == ReviewRating.again ? 0 : safeReps + 1,
    lapses: nextLapses,
    known: nextInterval >= 1,
  );
}

/// Human readable interval for the rating buttons ("10 min", "4 days").
///
/// Pass [l10n] to translate the unit words; without it the English wording is
/// used, which keeps the scheduler usable outside the UI.
String formatReviewInterval(Duration delay, [AppLocalizations? l10n]) {
  String plural(String singular, String plural, int value) => l10n != null
      ? l10n.count(singular, plural, value)
      : (value == 1 ? singular : plural).replaceAll('{count}', '$value');

  if (delay.inMinutes < 1) return l10n?.t('<1 min') ?? '<1 min';
  if (delay.inMinutes < 60) {
    return plural('{count} min', '{count} min', delay.inMinutes);
  }
  if (delay.inHours < 24) {
    return plural('{count} h', '{count} h', delay.inHours);
  }
  final days = (delay.inHours / 24).round();
  if (days < 30) return plural('{count} day', '{count} days', days);
  final months = (days / 30).round();
  if (months < 12) return plural('{count} mo', '{count} mo', months);
  final years = (days / 365).round();
  return plural('{count} yr', '{count} yr', years);
}
