import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../path/path_progress.dart';
import '../theme/app_theme.dart';
import 'path_node.dart';

/// Vertical path with nodes in a soft S-curve, connected by a wavy line.
///
/// The line is filled up to the current node: a segment turns primary as soon
/// as the node above it is done. Positions are pure functions of the index, so
/// the painter and the widgets always agree.
class PathTrack extends StatelessWidget {
  const PathTrack({
    required this.nodes,
    required this.onNodeTap,
    this.currentKey,
    super.key,
  });

  final List<PathNodeSnapshot> nodes;
  final void Function(PathNodeSnapshot node) onNodeTap;

  /// Attached to the current node so the screen can scroll it into view.
  final Key? currentKey;

  static const double rowHeight = 132;
  static const double amplitude = 56;

  static Offset centreFor(int index, double width) => Offset(
    width / 2 + math.sin(index * math.pi / 3) * amplitude,
    rowHeight / 2 + index * rowHeight,
  );

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final height = nodes.length * rowHeight;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return SizedBox(
          width: width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _ConnectorPainter(
                      width: width,
                      nodes: nodes,
                      doneColor: scheme.secondary,
                      trackColor: scheme.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
              for (var index = 0; index < nodes.length; index++)
                Positioned(
                  left: centreFor(index, width).dx - 48,
                  top: centreFor(index, width).dy - 32,
                  child: PathNodeButton(
                    key: nodes[index].isCurrent ? currentKey : null,
                    snapshot: nodes[index],
                    onTap: () => onNodeTap(nodes[index]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ConnectorPainter extends CustomPainter {
  const _ConnectorPainter({
    required this.width,
    required this.nodes,
    required this.doneColor,
    required this.trackColor,
  });

  final double width;
  final List<PathNodeSnapshot> nodes;
  final Color doneColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (nodes.length < 2) return;
    for (var index = 0; index < nodes.length - 1; index++) {
      final start = PathTrack.centreFor(index, width);
      final end = PathTrack.centreFor(index + 1, width);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = nodes[index].isDone ? doneColor : trackColor;

      final path = Path()..moveTo(start.dx, start.dy);
      const steps = 26;
      for (var step = 1; step <= steps; step++) {
        final t = step / steps;
        final eased = t * t * (3 - 2 * t);
        final x =
            start.dx +
            (end.dx - start.dx) * eased +
            math.sin(t * math.pi * 3) * 2.6 * math.sin(t * math.pi);
        path.lineTo(x, start.dy + (end.dy - start.dy) * t);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConnectorPainter old) =>
      old.width != width ||
      old.doneColor != doneColor ||
      old.trackColor != trackColor ||
      old.nodes.length != nodes.length ||
      old.nodes.indexed.any(
        (entry) => entry.$2.isDone != nodes[entry.$1].isDone,
      );
}
