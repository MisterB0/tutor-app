// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../util/haptics.dart';

/// A slider over a few set values. The handle sticks to the nearest one, needs
/// a little pull to leave it and snaps into place when let go.
class MagneticSlider extends StatefulWidget {
  const MagneticSlider({
    required this.labels,
    required this.index,
    required this.onChanged,
    required this.semanticLabel,
    super.key,
  });

  /// One per stop, at least two, spread evenly.
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final String semanticLabel;

  /// Where the handle is drawn for a finger at [raw] (in stops): the pull of
  /// the nearest stop is strongest right next to it.
  static double magnet(double raw) {
    final stop = raw.roundToDouble();
    final away = (raw - stop) * 2;
    return stop + away * away * away / 2;
  }

  @override
  State<MagneticSlider> createState() => _MagneticSliderState();
}

class _MagneticSliderState extends State<MagneticSlider> {
  static const double _handle = 8;
  static const double _height = 56;

  /// The finger's place in stops while it is down.
  double? _drag;

  int get _last => widget.labels.length - 1;

  void _pick(int index) {
    if (index == widget.index || index < 0 || index > _last) return;
    Haptics.select();
    widget.onChanged(index);
  }

  void _move(double x, double width) {
    final raw = ((x - _height / 2) / (width - _height) * _last).clamp(
      0.0,
      _last.toDouble(),
    );
    setState(() => _drag = raw);
    _pick(raw.round());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final target = _drag == null
        ? widget.index.toDouble()
        : MagneticSlider.magnet(_drag!);
    return Semantics(
      slider: true,
      label: widget.semanticLabel,
      value: widget.labels[widget.index],
      increasedValue: widget.labels[(widget.index + 1).clamp(0, _last)],
      decreasedValue: widget.labels[(widget.index - 1).clamp(0, _last)],
      onIncrease: () => _pick(widget.index + 1),
      onDecrease: () => _pick(widget.index - 1),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          // Stops sit half a track height in from the ends.
          double at(num stop) => _height / 2 + stop / _last * (width - _height);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _move(d.localPosition.dx, width),
            onTapUp: (_) => setState(() => _drag = null),
            onHorizontalDragStart: (d) => _move(d.localPosition.dx, width),
            onHorizontalDragUpdate: (d) => _move(d.localPosition.dx, width),
            onHorizontalDragEnd: (_) => setState(() => _drag = null),
            onHorizontalDragCancel: () => setState(() => _drag = null),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: target),
              duration: still
                  ? Duration.zero
                  : Duration(milliseconds: _drag == null ? 420 : 90),
              curve: _drag == null ? Curves.easeOutBack : Curves.easeOut,
              builder: (context, value, _) {
                final x = at(value);
                Widget track(double left, double right, Color color) =>
                    Positioned(
                      left: left,
                      width: (right - left).clamp(0.0, width),
                      top: 8,
                      bottom: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    );
                return Column(
                  children: [
                    SizedBox(
                      height: _height,
                      child: Stack(
                        children: [
                          // A gap on both sides of the handle.
                          track(0, x - 10, scheme.primary),
                          track(x + 10, width, scheme.surface),
                          for (var i = 0; i <= _last; i++)
                            Positioned(
                              left: at(i) - 4,
                              top: _height / 2 - 4,
                              child: CircleAvatar(
                                radius: 4,
                                backgroundColor: at(i) < x
                                    ? scheme.onPrimary
                                    : scheme.primary,
                              ),
                            ),
                          Positioned(
                            left: x - _handle / 2,
                            top: 0,
                            bottom: 0,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              width: _drag == null ? _handle : _handle / 2,
                              margin: EdgeInsets.symmetric(
                                horizontal: _drag == null ? 0 : _handle / 4,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: BorderRadius.circular(4),
                                boxShadow: [
                                  BoxShadow(
                                    color: context.x.accent.withValues(
                                      alpha: _drag == null ? 0 : 0.9,
                                    ),
                                    blurRadius: 14,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 24,
                      child: Stack(
                        children: [
                          for (final (i, label) in widget.labels.indexed)
                            Positioned(
                              left: at(i) - _height / 2,
                              width: _height,
                              child: Text(
                                label,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                style: TextStyle(
                                  color: i == widget.index
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                  fontSize: 14,
                                  fontWeight: i == widget.index
                                      ? FontWeight.w900
                                      : FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}
