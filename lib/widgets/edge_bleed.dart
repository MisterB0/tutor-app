// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_top_bar.dart';

/// How far the screen goes on beyond the safe area the pages are laid out in:
/// under the status bar, the camera and the navigation bar. In the units of the
/// shell, which scales its content.
class ScreenEdges extends InheritedWidget {
  const ScreenEdges({required this.insets, required super.child, super.key});

  final EdgeInsets insets;

  static EdgeInsets of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScreenEdges>()?.insets ??
      EdgeInsets.zero;

  @override
  bool updateShouldNotify(ScreenEdges old) => old.insets != insets;
}

/// Lets a scroll area run on to the bottom edge of the screen, fading out under
/// the navigation bar. Controls stay in the safe area: only the scrolled
/// content is seen, not touched, down there.
///
/// [builder] gets what to add to the bottom padding, so the end of the content
/// still stops above the bar. [gap] is space the page leaves below this widget.
class EdgeBleed extends StatelessWidget {
  const EdgeBleed({
    required this.builder,
    this.gap = 0,
    this.top = false,
    this.enabled = true,
    super.key,
  });

  final Widget Function(BuildContext context, double bottom) builder;
  final double gap;

  /// Also runs on to the top edge, under a bar that floats over the page. The
  /// top padding then has to grow by the top of [ScreenEdges]; an [EdgeTopFade]
  /// keeps the bar and the clock readable.
  final bool top;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final inset = enabled ? ScreenEdges.of(context).bottom : 0.0;
    final reach = inset == 0 ? 0.0 : inset + gap;
    final surface = context.scheme.surface;
    // The same tree with and without an inset: the keyboard takes it away, and
    // a rebuilt page would lose its place.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          top: top ? -ScreenEdges.of(context).top : 0,
          right: 0,
          bottom: -reach,
          child: builder(context, reach),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: -reach,
          height: reach == 0 ? 0 : reach + 12,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    surface.withValues(alpha: 0),
                    surface.withValues(alpha: 0.85),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Scrolled content fades out under the floating top bar and the status bar.
/// Belongs in the stack of the page, above the scroll area.
class EdgeTopFade extends StatelessWidget {
  const EdgeTopFade({super.key});

  @override
  Widget build(BuildContext context) {
    final edge = ScreenEdges.of(context).top;
    final surface = context.scheme.surface;
    return Positioned(
      left: 0,
      right: 0,
      top: -edge,
      height: edge + AppTopBar.pageInset + 8,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                surface.withValues(alpha: 0.9),
                surface.withValues(alpha: 0.8),
                surface.withValues(alpha: 0),
              ],
              stops: const [0, 0.65, 1],
            ),
          ),
        ),
      ),
    );
  }
}

/// [color] behind [child] up to the edges of the screen, so a page also covers
/// what the one under it shows there.
class EdgeBackground extends StatelessWidget {
  const EdgeBackground({required this.color, required this.child, super.key});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final edges = ScreenEdges.of(context);
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: -edges.top,
          bottom: -edges.bottom,
          child: ColoredBox(color: color),
        ),
        child,
      ],
    );
  }
}
