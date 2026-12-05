import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Wavy linear progress indicator in the style of Material 3 Expressive.
///
/// The filled part is a gently moving wave, the rest a straight track. The wave
/// flattens towards 100 % so a finished bar reads as "done". Animations are
/// skipped when the system asks to reduce motion.
class WavyProgressIndicator extends StatefulWidget {
  const WavyProgressIndicator({
    required this.value,
    required this.color,
    required this.trackColor,
    this.height = 16,
    this.strokeWidth = 6,
    this.wavelength = 24,
    this.amplitude = 3.5,
    super.key,
  });

  /// Progress from 0 to 1.
  final double value;
  final Color color;
  final Color trackColor;
  final double height;
  final double strokeWidth;
  final double wavelength;
  final double amplitude;

  @override
  State<WavyProgressIndicator> createState() => _WavyProgressIndicatorState();
}

class _WavyProgressIndicatorState extends State<WavyProgressIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _phase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _phase.stop();
    } else if (!_phase.isAnimating) {
      _phase.repeat();
    }
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: widget.value.clamp(0.0, 1.0).toDouble()),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => RepaintBoundary(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CustomPaint(
            // The painter listens to the phase itself, so the wave animates
            // without rebuilding any widgets.
            painter: _WavyPainter(
              progress: progress,
              phase: _phase,
              color: widget.color,
              trackColor: widget.trackColor,
              strokeWidth: widget.strokeWidth,
              wavelength: widget.wavelength,
              amplitude: widget.amplitude,
            ),
          ),
        ),
      ),
    );
  }
}

class _WavyPainter extends CustomPainter {
  _WavyPainter({
    required this.progress,
    required this.phase,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
    required this.wavelength,
    required this.amplitude,
  }) : super(repaint: phase);

  final double progress;
  final Animation<double> phase;
  final Color color;
  final Color trackColor;
  final double strokeWidth;
  final double wavelength;
  final double amplitude;

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final left = strokeWidth / 2;
    final right = size.width - strokeWidth / 2;
    if (right <= left) return;
    final end = left + (right - left) * progress;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    const gap = 7.0;
    if (progress < 1 && end + gap < right) {
      canvas.drawLine(
        Offset(end + gap, centerY),
        Offset(right, centerY),
        trackPaint,
      );
    }
    if (progress <= 0) return;

    // The wave grows in at the start and flattens when the bar is full.
    final ramp = math
        .min(1.0, math.min(progress / 0.08, (1 - progress) / 0.08))
        .clamp(0.0, 1.0)
        .toDouble();
    final amp = amplitude * ramp;

    double waveY(double x) =>
        centerY + amp * math.sin((x / wavelength - phase.value) * 2 * math.pi);

    final path = Path()..moveTo(left, waveY(left));
    for (var x = left + 2; x < end; x += 2) {
      path.lineTo(x, waveY(x));
    }
    path.lineTo(end, waveY(end));

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _WavyPainter old) =>
      old.progress != progress ||
      old.phase != phase ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth ||
      old.wavelength != wavelength ||
      old.amplitude != amplitude;
}

/// Circular progress ring with rounded ends and an optional centre widget.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    required this.value,
    required this.size,
    required this.color,
    required this.trackColor,
    this.strokeWidth = 12,
    this.duration = const Duration(milliseconds: 900),
    this.child,
    super.key,
  });

  final double value;
  final double size;
  final Color color;
  final Color trackColor;
  final double strokeWidth;
  final Duration duration;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.clamp(0.0, 1.0).toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            progress: progress,
            color: color,
            trackColor: trackColor,
            strokeWidth: strokeWidth,
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, base..color = trackColor);
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}
