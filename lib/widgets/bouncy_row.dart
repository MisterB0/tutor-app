import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Equally wide buttons that react to each other, like a Material 3 Expressive
/// button group: the pressed one swells and its neighbours give way.
class BouncyRow extends StatefulWidget {
  const BouncyRow({required this.children, this.gap = 0, super.key});

  final List<Widget> children;
  final double gap;

  @override
  State<BouncyRow> createState() => _BouncyRowState();
}

class _BouncyRowState extends State<BouncyRow> {
  /// How much wider the pressed button gets.
  static const double _swell = 0.18;

  int? _pressed;
  Timer? _release;

  /// A quick tap is over before anything has moved, so it is held a moment.
  void _let(int index) {
    _release?.cancel();
    _release = Timer(const Duration(milliseconds: 140), () {
      if (mounted && _pressed == index) setState(() => _pressed = null);
    });
  }

  @override
  void dispose() {
    _release?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Row(
      children: [
        for (final (i, child) in widget.children.indexed) ...[
          if (i > 0) SizedBox(width: widget.gap),
          TweenAnimationBuilder<double>(
            tween: Tween(end: _pressed == i && !still ? 1 + _swell : 1),
            duration: Duration(milliseconds: _pressed == i ? 130 : 420),
            // Overshoots a little, which reads as a spring.
            curve: Curves.easeOutBack,
            builder: (context, width, child) =>
                Expanded(flex: (width * 1000).round(), child: child!),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) {
                _release?.cancel();
                setState(() => _pressed = i);
              },
              onPointerUp: (_) => _let(i),
              onPointerCancel: (_) => _let(i),
              child: child,
            ),
          ),
        ],
      ],
    );
  }
}
