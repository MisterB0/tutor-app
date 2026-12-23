// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_settings.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import 'figma_asset.dart';
import 'mode_toggle.dart';

/// Shared top bar for the chat and the path: menu on the left, the learning
/// mode switch in the middle and the streak on the right.
///
/// Geometry matches the chat header (368 x 44) so switching modes does not
/// move the bar. Ensures 48x48 dp touch target areas and scales cleanly down
/// to 320 dp.
class AppTopBar extends StatelessWidget {
  const AppTopBar({
    required this.mode,
    required this.onOpenMenu,
    required this.onOpenStreak,
    this.onModeChanged,
    this.streakCount,
    super.key,
  });

  final HomeMode mode;
  final VoidCallback onOpenMenu;
  final VoidCallback onOpenStreak;

  /// Null hides the switch, e.g. on pages that are not a home mode.
  final ValueChanged<HomeMode>? onModeChanged;
  final int? streakCount;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final onModeChanged = this.onModeChanged;

    return SizedBox(
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.secondary,
              borderRadius: BorderRadius.circular(ExpressiveMetrics.radiusPill + 3),
            ),
            child: const SizedBox.expand(),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 48,
            child: Semantics(
              button: true,
              label: context.l10n.t('Open menu'),
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOpenMenu,
                child: Center(
                  child: FigmaAsset(
                    'assets/icons/menu.svg',
                    width: 24,
                    height: 24,
                    color: scheme.onSecondary,
                  ),
                ),
              ),
            ),
          ),
          if (onModeChanged != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: ModeToggle(mode: mode, onChanged: onModeChanged),
              ),
            ),
          if (streakCount != null)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 88,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOpenStreak,
                child: Semantics(
                  button: true,
                  label: context.l10n.t('Open streak, {count} days', {
                    'count': streakCount,
                  }),
                  excludeSemantics: true,
                  child: Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(ExpressiveMetrics.radiusPill + 3),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                '$streakCount',
                                style: TextStyle(
                                  color: scheme.onPrimary,
                                  fontSize: 18,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 4),
                              FigmaAsset(
                                'assets/icons/fire_fill.svg',
                                width: 20,
                                height: 20,
                                color: scheme.onPrimary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
