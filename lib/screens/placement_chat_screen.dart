import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../path/path_models.dart';
import '../path/placement.dart';
import '../path/path_order.dart';
import '../path/placement_interview.dart';
import '../study/learning_language.dart';
import '../theme/app_theme.dart';
import '../theme/expressive_metrics.dart';
import '../util/haptics.dart';
import '../widgets/expressive_components.dart';
import '../widgets/practice_frame.dart';
import '../widgets/slow_hint.dart';
import '../widgets/tight_space.dart';

/// Path onboarding as a chat with the tutor.
class PlacementChatScreen extends StatefulWidget {
  const PlacementChatScreen({
    required this.curriculum,
    required this.ask,
    required this.onCompleted,
    required this.onUseQuickTest,
    required this.onBack,
    super.key,
  });

  final PathCurriculum curriculum;
  final AskInterviewer ask;
  final ValueChanged<PlacementResult> onCompleted;

  /// Switches to the fixed placement, which needs no model.
  final VoidCallback onUseQuickTest;
  final VoidCallback onBack;

  @override
  State<PlacementChatScreen> createState() => _PlacementChatScreenState();
}

class _PlacementChatScreenState extends State<PlacementChatScreen> {
  PlacementInterview? _interview;
  final TextEditingController _input = TextEditingController();
  bool _leaveDialogOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_interview != null) return;
    final interview = _interview = PlacementInterview(
      curriculum: widget.curriculum,
      language: context.l10n.language.englishName,
      ask: widget.ask,
      learning: LearningLanguage.current,
      translate: context.l10n.t,
    )..addListener(() => setState(() {}));
    // The first notification must not arrive during this build.
    scheduleMicrotask(() {
      if (mounted) unawaited(interview.start());
    });
  }

  @override
  void dispose() {
    _interview?.dispose();
    _input.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty || _interview!.phase != InterviewPhase.waiting) return;
    Haptics.tap();
    _input.clear();
    unawaited(_interview!.answer(text));
  }

  Future<void> _requestClose() async {
    if (_leaveDialogOpen) return;
    if (_interview!.answers == 0) return widget.onBack();
    _leaveDialogOpen = true;
    final l10n = context.l10n;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: const RoundedRectangleBorder(
          borderRadius: ExpressiveMetrics.borderRadiusL,
        ),
        title: Text(l10n.t('Leave placement?')),
        content: Text(l10n.t('Your placement progress will be lost.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.t('Leave')),
          ),
        ],
      ),
    );
    _leaveDialogOpen = false;
    if (leave == true && mounted) widget.onBack();
  }

  @override
  Widget build(BuildContext context) {
    final interview = _interview!;
    final entries = <Widget>[
      for (final (index, message) in interview.messages.indexed)
        _Bubble(
          key: ValueKey(index),
          fromLearner: message.fromLearner,
          text: message.text,
        ),
      // Takes the key of the message it turns into, so the finished text
      // stays in the same bubble.
      if (interview.phase == InterviewPhase.asking ||
          interview.phase == InterviewPhase.summarizing)
        _Bubble(
          key: ValueKey(interview.messages.length),
          fromLearner: false,
          text: interview.liveText,
        ),
      if (interview.arranging)
        Padding(
          padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
          child: Text(
            context.l10n.t('Arranging your path for you …'),
            style: ExpressiveMetrics.bodyMedium(context),
          ),
        ),
      // Keyed per wait, so every answer gets its own patience.
      if (interview.phase == InterviewPhase.asking &&
              interview.liveText.isEmpty ||
          interview.phase == InterviewPhase.summarizing)
        SlowHint(key: ValueKey('slow-${interview.messages.length}')),
      if (interview.result case final result?)
        _ResultCard(
          key: const ValueKey('result'),
          result: result,
          curriculum: widget.curriculum,
        ),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestClose());
      },
      child: PracticeFrame(
        progress: interview.progress,
        onClose: () => unawaited(_requestClose()),
        title: context.l10n.t('Getting to know you'),
        stepKey: const ValueKey('placement-chat'),
        body: ListView(
          reverse: true,
          padding: const EdgeInsets.all(ExpressiveMetrics.pageHorizontal),
          children: entries.reversed.toList(growable: false),
        ),
        bottomBar: SmoothSize(child: _buildBottom(context, interview)),
      ),
    );
  }

  Widget _buildBottom(BuildContext context, PlacementInterview interview) {
    final l10n = context.l10n;
    final result = interview.result;
    if (result != null) {
      return PracticeActionBar(
        label: l10n.t('Start my path'),
        onPressed: () => widget.onCompleted(result),
      );
    }
    if (interview.phase == InterviewPhase.failed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: ExpressiveMetrics.pagePadding,
            child: Text(
              l10n.t('The tutor could not answer.'),
              textAlign: TextAlign.center,
              style: ExpressiveMetrics.bodyMedium(context),
            ),
          ),
          _TextAction(
            label: l10n.t('Take the quick test instead'),
            onPressed: widget.onUseQuickTest,
          ),
          PracticeActionBar(
            label: l10n.t('Try again'),
            onPressed: () => unawaited(interview.retry()),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (TightSpace.of(context))
          const SizedBox.shrink()
        else if (interview.answers == 0)
          _TextAction(
            label: l10n.t('Take the quick test instead'),
            onPressed: widget.onUseQuickTest,
          )
        else if (interview.canFinish)
          _TextAction(
            label: l10n.t('Finish now'),
            onPressed: () => unawaited(interview.finish()),
          ),
        if (interview.choices.isNotEmpty)
          _Choices(
            choices: interview.choices,
            onChosen: (choice) {
              Haptics.tap();
              _input.clear();
              unawaited(interview.answer(choice));
            },
          )
        else
          // Keeps the keyboard while the line above comes and goes.
          _Composer(
            key: const ValueKey('composer'),
            controller: _input,
            enabled: interview.phase == InterviewPhase.waiting,
            onSend: _send,
          ),
      ],
    );
  }
}

