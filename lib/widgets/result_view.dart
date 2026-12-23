// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import 'expressive_components.dart';

/// Stat metric model for displaying metrics on the result screen.
class ResultMetric {
  const ResultMetric({
    required this.icon,
    required this.value,
    required this.label,
    this.suffix = '',
  });

  final IconData icon;
  final String value;
  final String label;
  final String suffix;
}

/// Unified result screen component for completed lessons, placement tests, etc.
class ResultView extends StatelessWidget {
  const ResultView({
    required this.title,
    required this.primaryActionLabel,
    required this.onPrimaryAction,
    this.subtitle,
    this.stars = 0,
    this.scorePercentage,
    this.metrics = const [],
    this.extra,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    super.key,
  });

  final String title;
  final String? subtitle;

  /// Star score (0 to 3). If > 0, renders a star rating row.
  final int stars;

  /// Optional percentage score (0 to 100).
  final double? scorePercentage;

  /// List of metrics (e.g. Time, Mistakes, New Words).
  final List<ResultMetric> metrics;

  /// Optional content shown between the metrics and the action buttons, such
  /// as missed words or the next-up review queue.
  final Widget? extra;

  final String primaryActionLabel;
  final VoidCallback onPrimaryAction;

  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final x = ExpressiveColors.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(ExpressiveMetrics.spacingXL),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Index 0: Header & Icon/Title
            StaggeredEntrance(
              index: 0,
              child: Column(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: x.ink,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: ExpressiveMetrics.spacingS),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingXL),

            // Index 1: Rating Stars / Score
            if (stars > 0)
              StaggeredEntrance(
                index: 1,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(3, (i) {
                    final isEarned = i < stars;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6.0),
                      child: Icon(
                        isEarned ? Icons.star_rounded : Icons.star_outline_rounded,
                        size: 52,
                        color: isEarned ? x.star : scheme.outlineVariant,
                      ),
                    );
                  }),
                ),
              )
            else if (scorePercentage != null)
              StaggeredEntrance(
                index: 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ExpressiveMetrics.spacingXL,
                    vertical: ExpressiveMetrics.spacingL,
                  ),
                  decoration: BoxDecoration(
                    color: x.tile,
                    borderRadius: ExpressiveMetrics.borderRadiusXL,
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${scorePercentage!.round()}%',
                        style: TextStyle(
                          color: x.ink,
                          fontSize: 48,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        context.l10n.t('Result'),
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: ExpressiveMetrics.spacingXXL),

            // Index 2: Metrics Grid / Row
            if (metrics.isNotEmpty)
              StaggeredEntrance(
                index: 2,
                child: Wrap(
                  spacing: ExpressiveMetrics.spacingM,
                  runSpacing: ExpressiveMetrics.spacingM,
                  alignment: WrapAlignment.center,
                  children: metrics.map((m) {
                    final parsedInt = int.tryParse(m.value);
                    return SizedBox(
                      width: 130,
                      child: ExpressiveStatTile(
                        icon: m.icon,
                        value: parsedInt ?? 0,
                        placeholder: parsedInt == null ? m.value : null,
                        label: m.label,
                        background: x.tile,
                        foreground: x.ink,
                        suffix: m.suffix,
                      ),
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: ExpressiveMetrics.spacingXXL),

            if (extra != null) ...[
              StaggeredEntrance(
                index: 3,
                child: SizedBox(width: double.infinity, child: extra),
              ),
              const SizedBox(height: ExpressiveMetrics.spacingXXL),
            ],

            // Index 3: Primary Action
            StaggeredEntrance(
              index: 3,
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Haptics.tap();
                    onPrimaryAction();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    minimumSize: const Size.fromHeight(
                      ExpressiveMetrics.minTouchTarget + 4,
                    ),
                    shape: const RoundedRectangleBorder(
                      borderRadius: ExpressiveMetrics.borderRadiusL,
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    primaryActionLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),

            // Index 4: Secondary Action (Optional)
            if (secondaryActionLabel != null && onSecondaryAction != null) ...[
              const SizedBox(height: ExpressiveMetrics.spacingM),
              StaggeredEntrance(
                index: 4,
                child: SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () {
                      Haptics.tap();
                      onSecondaryAction!();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.onSurfaceVariant,
                      minimumSize: const Size.fromHeight(
                        ExpressiveMetrics.minTouchTarget,
                      ),
                      shape: const RoundedRectangleBorder(
                        borderRadius: ExpressiveMetrics.borderRadiusL,
                      ),
                    ),
                    child: Text(
                      secondaryActionLabel!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
