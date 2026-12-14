import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_app/kana/stroke_matcher.dart';

void main() {
  group('StrokeMatcher', () {
    test('resamplePoints returns exact target count', () {
      final points = [
        const Offset(0, 0),
        const Offset(50, 50),
        const Offset(100, 100),
      ];

      final resampled = StrokeMatcher.resamplePoints(points, 32);

      expect(resampled.length, equals(32));
      expect(resampled.first, equals(const Offset(0, 0)));
      expect(resampled.last, equals(const Offset(100, 100)));
    });

    test('resamplePoints ignores duplicate samples', () {
      final points = <Offset>[
        ...List<Offset>.filled(10, const Offset(5, 5)),
        const Offset(50, 50),
      ];

      final resampled = StrokeMatcher.resamplePoints(points, 32);

      expect(resampled.length, equals(32));
      expect(resampled.every((p) => p.dx.isFinite && p.dy.isFinite), isTrue);
      expect(resampled.last, const Offset(50, 50));
    });

    test('resamplePath samples Flutter Path correctly', () {
      final path = Path()
        ..moveTo(10, 10)
        ..lineTo(109, 109);

      final samples = StrokeMatcher.resamplePath(path, 32);

      expect(samples.length, equals(32));
      expect(samples.first.dx, closeTo(10.0, 0.1));
      expect(samples.last.dx, closeTo(109.0, 0.1));
    });

    test('rejects strokes that are too short to judge', () {
      final templatePath = Path()
        ..moveTo(10, 10)
        ..lineTo(99, 99);

      expect(
        StrokeMatcher.matchStroke(
          userPoints: const [Offset(20, 20)],
          templatePath: templatePath,
          bounds: const Size(220, 220),
        ),
        isFalse,
      );
      expect(
        StrokeMatcher.matchStroke(
          userPoints: const [Offset(20, 20)],
          templatePath: templatePath,
          bounds: Size.zero,
        ),
        isFalse,
      );
    });

    test('matchStroke rejects a stroke with the same endpoints but a detour', () {
      final templatePath = Path()
        ..moveTo(10, 10)
        ..lineTo(99, 99);

      final detour = [
        const Offset(20, 20),
        const Offset(198, 20),
        const Offset(198, 198),
      ];

      final matches = StrokeMatcher.matchStroke(
        userPoints: detour,
        templatePath: templatePath,
        bounds: const Size(220, 220),
      );

      expect(matches, isFalse);
    });

    test('matchStroke accepts a slightly offset stroke', () {
      final templatePath = Path()
        ..moveTo(10, 10)
        ..lineTo(99, 99);

      final offsetStroke = [
        const Offset(28, 24),
        const Offset(120, 116),
        const Offset(206, 202),
      ];

      final matches = StrokeMatcher.matchStroke(
        userPoints: offsetStroke,
        templatePath: templatePath,
        bounds: const Size(220, 220),
      );

      expect(matches, isTrue);
    });

    test('matchStroke accepts matching user stroke', () {
      final templatePath = Path()
        ..moveTo(10, 10)
        ..lineTo(99, 99);

      final userPoints = [
        const Offset(20, 20),
        const Offset(100, 100),
        const Offset(198, 198),
      ];

      final matches = StrokeMatcher.matchStroke(
        userPoints: userPoints,
        templatePath: templatePath,
        bounds: const Size(220, 220),
      );

      expect(matches, isTrue);
    });

    test('matchStroke rejects reversed user stroke direction', () {
      final templatePath = Path()
        ..moveTo(10, 10)
        ..lineTo(99, 99);

      // Reversed direction: start at bottom right, end at top left
      final userPoints = [
        const Offset(198, 198),
        const Offset(100, 100),
        const Offset(20, 20),
      ];

      final matches = StrokeMatcher.matchStroke(
        userPoints: userPoints,
        templatePath: templatePath,
        bounds: const Size(220, 220),
      );

      expect(matches, isFalse);
    });
  });
}