/// The answers of a fixed question, one button each.
class _Choices extends StatelessWidget {
  const _Choices({required this.choices, required this.onChosen});

  final List<String> choices;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.4,
    ),
    child: SingleChildScrollView(
      padding: ExpressiveMetrics.pagePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final choice in choices)
            Padding(
              padding: const EdgeInsets.only(
                top: ExpressiveMetrics.spacingS,
              ),
              child: FilledButton.tonal(
                onPressed: () => onChosen(choice),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, ExpressiveMetrics.minTouchTarget),
                ),
                child: Text(choice, textAlign: TextAlign.center),
              ),
            ),
        ],
      ),
    ),
  );
}

class _TextAction extends StatelessWidget {
  const _TextAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () {
      Haptics.tap();
      onPressed();
    },
    style: TextButton.styleFrom(
      foregroundColor: context.scheme.onSurfaceVariant,
      minimumSize: const Size(0, ExpressiveMetrics.minTouchTarget),
      shape: const StadiumBorder(),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.fromLearner, required this.text, super.key});

  final bool fromLearner;

  /// Empty while the tutor has not written anything yet.
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final x = ExpressiveColors.of(context);
    const round = Radius.circular(ExpressiveMetrics.radiusL);
    const tail = Radius.circular(6);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
      child: Align(
        alignment: fromLearner ? Alignment.centerRight : Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.scale(
              scale: 0.9 + 0.1 * value,
              alignment: fromLearner
                  ? Alignment.bottomRight
                  : Alignment.bottomLeft,
              child: child,
            ),
          ),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 300),
            padding: const EdgeInsets.symmetric(
              horizontal: ExpressiveMetrics.spacingL,
              vertical: ExpressiveMetrics.spacingM,
            ),
            decoration: BoxDecoration(
              color: fromLearner ? scheme.primary : x.tile,
              borderRadius: BorderRadius.only(
                topLeft: round,
                topRight: round,
                bottomLeft: fromLearner ? round : tail,
                bottomRight: fromLearner ? tail : round,
              ),
            ),
            child: SmoothSize(
              duration: const Duration(milliseconds: 180),
              alignment: Alignment.topLeft,
              child: text.isEmpty
                  ? _TypingDots(color: scheme.primary)
                  : Text(
                      text,
                      style: TextStyle(
                        color: fromLearner ? scheme.onPrimary : x.ink,
                        fontSize: 16,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Three dots that swell one after another while the tutor thinks.
class _TypingDots extends StatefulWidget {
  const _TypingDots({required this.color});

  final Color color;

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.t('Thinking'),
    child: SizedBox(
      height: 22,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < 3; index++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5),
              child: ScaleTransition(
                scale:
                    TweenSequence<double>([
                      TweenSequenceItem(
                        tween: Tween(begin: 0.6, end: 1),
                        weight: 1,
                      ),
                      TweenSequenceItem(
                        tween: Tween(begin: 1, end: 0.6),
                        weight: 1,
                      ),
                    ]).animate(
                      CurvedAnimation(
                        parent: _controller,
                        curve: Interval(index * 0.2, 0.6 + index * 0.2),
                      ),
                    ),
                child: SizedBox.square(
                  dimension: 9,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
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

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.enabled,
    required this.onSend,
    super.key,
  });

  final TextEditingController controller;

  /// Typing stays possible while the tutor writes; only sending waits.
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        ExpressiveMetrics.pageHorizontal,
        ExpressiveMetrics.spacingS,
        ExpressiveMetrics.pageHorizontal,
        TightSpace.of(context)
            ? ExpressiveMetrics.spacingXS
            : MediaQuery.paddingOf(context).bottom + ExpressiveMetrics.spacingM,
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.fromLTRB(20, 4, 4, 4),
        decoration: BoxDecoration(
          color: scheme.secondary,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                maxLength: 400,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                cursorColor: scheme.onSecondary,
                style: TextStyle(color: scheme.onSecondary, fontSize: 16),
                decoration: InputDecoration(
                  isCollapsed: true,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: ExpressiveMetrics.spacingS,
                  ),
                  border: InputBorder.none,
                  counterText: '',
                  hintText: context.l10n.t('Your answer'),
                  hintStyle: TextStyle(
                    color: scheme.onSecondary.withValues(alpha: 0.65),
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(width: ExpressiveMetrics.spacingS),
            IconButton(
              tooltip: context.l10n.t('Send message'),
              onPressed: enabled ? onSend : null,
              icon: const Icon(Icons.arrow_upward_rounded),
              style: IconButton.styleFrom(
                fixedSize: const Size.square(ExpressiveMetrics.minTouchTarget),
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                disabledBackgroundColor: scheme.primary.withValues(alpha: 0.35),
                disabledForegroundColor: scheme.onPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.result,
    required this.curriculum,
    super.key,
  });

  final PathCurriculum curriculum;

  final PlacementResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final x = ExpressiveColors.of(context);
    final ahead = unitsAhead(curriculum, result);
    final unit = ahead.firstOrNull ?? result.startUnit;
    // The topics that follow, shown so the learner sees the order fits them.
    final basics = {
      for (final unit in curriculum.units.take(basicUnits(curriculum))) unit.id,
    };
    final topics = [
      for (final unit
          in ahead.skip(1).where((unit) => !basics.contains(unit.id)).take(3))
        unit.title,
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: ExpressiveMetrics.spacingM),
      padding: const EdgeInsets.all(ExpressiveMetrics.pageHorizontal),
      decoration: BoxDecoration(
        color: x.tile,
        borderRadius: ExpressiveMetrics.borderRadiusXL,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.t('Your starting point'),
            style: ExpressiveMetrics.subtitle(context),
          ),
          const SizedBox(height: ExpressiveMetrics.spacingXS),
          Text(
            '${l10n.t('Unit {number}', {'number': unit.order})}: ${unit.title}',
            style: ExpressiveMetrics.titleLarge(context),
          ),
          const SizedBox(height: ExpressiveMetrics.spacingXS),
          Text(unit.subtitle, style: ExpressiveMetrics.bodyMedium(context)),
          if (topics.isNotEmpty) ...[
            const SizedBox(height: ExpressiveMetrics.spacingM),
            Text(
              l10n.t('After that: {topics}', {'topics': topics.join(', ')}),
              style: ExpressiveMetrics.subtitle(context),
            ),
          ],
          const SizedBox(height: ExpressiveMetrics.spacingM),
          Text(
            l10n.t(
              'Your answers also shape the sentences in your lessons. You can skip ahead on the path at any time.',
            ),
            style: ExpressiveMetrics.bodyMedium(context),
          ),
        ],
      ),
    );
  }
}
