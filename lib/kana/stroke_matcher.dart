import 'dart:ui';

/// Pure Dart utility for evaluating user-drawn strokes against target KanjiVG stroke paths.
class StrokeMatcher {
  const StrokeMatcher();

  /// Default matching tolerance thresholds.
  static const double startEndpointTolerance = 0.18;
  static const double endEndpointTolerance = 0.18;
  static const double meanDistanceTolerance = 0.12;
  static const int samplePointCount = 32;

  /// Compares a user-drawn stroke [userPoints] against a target template [templatePath].
  ///
  /// [bounds] is the canvas size in pixels (e.g. 220x220). Returns `true` if the
  /// stroke direction, start/end points, and overall shape match within tolerances.
  static bool matchStroke({
    required List<Offset> userPoints,
    required Path templatePath,
    required Size bounds,
    double startTolerance = startEndpointTolerance,
    double endTolerance = endEndpointTolerance,
    double meanTolerance = meanDistanceTolerance,
  }) {
    if (userPoints.length < 2 || bounds.width <= 0 || bounds.height <= 0) {
      return false;
    }

    // 1. Resample user stroke to samplePointCount points
    final userResampled = resamplePoints(userPoints, samplePointCount);

    // 2. Resample template path (in 109x109 ViewBox coordinates) to samplePointCount points
    final templateResampled = resamplePath(templatePath, samplePointCount);

    if (userResampled.length != samplePointCount ||
        templateResampled.length != samplePointCount) {
      return false;
    }

    // 3. Normalize user points from canvas bounds to 0.0..1.0
    final userNormalized = userResampled
        .map((p) => Offset(p.dx / bounds.width, p.dy / bounds.height))
        .toList();

    // 4. Normalize template points from 109x109 ViewBox to 0.0..1.0
    final templateNormalized = templateResampled
        .map((p) => Offset(p.dx / 109.0, p.dy / 109.0))
        .toList();

    // 5. Evaluate Start Point Distance
    final startDist = (userNormalized.first - templateNormalized.first).distance;
    if (startDist > startTolerance) return false;

    // 6. Evaluate End Point Distance
    final endDist = (userNormalized.last - templateNormalized.last).distance;
    if (endDist > endTolerance) return false;

    // 7. Evaluate Mean Point Distance
    var totalDist = 0.0;
    for (var i = 0; i < samplePointCount; i++) {
      totalDist += (userNormalized[i] - templateNormalized[i]).distance;
    }
    final meanDist = totalDist / samplePointCount;

    return meanDist <= meanTolerance;
  }

  /// Resamples a list of [points] to exactly [targetCount] evenly spaced points.
  ///
  /// The first and last samples are always the exact start and end points, and
  /// duplicate samples are skipped so the arc length never goes NaN.
  static List<Offset> resamplePoints(List<Offset> points, int targetCount) {
    if (points.isEmpty || targetCount <= 0) return const [];
    if (targetCount == 1) return [points.first];
    if (points.length == 1) return List.filled(targetCount, points.first);

    final cumulative = <double>[0];
    for (var i = 1; i < points.length; i++) {
      cumulative.add(cumulative[i - 1] + (points[i] - points[i - 1]).distance);
    }
    final totalLength = cumulative.last;
    if (!totalLength.isFinite || totalLength <= 0) {
      return List.filled(targetCount, points.first);
    }

    final step = totalLength / (targetCount - 1);
    final result = <Offset>[];
    var segment = 1;

    for (var k = 0; k < targetCount; k++) {
      if (k == targetCount - 1) {
        result.add(points.last);
        break;
      }
      final target = k * step;
      while (segment < points.length - 1 && cumulative[segment] < target) {
        segment++;
      }
      final previousDistance = cumulative[segment - 1];
      final segmentLength = cumulative[segment] - previousDistance;
      if (segmentLength <= 0) {
        result.add(points[segment]);
        continue;
      }
      final t = ((target - previousDistance) / segmentLength).clamp(0.0, 1.0);
      result.add(Offset.lerp(points[segment - 1], points[segment], t)!);
    }

    return result;
  }

  /// Resamples a Flutter [Path] to [targetCount] evenly spaced sample points.
  static List<Offset> resamplePath(Path path, int targetCount) {
    if (targetCount <= 0) return const [];
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return const [];
    if (targetCount == 1) {
      final start = metrics.first.getTangentForOffset(0)?.position;
      return start == null ? const [] : [start];
    }

    final totalLength = metrics.fold(0.0, (sum, m) => sum + m.length);
    if (totalLength <= 0) return const [];

    final result = <Offset>[];
    final step = totalLength / (targetCount - 1);

    for (var i = 0; i < targetCount; i++) {
      final targetOffset = (i * step).clamp(0.0, totalLength);
      var accum = 0.0;
      for (final metric in metrics) {
        if (accum + metric.length >= targetOffset || metric == metrics.last) {
          final localOffset = (targetOffset - accum).clamp(0.0, metric.length);
          final pos = metric.getTangentForOffset(localOffset)?.position;
          if (pos != null) result.add(pos);
          break;
        }
        accum += metric.length;
      }
    }

    return result;
  }
}
