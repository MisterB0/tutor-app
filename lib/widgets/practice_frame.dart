// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import 'expressive_components.dart';
import 'expressive_progress.dart';
import 'tight_space.dart';

/// Common layout frame for practice exercises (Lessons, Placement, etc.).
///
/// Provides a unified header with close button, wavy progress indicator,
/// optional header chips (e.g. Romaji toggle on the right), animated content area,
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
    this.showRomaji,
    this.onRomajiToggle,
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

  /// Whether Romaji is currently shown (for header chip).
  final bool? showRomaji;

  /// Callback when Romaji toggle is pressed.
  final VoidCallback? onRomajiToggle;

  static bool _isShort(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width > size.height && size.height < 500;
  }

  @override
  Widget build(BuildContext context) {
    final x = ExpressiveColors.of(context);
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final scheme = Theme.of(context).colorScheme;

    final bar = bottomBar;
    final tight = TightSpace.of(context);

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                // Header Row: Close Button + Wavy Progress Indicator + Romaji Toggle (right)
                if (tight)
                  const SizedBox.shrink()
                else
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
                                tooltip: MaterialLocalizations.of(
                                  context,
                                ).closeButtonTooltip,
                              ),
                            ),
                            const SizedBox(width: ExpressiveMetrics.spacingS),
                            // Wavy progress bar
                            Expanded(
                              child: WavyProgressIndicator(
                                value: progress.clamp(0.0, 1.0),
                                color: scheme.primary,
                                trackColor: x.tileAlt,
                                height: 14,
                              ),
                            ),
                            // Without a second line the chips move up here.
                            if (_isShort(context) && headerChips != null)
                              for (final chip in headerChips!) ...[
                                const SizedBox(
                                  width: ExpressiveMetrics.spacingS,
                                ),
                                chip,
                              ],
                            // Romaji toggle on the right
                            if (showRomaji != null &&
                                onRomajiToggle != null) ...[
                              const SizedBox(width: ExpressiveMetrics.spacingS),
                              _RomajiToggle(
                                showRomaji: showRomaji!,
                                onToggle: onRomajiToggle!,
                              ),
                            ],
                          ],
                        ),
                        // Short screens (landscape) keep the room for the exercise.
                        if (title != null && !_isShort(context)) ...[
                          const SizedBox(height: ExpressiveMetrics.spacingS),
                          Row(
                            children: [
                              // Same left edge as the step content below.
                              const SizedBox(
                                width:
                                    ExpressiveMetrics.pageHorizontal -
                                    ExpressiveMetrics.spacingM,
                              ),
                              Expanded(
                                child: Text(
                                  title!,
                                  style: ExpressiveMetrics.subtitle(context),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (headerChips != null &&
                                  headerChips!.isNotEmpty) ...[
                                const SizedBox(
                                  width: ExpressiveMetrics.spacingS,
                                ),
                                Flexible(
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    reverse: true,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: headerChips!,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                Divider(height: tight ? 0 : 1, thickness: tight ? 0 : 1),

                // Content Area with smooth step transition
                Expanded(
                  child: RepaintBoundary(
                    child: disableAnimations
                        ? SizedBox(
                            key: stepKey,
                            width: double.infinity,
                            child: body,
                          )
                        : AnimatedSwitcher(
                            duration: const Duration(milliseconds: 350),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            // Fill the available area and anchor content at the top,
                            // so shorter steps and the romaji toggle never shift the
                            // layout vertically.
                            layoutBuilder: (current, previous) => Stack(
                              fit: StackFit.expand,
                              children: <Widget>[...previous, ?current],
                            ),
                            transitionBuilder: (child, animation) {
                              final curved = CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutCubic,
                              );
                              final slideIn = Tween<Offset>(
                                begin: const Offset(0.04, 0.0),
                                end: Offset.zero,
                              ).animate(curved);
                              final scaleIn = Tween<double>(
                                begin: 0.985,
                                end: 1.0,
                              ).animate(curved);
                              return FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: slideIn,
                                  child: ScaleTransition(
                                    scale: scaleIn,
                                    child: child,
                                  ),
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
                ),

                // Bottom Area for FeedbackBar or Main Action
                ?bar,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom bar with one main action, for steps without feedback. Lines up with
/// the button of the feedback bar, so it stays put from step to step.
class PracticeActionBar extends StatelessWidget {
  const PracticeActionBar({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  static const double buttonHeight = 56;

  static ButtonStyle buttonStyle(BuildContext context) =>
      expressivePrimaryButton(context, height: buttonHeight, fontSize: 16);

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      ExpressiveMetrics.pageHorizontal,
      ExpressiveMetrics.spacingM,
      ExpressiveMetrics.pageHorizontal,
      MediaQuery.paddingOf(context).bottom + ExpressiveMetrics.spacingM,
    ),
    child: FilledButton(
      onPressed: onPressed,
      style: buttonStyle(context),
      child: Text(label, textAlign: TextAlign.center),
    ),
  );
}

/// Pill-style Romaji toggle with icon only, switches to primary color when active.
class _RomajiToggle extends StatelessWidget {
  const _RomajiToggle({required this.showRomaji, required this.onToggle});

  final bool showRomaji;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);

    return Semantics(
      toggled: showRomaji,
      button: true,
      label: context.l10n.t('Show romaji'),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(ExpressiveMetrics.radiusPill),
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(
              minWidth: ExpressiveMetrics.minTouchTarget,
              minHeight: ExpressiveMetrics.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: ExpressiveMetrics.spacingM,
              vertical: ExpressiveMetrics.spacingS,
            ),
            decoration: BoxDecoration(
              color: showRomaji
                  ? scheme.primary
                  : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(ExpressiveMetrics.radiusPill),
              border: Border.all(
                color: showRomaji ? scheme.primary : scheme.outlineVariant,
                width: 1.5,
              ),
            ),
            child: AnimatedSwitcher(
              duration: duration,
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: Icon(
                showRomaji
                    ? Icons.translate_rounded
                    : Icons.g_translate_outlined,
                key: ValueKey(showRomaji),
                size: 20,
                color: showRomaji ? scheme.onPrimary : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
