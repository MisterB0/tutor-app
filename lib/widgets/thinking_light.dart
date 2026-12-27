import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Coloured light that circles behind the chat input while the model answers.
/// It only runs while [active], and stands still with animations off.
class ThinkingLight extends StatefulWidget {
  const ThinkingLight({required this.active, super.key});

  final bool active;

  @override
  State<ThinkingLight> createState() => _ThinkingLightState();
}

class _ThinkingLightState extends State<ThinkingLight>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  void _sync() {
    if (widget.active && !MediaQuery.disableAnimationsOf(context)) {
      if (!_turn.isAnimating) _turn.repeat();
    } else {
      _turn.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ThinkingLight old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: widget.active ? 1 : 0,
        duration: const Duration(milliseconds: 500),
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _LightPainter(_turn, [
              scheme.primary,
              scheme.secondary,
              context.x.accent,
              scheme.primary,
            ]),
          ),
        ),
      ),
    );
  }
}

class _LightPainter extends CustomPainter {
  _LightPainter(this.turn, this.colors) : super(repaint: turn);

  final Animation<double> turn;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(4), const Radius.circular(37)),
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14)
        ..shader = SweepGradient(
          colors: colors,
          transform: GradientRotation(turn.value * 2 * math.pi),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_LightPainter old) => old.colors != colors;
}
