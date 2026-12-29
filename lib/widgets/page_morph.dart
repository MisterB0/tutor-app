// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'edge_bleed.dart';

/// Moves between two pages with a slide and a small scale, so switching screens
/// feels like one continuous surface instead of a hard cut.
///
/// Every page needs a stable [Key]. [direction] is `1` when moving deeper into
/// the app (the incoming page drifts in from the right) and `-1` when going
/// back. The outgoing page moves the opposite way, which makes the two screens
/// read as a single horizontal journey.
///
/// When [background] is set, the incoming page is painted on an opaque layer of
/// that colour and [fadeIncoming] can be turned off: the outgoing page stays
/// fully painted underneath and the new page simply slides over it. That avoids
/// full-screen opacity layers entirely, which keeps the animation cheap on
/// low-end GPUs. Overlays that cannot cover the old page (like the streak page)
/// keep the fade.
class PageMorph extends StatelessWidget {
  const PageMorph({
    required this.child,
    this.direction = 1,
    this.duration = const Duration(milliseconds: 320),
    this.enterFrom = const Offset(0.05, 0),
    this.scaleFrom = 0.99,
    this.background,
    this.fadeOutgoing = false,
    this.fadeIncoming = true,
    this.toEdges = false,
    super.key,
  });

  final Widget child;

  /// `1` for forward navigation, `-1` for back navigation.
  final int direction;

  final Duration duration;

  /// Offset the incoming page starts at. Its x is multiplied by [direction];
  /// the outgoing page starts at the mirrored offset.
  final Offset enterFrom;

  final double scaleFrom;

  /// Opaque colour behind the incoming page. Null for overlays that paint
  /// their own background (or are transparent, like the closed streak page).
  final Color? background;

  /// Whether the outgoing page fades out too. Needed when the incoming page is
  /// transparent, so the old page cannot simply be covered.
  final bool fadeOutgoing;

  /// Whether the incoming page fades in. Pages with an opaque [background] can
  /// turn this off: a pure slide avoids a full-screen opacity layer and stays
  /// smooth on low-end GPUs.
  final bool fadeIncoming;

  /// The [background] reaches to the edges of the screen. Only for whole pages:
  /// a part of a page would cover what is above it.
  final bool toEdges;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final effective = reduceMotion ? Duration.zero : duration;
    final enteringKey = child.key;
    final background = this.background;

    return AnimatedSwitcher(
      duration: effective,
      reverseDuration: effective,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: <Widget>[...previous, ?current],
      ),
      transitionBuilder: (page, animation) {
        final incoming = page.key == enteringKey;
        final offset = incoming
            ? Offset(enterFrom.dx * direction, enterFrom.dy)
            : Offset(-enterFrom.dx * direction, -enterFrom.dy);
        final content = background == null
            ? page
            : toEdges
            ? EdgeBackground(color: background, child: page)
            : ColoredBox(color: background, child: page);
        const still = AlwaysStoppedAnimation<double>(1);
        final fades = incoming ? fadeIncoming : fadeOutgoing;

        // Both directions use the same widgets in the same order. A different
        // tree would rebuild the leaving page from scratch: it would lose its
        // scroll position and cost a full page build in the middle of the
        // animation.
        return IgnorePointer(
          // The page that is leaving must not catch taps meant for the new
          // one. Freezing its tickers also stops cursor blinks and progress
          // waves from repainting while it is only there for the transition.
          ignoring: !incoming,
          child: TickerMode(
            enabled: incoming,
            child: FadeTransition(
              opacity: fades ? animation : still,
              child: ScaleTransition(
                scale: incoming
                    ? Tween<double>(begin: scaleFrom, end: 1).animate(animation)
                    : still,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: offset,
                    end: Offset.zero,
                  ).animate(animation),
                  // Caching the page as a layer lets opacity and transforms
                  // composite it instead of re-rasterising the whole screen
                  // every frame.
                  child: RepaintBoundary(child: content),
                ),
              ),
            ),
          ),
        );
      },
      child: child,
    );
  }
}
