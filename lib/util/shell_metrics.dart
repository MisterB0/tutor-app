import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Layout of the shell. Screens are drawn in design points and scaled to the
/// device: a phone held upright is exactly [pageWidth] points wide. Wider
/// screens (tablets, phones held sideways) do not scale further but get more
/// room, following the Material 3 window size classes.
@immutable
class ShellMetrics {
  const ShellMetrics({
    required this.scale,
    required this.width,
    required this.designHeight,
  });

  /// The design width of a phone.
  static const double pageWidth = 402;

  /// Larger screens scale text and controls up to this and no further.
  static const double maxScale = 1.25;

  /// From this width the menu stays open beside the page.
  static const double panelBreakpoint = 720;
  static const double panelWidth = 300;

  /// A page wider than this is centred, so lines stay readable.
  static const double maxPageWidth = 640;

  /// Below this design height the chat drops everything but text and input.
  static const double crampedHeight = 420;

  /// Below this one with the keyboard up, every page shows only its text field.
  static const double tightHeight = 300;

  /// Device pixels per design point.
  final double scale;

  /// Size of the screen in design points.
  final double width;
  final double designHeight;

  bool get wide => width >= panelBreakpoint;
}

/// Computes the shell layout, or returns `null` while the constraints are not
/// usable yet.
///
/// The first warm-up frame on Android can arrive before the view has been
/// measured and reports `NaN` sizes. Building a `SizedBox` with a `NaN` height
/// throws inside `LayoutBuilder`, so the shell waits one frame instead.
///
/// [shortestSide] is that of the screen, which the keyboard does not change.
ShellMetrics? shellMetricsFor(
  BoxConstraints constraints, {
  double? shortestSide,
}) => shellMetricsForSize(
  constraints.maxWidth,
  constraints.maxHeight,
  shortestSide: shortestSide,
);

/// Testable core of [shellMetricsFor].
ShellMetrics? shellMetricsForSize(
  double width,
  double height, {
  double? shortestSide,
}) {
  if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
    return null;
  }
  final side = shortestSide != null && shortestSide > 0 ? shortestSide : width;
  final scale = math.min(
    math.min(width, side) / ShellMetrics.pageWidth,
    ShellMetrics.maxScale,
  );
  return ShellMetrics(
    scale: scale,
    width: width / scale,
    designHeight: height / scale,
  );
}
