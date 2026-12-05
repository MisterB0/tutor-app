import 'package:flutter/widgets.dart';

/// Layout values for the shell's fixed 402-point design canvas.
@immutable
class ShellMetrics {
  const ShellMetrics({required this.scale, required this.designHeight});

  /// Device pixels per design point.
  final double scale;

  /// Height of the design canvas in design points.
  final double designHeight;
}

/// Computes the shell layout, or returns `null` while the constraints are not
/// usable yet.
///
/// The first warm-up frame on Android can arrive before the view has been
/// measured and reports `NaN` sizes. Building a `SizedBox` with a `NaN` height
/// throws inside `LayoutBuilder`, so the shell waits one frame instead.
ShellMetrics? shellMetricsFor(BoxConstraints constraints) =>
    shellMetricsForSize(constraints.maxWidth, constraints.maxHeight);

/// Testable core of [shellMetricsFor].
ShellMetrics? shellMetricsForSize(double width, double height) {
  if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
    return null;
  }
  final scale = width / 402;
  return ShellMetrics(scale: scale, designHeight: height / scale);
}
