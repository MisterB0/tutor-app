import 'package:flutter_test/flutter_test.dart';
import 'package:tutur_app/study/spaced_repetition.dart';

void main() {
  final now = DateTime(2026, 11, 30, 12);

  ReviewSchedule schedule(
    ReviewRating rating, {
    int reps = 0,
    double intervalDays = 0,
    double ease = 2.5,
    int lapses = 0,
  }) => scheduleReview(
    rating: rating,
    reps: reps,
    intervalDays: intervalDays,
    ease: ease,
    lapses: lapses,
    now: now,
  );

  group('new cards', () {
    test('good starts at one day and counts as known', () {
      final result = schedule(ReviewRating.good);
      expect(result.intervalDays, 1);
      expect(result.reps, 1);
      expect(result.known, isTrue);
      expect(result.dueAt, now.add(const Duration(days: 1)));
    });

    test('easy starts further out and raises the ease', () {
      final result = schedule(ReviewRating.easy);
      expect(result.intervalDays, 4);
      expect(result.ease, closeTo(2.65, 0.0001));
      expect(result.known, isTrue);
    });

    test('again stays in learning and comes back within a minute', () {
      final result = schedule(ReviewRating.again);
      expect(result.intervalDays, 0);
      expect(result.reps, 0);
      expect(result.known, isFalse);
      expect(result.dueAt, now.add(const Duration(minutes: 1)));
    });

    test('hard is a short learning step, not a mastered card', () {
      final result = schedule(ReviewRating.hard);
      expect(result.intervalDays, 0);
      expect(result.reps, 1);
      expect(result.known, isFalse);
      expect(result.dueAt, now.add(const Duration(minutes: 10)));
    });
  });

  group('review cards', () {
    test('good grows the interval by the ease factor', () {
      final result = schedule(
        ReviewRating.good,
        reps: 2,
        intervalDays: 6,
        ease: 2.5,
      );
      expect(result.intervalDays, closeTo(15, 0.0001));
      expect(result.reps, 3);
      expect(result.dueAt.isAfter(now), isTrue);
    });

    test('easy grows faster and raises the ease', () {
      final result = schedule(
        ReviewRating.easy,
        reps: 2,
        intervalDays: 6,
        ease: 2.5,
      );
      expect(result.intervalDays, closeTo(19.5, 0.0001));
      expect(result.ease, closeTo(2.65, 0.0001));
    });

    test('hard grows slowly and lowers the ease', () {
      final result = schedule(
        ReviewRating.hard,
        reps: 2,
        intervalDays: 6,
        ease: 2.5,
      );
      expect(result.intervalDays, closeTo(7.2, 0.0001));
      expect(result.ease, closeTo(2.35, 0.0001));
    });

    test('again is a lapse: interval resets and the card returns soon', () {
      final result = schedule(
        ReviewRating.again,
        reps: 4,
        intervalDays: 30,
        ease: 2.5,
        lapses: 1,
      );
      expect(result.intervalDays, 0);
      expect(result.lapses, 2);
      expect(result.ease, closeTo(2.3, 0.0001));
      expect(result.known, isFalse);
      expect(result.dueAt, now.add(const Duration(minutes: 10)));
    });
  });

  test('intervals are capped at a year', () {
    final result = schedule(
      ReviewRating.easy,
      reps: 9,
      intervalDays: 300,
      ease: 3.2,
    );
    expect(result.intervalDays, maximumIntervalDays);
    expect(result.dueAt, now.add(const Duration(days: 365)));
  });

  test('corrupt input never produces a NaN date', () {
    final result = scheduleReview(
      rating: ReviewRating.good,
      reps: -3,
      intervalDays: double.nan,
      ease: double.nan,
      lapses: -1,
      now: now,
    );
    expect(result.intervalDays.isFinite, isTrue);
    expect(result.ease.isFinite, isTrue);
    expect(result.reps, greaterThanOrEqualTo(0));
    expect(result.lapses, 0);
    expect(result.dueAt.isAfter(now), isTrue);
  });

  test('interval labels stay readable', () {
    expect(formatReviewInterval(const Duration(minutes: 1)), '1 min');
    expect(formatReviewInterval(const Duration(minutes: 10)), '10 min');
    expect(formatReviewInterval(const Duration(hours: 3)), '3 h');
    expect(formatReviewInterval(const Duration(days: 1)), '1 day');
    expect(formatReviewInterval(const Duration(days: 4)), '4 days');
    expect(formatReviewInterval(const Duration(days: 60)), '2 mo');
    expect(formatReviewInterval(const Duration(days: 400)), '1 yr');
  });
}
