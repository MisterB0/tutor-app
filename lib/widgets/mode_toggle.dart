import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_settings.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';

/// Compact two-segment switch between the free chat and the guided path.
///
/// One thumb slides between the two equally wide segments and stretches on the
/// way. Fits narrow displays (320 dp) and large text (up to 2.0x).
class ModeToggle extends StatelessWidget {
  const ModeToggle({required this.mode, required this.onChanged, super.key});

  final HomeMode mode;
  final ValueChanged<HomeMode> onChanged;

  static const Duration duration = Duration(milliseconds: 380);

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final radius = BorderRadius.circular(ExpressiveMetrics.radiusPill);

    return Semantics(
      container: true,
      label: context.l10n.t('Learning mode'),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.6),
          borderRadius: radius,
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: TweenAnimationBuilder<double>(
            // 0 is the chat, 1 is the path.
            tween: Tween<double>(end: mode == HomeMode.path ? 1 : 0),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : duration,
            curve: Curves.easeInOutCubicEmphasized,
            builder: (context, position, _) => Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ThumbPainter(
                      position: position,
                      color: scheme.primary,
                    ),
                  ),
                ),
                // Equal flex inside an intrinsic width makes both segments as
                // wide as the longer label.
                IntrinsicWidth(
                  child: Row(
                    children: [
                      for (final (index, value) in HomeMode.values.indexed)
                        Expanded(
                          child: _Segment(
                            label: context.l10n.t(
                              value == HomeMode.chat ? 'Chat' : 'Path',
                            ),
                            selected: mode == value,
                            color: Color.lerp(
                              scheme.onPrimary,
                              scheme.onSecondary,
                              (position - index).abs().clamp(0, 1),
                            )!,
                            onTap: () => onChanged(value),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minWidth: ExpressiveMetrics.minTouchTarget,
            minHeight: 32,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: color,
                fontSize: 13,
                height: 1.1,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThumbPainter extends CustomPainter {
  const _ThumbPainter({required this.position, required this.color});

  final double position;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final half = size.width / 2;
    final stretch = math.sin(position.clamp(0, 1) * math.pi) * half * 0.18;
    final left = math.max(0.0, position * half - stretch);
    final right = math.min(size.width, position * half + half + stretch);
    canvas.drawRRect(
      RRect.fromLTRBR(
        left,
        0,
        right,
        size.height,
        Radius.circular(size.height / 2),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _ThumbPainter old) =>
      old.position != position || old.color != color;
}
