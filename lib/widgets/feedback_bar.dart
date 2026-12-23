// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';

/// Bottom feedback banner shown after answering a question in a practice step.
///
/// Uses semantic colors from [ExpressiveColors], triggers appropriate haptic
/// feedback, and provides a prominent continue button. Falls back to localized
/// status text when no explicit [correctAnswerTitle] or [buttonText] is given.
class FeedbackBar extends StatefulWidget {
  const FeedbackBar({
    required this.isCorrect,
    required this.onContinue,
    this.correctAnswerTitle,
    this.correctAnswerSubtitle,
    this.buttonText,
    super.key,
  });

  final bool isCorrect;
  final VoidCallback onContinue;
  final String? correctAnswerTitle;
  final String? correctAnswerSubtitle;

  /// Defaults to the localized "Continue" label when null.
  final String? buttonText;

  @override
  State<FeedbackBar> createState() => _FeedbackBarState();
}

class _FeedbackBarState extends State<FeedbackBar> {
  @override
  void initState() {
    super.initState();
    _triggerHaptics();
  }

  @override
  void didUpdateWidget(FeedbackBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isCorrect != widget.isCorrect) {
      _triggerHaptics();
    }
  }

  void _triggerHaptics() {
    if (widget.isCorrect) {
      Haptics.tap();
    } else {
      Haptics.warning();
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = ExpressiveColors.of(context);
    final l10n = context.l10n;
    final isCorrect = widget.isCorrect;

    final bgColor = isCorrect ? x.successContainer : x.errorContainer;
    final fgColor = isCorrect ? x.success : x.error;
    final onBtnColor = isCorrect ? x.onSuccess : x.onError;
    final title = isCorrect
        ? l10n.t('Correct!')
        : (widget.correctAnswerTitle ?? l10n.t('Not quite'));
    final buttonText = widget.buttonText ?? l10n.t('Continue');

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(ExpressiveMetrics.radiusL),
        ),
      ),
      padding: EdgeInsets.only(
        left: ExpressiveMetrics.spacingL,
        right: ExpressiveMetrics.spacingL,
        top: ExpressiveMetrics.spacingM,
        bottom: MediaQuery.of(context).padding.bottom + ExpressiveMetrics.spacingM,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: fgColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
                  color: fgColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: ExpressiveMetrics.spacingM),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: fgColor,
                        fontSize: 18,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (!isCorrect && widget.correctAnswerSubtitle != null) ...[
                      const SizedBox(height: ExpressiveMetrics.spacingXS / 2),
                      Text(
                        widget.correctAnswerSubtitle!,
                        style: TextStyle(
                          color: fgColor.withValues(alpha: 0.9),
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ExpressiveMetrics.spacingM),
          ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: ExpressiveMetrics.minTouchTarget,
            ),
            child: FilledButton(
              onPressed: () {
                Haptics.tap();
                widget.onContinue();
              },
              style: FilledButton.styleFrom(
                backgroundColor: fgColor,
                foregroundColor: onBtnColor,
                minimumSize: const Size.fromHeight(
                  ExpressiveMetrics.minTouchTarget,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: ExpressiveMetrics.borderRadiusM,
                ),
                elevation: 0,
              ),
              child: Text(
                buttonText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
