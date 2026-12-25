// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/answer_sound.dart';
import '../util/haptics.dart';
import 'expressive_components.dart';
import 'practice_frame.dart';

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
    AnswerSound.play(widget.isCorrect);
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

    final bgColor = isCorrect ? x.knowContainer : x.practiceContainer;
    final fgColor = isCorrect ? x.know : x.practice;
    final title = isCorrect
        ? l10n.t('Correct!')
        : (widget.correctAnswerTitle ?? l10n.t('Not quite'));
    final buttonText = widget.buttonText ?? l10n.t('Continue');

    return StaggeredEntrance(
      index: 0,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          ExpressiveMetrics.pageHorizontal,
          ExpressiveMetrics.spacingS,
          ExpressiveMetrics.pageHorizontal,
          MediaQuery.paddingOf(context).bottom + ExpressiveMetrics.spacingM,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        isCorrect
                            ? Icons.check_circle_rounded
                            : Icons.cancel_rounded,
                        color: fgColor,
                        size: 26,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: fgColor,
                            fontSize: 19,
                            height: 1.3,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!isCorrect && widget.correctAnswerSubtitle != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      widget.correctAnswerSubtitle!,
                      style: TextStyle(
                        color: x.ink.withValues(alpha: 0.85),
                        fontSize: 15,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: ExpressiveMetrics.spacingS),
            FilledButton(
              onPressed: () {
                Haptics.tap();
                widget.onContinue();
              },
              style: PracticeActionBar.buttonStyle(context),
              child: Text(buttonText, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
