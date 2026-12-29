import 'dart:ui' show lerpDouble;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'edge_bleed.dart';

/// Opens a page out of a bubble and closes it back into the same bubble.
///
/// The page is clipped to a rounded shape that grows from [origin] to the full
/// area, while [color], the colour of the bubble, fades into the page.
class BubbleReveal extends StatefulWidget {
  const BubbleReveal({
    required this.origin,
    required this.color,
    this.child,
    super.key,
  });

  /// Bubble position for the size of this widget.
  final Rect Function(Size size) origin;
  final Color color;

  /// The open page, or null when closed.
  final Widget? child;

  @override
  State<BubbleReveal> createState() => _BubbleRevealState();
}

class _BubbleRevealState extends State<BubbleReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    reverseDuration: const Duration(milliseconds: 340),
    value: widget.child == null ? 0 : 1,
  )..addStatusListener(_onStatus);
  late final Animation<double> _growth = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOutCubicEmphasized,
    reverseCurve: Curves.easeInOutCubic,
  );
  late final Animation<double> _tint = Tween<double>(begin: 1, end: 0).animate(
    CurvedAnimation(parent: _controller, curve: const Interval(0.3, 0.85)),
  );

  /// Kept while closing, after [BubbleReveal.child] is already null.
  late Widget? _page = widget.child;

  @override
  void didUpdateWidget(covariant BubbleReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    final child = widget.child;
    if (child != null) _page = child;
    if ((child == null) == (oldWidget.child == null)) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = child == null ? 0 : 1;
      _page = child;
    } else if (child == null) {
      _controller.reverse();
    } else {
      _controller.forward();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status.isDismissed && widget.child == null && _page != null) {
      setState(() => _page = null);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: widget.child == null,
      child: ClipPath(
        clipper: _BubbleClipper(
          widget.origin,
          _growth,
          ScreenEdges.of(context),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: page),
            IgnorePointer(
              child: FadeTransition(
                opacity: _tint,
                child: ColoredBox(color: widget.color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BubbleClipper extends CustomClipper<Path> {
  _BubbleClipper(this.origin, this.growth, this.edges) : super(reclip: growth);

  final Rect Function(Size size) origin;
  final Animation<double> growth;

  /// Grows on to the edges of the screen, beyond this widget.
  final EdgeInsets edges;

  @override
  Path getClip(Size size) {
    final t = growth.value;
    final start = origin(size);
    final rect = Rect.lerp(
      start,
      EdgeInsets.only(
        top: edges.top,
        bottom: edges.bottom,
      ).inflateRect(Offset.zero & size),
      t,
    )!;
    // Stay round while growing and become square only at the very end.
    final radius = lerpDouble(start.height / 2, 44, t)! * (1 - t * t * t * t);
    return Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
  }

  @override
  bool shouldReclip(covariant _BubbleClipper old) =>
      old.growth != growth || old.edges != edges;
}
