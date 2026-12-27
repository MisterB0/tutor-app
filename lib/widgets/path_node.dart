import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_models.dart';
import '../path/path_progress.dart';
import '../theme/app_theme.dart';
import 'preparation_sign.dart';

/// One node on the path: a round button with state, type icon and stars or kana
/// progress underneath.
///
/// The widget paints outside its 64 px circle (start bubble above, labels
/// below), so the track has to place it with `Clip.none`.
class PathNodeButton extends StatelessWidget {
  const PathNodeButton({
    required this.snapshot,
    required this.onTap,
    this.size = 64,
    this.preparation = PathPreparation.none,
    super.key,
  });

  final PathNodeSnapshot snapshot;
  final VoidCallback onTap;
  final double size;

  /// Shown at the top left until the lesson is done.
  final PathPreparation preparation;

  PathPreparation get _shownPreparation =>
      snapshot.isDone ? PathPreparation.none : preparation;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    final node = snapshot.node;
    final percent = (snapshot.kanaRatio * 100).round();

    final circle = switch (snapshot.state) {
      PathNodeState.needsReview => _nodeCircle(
        context,
        background: scheme.primary,
        foreground: scheme.onPrimary,
        icon: _iconFor(node.kind, scheme.onPrimary),
        ring: scheme.secondary,
        badgeIcon: Icons.refresh_rounded,
        badgeColor: scheme.secondary,
        badgeForeground: scheme.onSecondary,
      ),
      PathNodeState.done =>
        snapshot.isSkipped
            ? _nodeCircle(
                context,
                background: x.tileAlt,
                foreground: scheme.onSurfaceVariant,
                icon: _iconFor(node.kind, scheme.onSurfaceVariant),
                border: scheme.outlineVariant,
                badgeIcon: Icons.fast_forward_rounded,
                badgeColor: scheme.onSurfaceVariant,
              )
            : _nodeCircle(
                context,
                // A finished node grows into its own soft shape.
                shape: _doneShape(node.id),
                background: scheme.primary,
                foreground: scheme.onPrimary,
                icon: _iconFor(node.kind, scheme.onPrimary),
              ),
      PathNodeState.current => _nodeCircle(
        context,
        background: scheme.primary,
        foreground: scheme.onPrimary,
        icon: _iconFor(node.kind, scheme.onPrimary),
        ring: scheme.secondary,
      ),
      PathNodeState.locked => _nodeCircle(
        context,
        // Opaque, so the path line does not shine through the node.
        background: Color.alphaBlend(
          x.tileAlt.withValues(alpha: 0.55),
          scheme.surface,
        ),
        foreground: x.ink.withValues(alpha: 0.4),
        icon: _iconFor(node.kind, x.ink.withValues(alpha: 0.4)),
        border: scheme.outlineVariant.withValues(alpha: 0.5),
        lockBadge: true,
      ),
    };

