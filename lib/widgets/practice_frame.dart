// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import 'expressive_progress.dart';

/// Common layout frame for practice exercises (Lessons, Placement, etc.).
///
/// Provides a unified header with close button, wavy progress indicator,
/// optional header chips (e.g. Romaji toggle), animated content area,
/// and a bottom slot for feedback/actions.
class PracticeFrame extends StatelessWidget {
  const PracticeFrame({
    required this.progress,
    required this.onClose,
    required this.body,
    this.stepKey,
    this.title,
    this.headerChips,
    this.bottomBar,
    super.key,
  });

  final double progress;
  final VoidCallback onClose;
  final Widget body;

  /// Optional key to trigger step transitions in [AnimatedSwitcher].
  final Key? stepKey;

  /// Optional header title text.
  final String? title;

  /// Optional chips shown below or alongside the header (e.g. Romaji switch).
  final List<Widget>? headerChips;

  /// Optional bottom bar (e.g. [FeedbackBar]).
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final x = ExpressiveColors.of(context);
    final disableAnimations = MediaQuery.of(context).disableAnimations;

    final bar = bottomBar;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Header Row: Close Button + Wavy Progress Indicator (+ Header Chips)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ExpressiveMetrics.spacingM,
                vertical: ExpressiveMetrics.spacingS,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      // Close button with 48x48 min target
                      SizedBox(
                        width: ExpressiveMetrics.minTouchTarget,
                        height: ExpressiveMetrics.minTouchTarget,
                        child: IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: onClose,
                          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                        ),
                      ),
                      const SizedBox(width: ExpressiveMetrics.spacingS),
                      // Wavy progress bar
                      Expanded(
                        child: WavyProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                          color: Theme.of(context).colorScheme.primary,
                          trackColor: x.tileAlt,
                          height: 14,
                        ),
                      ),
                    ],
                  ),
                  if (title != null || (headerChips != null && headerChips!.isNotEmpty)) ...[
                    const SizedBox(height: ExpressiveMetrics.spacingS),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (title != null)
                          Expanded(
                            child: Text(
                              title!,
                              style: ExpressiveMetrics.subtitle(context),
                              overflow: TextOverflow.ellipsis,
                            ),
                          )
                        else
                          const Spacer(),
                        if (headerChips != null && headerChips!.isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: headerChips!,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1, thickness: 1),

            // Content Area with smooth step transition
            Expanded(
              child: disableAnimations
                  ? SizedBox(
                      key: stepKey,
                      width: double.infinity,
                      child: body,
                    )
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) {
                        final slideIn = Tween<Offset>(
                          begin: const Offset(0.05, 0.0),
                          end: Offset.zero,
                        ).animate(animation);
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: slideIn,
                            child: child,
                          ),
                        );
                      },
                      child: SizedBox(
                        key: stepKey,
                        width: double.infinity,
                        child: body,
                      ),
                    ),
            ),

            // Bottom Area for FeedbackBar or Main Action
            ?bar,
          ],
        ),
      ),
    );
  }
}
