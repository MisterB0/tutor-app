// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_settings.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';

/// Compact two-segment switch between the free chat and the guided path.
///
/// Designed to fit gracefully on narrow displays (320 dp) and under large text
/// scaling (up to 2.0x) without clipping or overflowing.
class ModeToggle extends StatelessWidget {
  const ModeToggle({required this.mode, required this.onChanged, super.key});

  final HomeMode mode;
  final ValueChanged<HomeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return Semantics(
      container: true,
      label: context.l10n.t('Learning mode'),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(ExpressiveMetrics.radiusPill + 3),
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Segment(
                label: context.l10n.t('Chat'),
                icon: Icons.chat_bubble_outline_rounded,
                selected: mode == HomeMode.chat,
                reduceMotion: reduceMotion,
                onTap: () => onChanged(HomeMode.chat),
              ),
              _Segment(
                label: context.l10n.t('Path'),
                icon: Icons.route_rounded,
                selected: mode == HomeMode.path,
                reduceMotion: reduceMotion,
                onTap: () => onChanged(HomeMode.path),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.reduceMotion,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: ExpressiveMetrics.minTouchTarget,
            minHeight: 36,
          ),
          child: AnimatedContainer(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? scheme.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(ExpressiveMetrics.radiusPill),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: selected ? scheme.onPrimary : scheme.onSecondary,
                  fontSize: 13,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
