// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../util/shell_metrics.dart';
import 'edge_bleed.dart';

/// The menu beside the page on wide screens: a Material 3 drawer that stays
/// open and morphs away when closed.
class SidePanel extends StatelessWidget {
  const SidePanel({
    required this.open,
    required this.height,
    required this.menu,
    required this.settingsButton,
    super.key,
  });

  final bool open;
  final double height;

  /// The menu page, which needs [minHeight] for all its entries.
  final Widget menu;

  /// Fills the panel and places itself at its bottom.
  final Widget settingsButton;

  static const double minHeight = 600;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final edges = ScreenEdges.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 420);
    const curve = Curves.easeInOutCubicEmphasized;
    // Takes its place beside the page, but its surface goes on to the edges of
    // the screen, also beside the camera. Only the menu scrolls out there; the
    // title and the settings button keep their place.
    return AnimatedContainer(
      duration: duration,
      curve: curve,
      width: open ? ShellMetrics.panelWidth : 0,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedPositioned(
            duration: duration,
            curve: curve,
            top: -edges.top,
            bottom: -edges.bottom,
            right: 0,
            width: open ? ShellMetrics.panelWidth + edges.left : 0,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(28),
                ),
              ),
              // Laid out at full width, so the content slides instead of
              // squeezing.
              child: OverflowBox(
                alignment: Alignment.centerRight,
                minWidth: ShellMetrics.panelWidth,
                maxWidth: ShellMetrics.panelWidth,
                child: ExcludeSemantics(
                  excluding: !open,
                  child: _content(scheme.surfaceContainerLow, edges),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(Color color, EdgeInsets edges) => Stack(
    children: [
      // Scrolls where a phone held sideways is too short.
      Positioned.fill(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(top: edges.top, bottom: edges.bottom + 80),
          child: SizedBox(
            height: height > minHeight ? height - 80 : minHeight,
            child: menu,
          ),
        ),
      ),
      _fade(
        color,
        top: 0,
        height: edges.top,
        begin: Alignment.topCenter,
        strength: 0.8,
      ),
      _fade(
        color,
        bottom: 0,
        height: edges.bottom + 96,
        begin: Alignment.bottomCenter,
        strength: 1,
      ),
      Positioned.fill(
        top: edges.top,
        bottom: edges.bottom,
        child: settingsButton,
      ),
    ],
  );

  /// Keeps the clock and the settings button readable over the menu.
  Widget _fade(
    Color color, {
    double? top,
    double? bottom,
    required double height,
    required Alignment begin,
    required double strength,
  }) => Positioned(
    left: 0,
    right: 0,
    top: top,
    bottom: bottom,
    height: height,
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: begin,
            end: -begin,
            colors: [
              color.withValues(alpha: strength),
              color.withValues(alpha: strength),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.7, 1],
          ),
        ),
      ),
    ),
  );
}
