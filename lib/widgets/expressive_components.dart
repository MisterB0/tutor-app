import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Primary call-to-action button style: a tall pill in the theme's primary
/// colour.
ButtonStyle expressivePrimaryButton(
  BuildContext context, {
  double height = 64,
  double fontSize = 18,
}) {
  final scheme = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    backgroundColor: scheme.primary,
    foregroundColor: scheme.onPrimary,
    // Pale, but the label can still be read on it.
    disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.12),
    disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.65),
    minimumSize: Size.fromHeight(height),
    textStyle: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800),
  ).copyWith(
    // The pill squares off while pressed.
    shape: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.pressed)
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(18)),
            )
          : const StadiumBorder(),
    ),
  );
}

/// Secondary (tonal) pill button style.
ButtonStyle expressiveTonalButton(
  BuildContext context, {
  double height = 54,
  double fontSize = 16,
}) {
  final x = ExpressiveColors.of(context);
  return FilledButton.styleFrom(
    backgroundColor: x.tileAlt,
    foregroundColor: x.ink,
    minimumSize: Size.fromHeight(height),
    textStyle: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800),
  );
}

/// Round tonal icon button used in top bars.
class ExpressiveRoundButton extends StatelessWidget {
  const ExpressiveRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);
    return IconButton.filledTonal(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon),
      style: IconButton.styleFrom(
        backgroundColor: x.tile,
        foregroundColor: scheme.primary,
        disabledBackgroundColor: x.tile.withValues(alpha: 0.5),
        disabledForegroundColor: scheme.primary.withValues(alpha: 0.35),
        fixedSize: const Size(48, 48),
      ),
    );
  }
}

/// Tile whose corners morph while it is pressed.
///
/// A null [onTap] renders the tile disabled: it keeps its look but ignores
/// taps and is announced as disabled to assistive technology.
class ExpressiveTile extends StatefulWidget {
  const ExpressiveTile({
    required this.color,
    required this.radius,
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 8, 16),
    this.semanticLabel,
    this.selected,
    super.key,
  });

  final Color color;
  final BorderRadius radius;
  final VoidCallback? onTap;
  final Widget child;
  final EdgeInsets padding;

  /// Optional label that replaces the merged child semantics.
  final String? semanticLabel;

  /// Selection state announced to assistive technology, e.g. option tiles.
  final bool? selected;

  @override
  State<ExpressiveTile> createState() => _ExpressiveTileState();
}

class _ExpressiveTileState extends State<ExpressiveTile> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!mounted || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final pressedRadius = BorderRadius.lerp(
      widget.radius,
      BorderRadius.circular(16),
      0.45,
    )!;
    final tile = AnimatedContainer(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: _pressed && enabled ? pressedRadius : widget.radius,
      ),
      child: widget.child,
    );
    return Semantics(
      button: enabled,
      enabled: enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _setPressed(true) : null,
        onTapUp: enabled ? (_) => _setPressed(false) : null,
        onTapCancel: enabled ? () => _setPressed(false) : null,
        onTap: widget.onTap,
        child: tile,
      ),
    );
  }
}

/// Staggered spring entrance for list items.
///
/// Skips the animation when the system asks to reduce motion.
class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance({
    required this.index,
    required this.child,
    this.enabled = true,
    super.key,
  });

  final int index;
  final Widget child;

  /// Set to false for items that are rebuilt in place, e.g. selection tiles.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled || MediaQuery.of(context).disableAnimations) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + math.min(index, 8) * 70),
      curve: Curves.easeOutBack,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0).toDouble(),
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 28),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Large statistic tile with a count-up number.
class ExpressiveStatTile extends StatelessWidget {
  const ExpressiveStatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.background,
    required this.foreground,
    this.suffix = '',
    this.placeholder,
    super.key,
  });

  final IconData icon;
  final int value;
  final String label;
  final Color background;
  final Color foreground;
  final String suffix;

  /// Shown instead of the number when there is nothing to count yet.
  final String? placeholder;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: foreground,
      fontSize: 34,
      height: 1,
      fontWeight: FontWeight.w800,
    );
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foreground, size: 26),
          const SizedBox(height: 10),
          if (placeholder != null)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(placeholder!, maxLines: 1, style: style),
            )
          else if (reduceMotion)
            Text('$value$suffix', style: style)
          else
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: value.toDouble()),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (context, number, _) =>
                  Text('${number.round()}$suffix', style: style),
            ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foreground,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small pill showing a running count during a session.
class ExpressiveMiniChip extends StatelessWidget {
  const ExpressiveMiniChip({
    required this.icon,
    required this.value,
    required this.foreground,
    required this.background,
    super.key,
  });

  final IconData icon;
  final int value;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 5),
          AnimatedSwitcher(
            duration: MediaQuery.of(context).disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 220),
            transitionBuilder: (child, animation) =>
                ScaleTransition(scale: animation, child: child),
            child: Text(
              '$value',
              key: ValueKey(value),
              style: TextStyle(
                color: foreground,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Button of a connected button group. The inner corners are tight; while the
/// button is pressed its shape morphs into a full pill.
class ConnectedGroupButton extends StatefulWidget {
  const ConnectedGroupButton({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.leading,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;

  /// True for the left button of the group.
  final bool leading;
  final VoidCallback onTap;

  @override
  State<ConnectedGroupButton> createState() => _ConnectedGroupButtonState();
}

class _ConnectedGroupButtonState extends State<ConnectedGroupButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    const outer = Radius.circular(32);
    const inner = Radius.circular(10);
    final radius = _pressed
        ? BorderRadius.circular(32)
        : widget.leading
        ? const BorderRadius.only(
            topLeft: outer,
            bottomLeft: outer,
            topRight: inner,
            bottomRight: inner,
          )
        : const BorderRadius.only(
            topLeft: inner,
            bottomLeft: inner,
            topRight: outer,
            bottomRight: outer,
          );

    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          height: 64,
          decoration: BoxDecoration(
            color: widget.background,
            borderRadius: radius,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, color: widget.foreground, size: 24),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.foreground,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Section heading style used at the top of expressive pages.
TextStyle expressiveHeadline(BuildContext context, {double size = 40}) =>
    TextStyle(
      color: Theme.of(context).colorScheme.primary,
      fontSize: size,
      height: 1.05,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
    );

/// Animates its own height and width to fit [child].
///
/// [AnimatedSize] cannot run with a zero duration, so the child is shown
/// directly when the system asks to reduce motion.
class SmoothSize extends StatelessWidget {
  const SmoothSize({
    required this.child,
    this.duration = const Duration(milliseconds: 280),
    this.alignment = Alignment.topCenter,
    super.key,
  });

  final Widget child;
  final Duration duration;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(
          duration: duration,
          curve: Curves.easeOutCubic,
          alignment: alignment,
          child: child,
        );
}

/// Lets [child] slowly grow and shrink, as a sign of quiet work. Stands still
/// when animations are turned off.
class Breathing extends StatefulWidget {
  const Breathing({required this.child, super.key});

  final Widget child;

  @override
  State<Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<Breathing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 0.6,
    end: 1,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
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
