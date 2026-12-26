// ignore: deprecated_member_use
import '../study/learning_language.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_settings.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import 'figma_asset.dart';
import 'mode_toggle.dart';

/// Top bar of the chat, the path and the streak page: menu on the left, the
/// learning mode switch in the middle and the streak on the right.
///
/// The shell keeps a single bar above these pages, so the bar itself never
/// moves and only its content changes. Scales cleanly down to 320 dp.
class AppTopBar extends StatelessWidget {
  const AppTopBar({
    required this.mode,
    required this.onModeChanged,
    required this.onOpenMenu,
    required this.onOpenStreak,
    required this.onCloseStreak,
    this.streakOpen = false,
    this.streakCount,
    super.key,
  });

  final HomeMode mode;
  final ValueChanged<HomeMode> onModeChanged;
  final VoidCallback onOpenMenu;
  final VoidCallback onOpenStreak;
  final VoidCallback onCloseStreak;

  /// Shows the streak title and a close button instead of the switch.
  final bool streakOpen;

  /// Null hides the streak bubble.
  final int? streakCount;

  static const double height = 44;

  /// Distance from the page edges.
  static const double sideInset = 16;
  static const double topInset = 8;

  /// Even gap between the bar and the bubbles inside it.
  static const double bubbleInset = 3;

  /// Page space covered by the bar.
  static const double pageInset = topInset + height + bubbleInset + 1;

  /// Where the streak bubble sits on a page of [size]. The streak page grows
  /// out of this spot.
  static Rect streakBubbleRect(Size size) => Rect.fromLTWH(
    size.width - sideInset - bubbleInset - 68,
    topInset + bubbleInset,
    68,
    height - 2 * bubbleInset,
  );

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final l10n = context.l10n;
    final streakCount = this.streakCount;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 320);

    Widget morph(Widget child) => AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.8, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: child,
    );

    return SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.secondary,
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 48,
            child: Semantics(
              button: true,
              label: l10n.t(streakOpen ? 'Close streak page' : 'Open menu'),
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: streakOpen ? onCloseStreak : onOpenMenu,
                child: Center(
                  child: morph(
                    streakOpen
                        ? Icon(
                            Icons.close_rounded,
                            key: const ValueKey('close'),
                            size: 24,
                            color: scheme.onSecondary,
                          )
                        : FigmaAsset(
                            'assets/icons/menu.svg',
                            key: const ValueKey('menu'),
                            width: 24,
                            height: 24,
                            color: scheme.onSecondary,
                          ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: bubbleInset),
            child: morph(
              streakOpen
                  ? Text(
                      l10n.t('Streak'),
                      key: const ValueKey('streak-title'),
                      style: TextStyle(
                        color: scheme.onSecondary,
                        fontSize: 18,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    )
                  // Only Japanese has a learning path to switch to.
                  : !LearningLanguage.current.isJapanese
                  ? Center(
                      key: const ValueKey('learning-language'),
                      child: Text(
                        LearningLanguage.current.nativeName,
                        style: TextStyle(
                          color: scheme.onSecondary,
                          fontSize: 18,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  : ModeToggle(
                      key: const ValueKey('mode-toggle'),
                      mode: mode,
                      onChanged: onModeChanged,
                    ),
            ),
          ),
          if (streakCount != null)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: streakOpen ? onCloseStreak : onOpenStreak,
                child: Semantics(
                  button: true,
                  label: streakOpen
                      ? l10n.t('Close streak page')
                      : l10n.t('Open streak, {count} days', {
                          'count': streakCount,
                        }),
                  excludeSemantics: true,
                  child: Container(
                    margin: const EdgeInsets.all(bubbleInset),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    constraints: const BoxConstraints(
                      minWidth: 68,
                      maxWidth: 88,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(
                        ExpressiveMetrics.radiusPill,
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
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
        ],
      ),
    );
  }
}

/// Title bar of the menu and the settings above it. Has the place and size of
/// [AppTopBar], so the bubble stays put when one page opens over another.
class PageTitleBar extends StatelessWidget {
  const PageTitleBar({
    required this.title,
    required this.closeLabel,
    required this.onClose,
    this.centerTitle = true,
    super.key,
  });

  final String title;
  final String closeLabel;
  final VoidCallback onClose;
  final bool centerTitle;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Positioned(
      left: AppTopBar.sideInset,
      right: AppTopBar.sideInset,
      top: AppTopBar.topInset,
      height: AppTopBar.height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.secondary,
          borderRadius: BorderRadius.circular(AppTopBar.height / 2),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Align(
                alignment: centerTitle
                    ? Alignment.center
                    : AlignmentDirectional.centerStart,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSecondary,
                    fontSize: 18,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Semantics(
                button: true,
                label: closeLabel,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Haptics.tap();
                    onClose();
                  },
                  // A square as high as the bar centres the cross in the
                  // round end of the bubble.
                  child: SizedBox.square(
                    dimension: AppTopBar.height,
                    child: Icon(
                      Icons.close_rounded,
                      size: 24,
                      color: scheme.onSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