    return Semantics(
      button: true,
      label: [
        _label(context),
        ?preparationLabel(context, _shownPreparation),
      ].join(', '),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 96,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Positioned(
                top: -34,
                left: 0,
                right: 0,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: _morphDuration(context),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: animation,
                      alignment: Alignment.bottomCenter,
                      child: child,
                    ),
                    child: snapshot.isCurrent
                        ? _StartBubble(
                            color: scheme.secondary,
                            onColor: scheme.onSecondary,
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                child: _StatePop(
                  state: snapshot.state,
                  popOnEnter: snapshot.isCurrent,
                  child: circle,
                ),
              ),
              Positioned(
                left: (96 - size) / 2 - 4,
                top: -4,
                child: PreparationSign(preparation: _shownPreparation),
              ),
              Positioned(
                top: size + 2,
                left: 0,
                right: 0,
                child: node.isKana
                    ? Center(
                        child: Text(
                          '$percent%',
                          style: TextStyle(
                            color: snapshot.isDone
                                ? scheme.primary
                                : scheme.onSurfaceVariant.withValues(
                                    alpha: 0.7,
                                  ),
                            fontSize: 11,
                            height: 1,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : snapshot.isSkipped
                    ? Center(
                        child: Text(
                          context.l10n.t('Skipped'),
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 10,
                            height: 1,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : Center(
                        child: AnimatedSwitcher(
                          duration: _morphDuration(context),
                          switchInCurve: Curves.easeOutBack,
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(scale: animation, child: child),
                          child: _Stars(
                            key: ValueKey(snapshot.stars),
                            count: snapshot.stars,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nodeCircle(
    BuildContext context, {
    required Color background,
    required Color foreground,
    required Widget icon,
    Color? ring,
    Color? border,
    bool lockBadge = false,
    IconData? badgeIcon,
    Color? badgeColor,
    Color? badgeForeground,
    OutlinedBorder shape = const CircleBorder(),
  }) {
    final scheme = context.scheme;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (snapshot.isCurrent)
            Positioned(
              left: -22,
              top: -22,
              width: size + 44,
              height: size + 44,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      ExpressiveColors.of(context).accent,
                      ExpressiveColors.of(context).accent.withValues(alpha: 0),
                    ],
                    stops: const [0.45, 1],
                  ),
                ),
              ),
            ),
          Positioned(
            left: -7,
            top: -7,
            width: size + 14,
            height: size + 14,
            child: AnimatedSwitcher(
              duration: _morphDuration(context),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: ring == null
                  ? const SizedBox.shrink()
                  : CustomPaint(
                      key: ValueKey(ring),
                      size: Size(size + 14, size + 14),
                      painter: _WavyRingPainter(color: ring),
                    ),
            ),
          ),
          AnimatedContainer(
            duration: _morphDuration(context),
            curve: Curves.easeOutCubic,
            width: size,
            height: size,
            decoration: ShapeDecoration(
              color: background,
              shape: shape.copyWith(
                side: border == null
                    ? BorderSide.none
                    : BorderSide(color: border, width: 1.5),
              ),
            ),
            alignment: Alignment.center,
            child: icon,
          ),
          if (lockBadge)
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: scheme.surface,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.lock_rounded,
                  size: 12,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
            )
          else if (badgeIcon != null)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: badgeColor ?? scheme.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.surface, width: 2),
                ),
                alignment: Alignment.center,
                child: Icon(
                  badgeIcon,
                  size: 12,
                  color:
                      badgeForeground ??
                      (badgeColor == null ? scheme.onSurface : scheme.surface),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The same node always gets the same shape.
  static OutlinedBorder _doneShape(String id) {
    final seed = id.codeUnits.fold(0, (sum, unit) => sum + unit);
    return StarBorder(
      points: const [4.0, 6.0, 8.0, 10.0][seed % 4],
      innerRadiusRatio: const [0.78, 0.84, 0.88, 0.9][seed % 4],
      pointRounding: 0.6,
      valleyRounding: 0.4,
    );
  }

  Widget _iconFor(PathNodeKind kind, Color color) => switch (kind) {
    PathNodeKind.kana when snapshot.node.isKanaReview => Icon(
      Icons.refresh_rounded,
      color: color,
      size: 28,
    ),
    PathNodeKind.kana => Text(
      'あ',
      style: TextStyle(
        color: color,
        fontSize: 26,
        height: 1.1,
        fontWeight: FontWeight.w800,
      ),
    ),
    PathNodeKind.review => Icon(Icons.refresh_rounded, color: color, size: 28),
    PathNodeKind.lesson => Icon(
      Icons.menu_book_rounded,
      color: color,
      size: 26,
    ),
  };

  String _label(BuildContext context) {
    final title = snapshot.node.title;
    if (snapshot.isLocked) {
      return context.l10n.t('{title}, locked', {'title': title});
    }
    if (snapshot.isSkipped) {
      return context.l10n.t('{title}, skipped', {'title': title});
    }
    if (snapshot.isNeedsReview) {
      return context.l10n.t('{title}, needs review', {'title': title});
    }
    final percent = (snapshot.kanaRatio * 100).round();
    if (snapshot.node.isKana) {
      return snapshot.isDone
          ? context.l10n.t('{title}, done, {percent} percent mastered', {
              'title': title,
              'percent': percent,
            })
          : context.l10n.t('{title}, current, {percent} percent mastered', {
              'title': title,
              'percent': percent,
            });
    }
    if (snapshot.isDone) {
      return context.l10n.t('{title}, done, {stars} stars', {
        'title': title,
        'stars': snapshot.stars,
      });
    }
    return context.l10n.t('{title}, current', {'title': title});
  }
}

/// Time a node takes to change from one state to the next.
Duration _morphDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 520);

/// Lets a node spring once when its state changes, for example when a lesson
/// was finished or the next one opened.
class _StatePop extends StatefulWidget {
  const _StatePop({
    required this.state,
    required this.popOnEnter,
    required this.child,
  });

  final PathNodeState state;
  final bool popOnEnter;
  final Widget child;

  @override
  State<_StatePop> createState() => _StatePopState();
}

class _StatePopState extends State<_StatePop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 780),
    value: 1,
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 0.86,
    end: 1,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.elasticOut));
  bool _entered = false;

  void _pop() {
    if (!MediaQuery.disableAnimationsOf(context)) _controller.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entered) return;
    _entered = true;
    if (widget.popOnEnter) _pop();
  }

  @override
  void didUpdateWidget(covariant _StatePop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) _pop();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}

class _StartBubble extends StatelessWidget {
  const _StartBubble({required this.color, required this.onColor});

  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.all(Radius.circular(10)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            child: Text(
              context.l10n.t('Start'),
              style: TextStyle(
                color: onColor,
                fontSize: 10,
                height: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -3),
          child: Transform.rotate(
            angle: 0.7853981634,
            child: SizedBox(
              width: 7,
              height: 7,
              child: DecoratedBox(decoration: BoxDecoration(color: color)),
            ),
          ),
        ),
      ],
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < 3; index++)
          Icon(
            index < count ? Icons.star_rounded : Icons.star_outline_rounded,
            size: 13,
            color: index < count
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.7),
          ),
      ],
    );
  }
}

/// A gently wavy circle used as the expressive border of the current node.
class _WavyRingPainter extends CustomPainter {
  const _WavyRingPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.width / 2 - 2;
    final path = Path();
    const steps = 84;
    for (var index = 0; index <= steps; index++) {
      final angle = index / steps * 2 * math.pi;
      final wave = 1.8 * (0.5 + 0.5 * math.sin(angle * 7));
      final point =
          centre + Offset(math.cos(angle), math.sin(angle)) * (radius - wave);
      if (index == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _WavyRingPainter old) => old.color != color;
}
