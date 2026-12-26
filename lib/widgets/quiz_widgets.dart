import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'japanese_text.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../util/japanese_tts.dart';
import 'expressive_components.dart';

/// Reads [text] slowly; sits next to the normal listen button.
class SlowSpeakButton extends StatelessWidget {
  const SlowSpeakButton(this.text, {this.small = false, super.key});

  final String text;

  /// Next to a small speaker icon rather than a big play button.
  final bool small;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    onPressed: () =>
        unawaited(JapaneseTts.instance.speak(text, slow: true)),
    tooltip: context.l10n.t('Read slowly'),
    iconSize: small ? 20 : 26,
    style: IconButton.styleFrom(
      fixedSize: small ? const Size(40, 40) : const Size(56, 56),
    ),
    icon: const Icon(Icons.slow_motion_video_rounded),
  );
}

enum QuizOptionStatus { idle, selected, correct, wrong, dimmed }

class QuizTileColors {
  const QuizTileColors({
    required this.background,
    required this.border,
    required this.badge,
    required this.badgeText,
    required this.text,
  });

  final Color background;
  final Color border;
  final Color badge;
  final Color badgeText;
  final Color text;
}

double _fontSizeFor(String text) {
  final length = text.runes.length;
  if (length <= 24) return 32;
  if (length <= 60) return 26;
  if (length <= 120) return 22;
  return 19;
}

/// Colours of an answer tile, shared by the quiz and the learning path.
QuizTileColors quizTileColors(BuildContext context, QuizOptionStatus status) {
  final scheme = Theme.of(context).colorScheme;
  final x = ExpressiveColors.of(context);
  switch (status) {
    case QuizOptionStatus.idle:
      return QuizTileColors(
        background: x.tile,
        border: Colors.transparent,
        badge: scheme.primary.withValues(alpha: 0.14),
        badgeText: scheme.primary,
        text: x.ink,
      );
    case QuizOptionStatus.selected:
      return QuizTileColors(
        background: x.tileAlt,
        border: scheme.primary,
        badge: scheme.primary,
        badgeText: scheme.onPrimary,
        text: x.ink,
      );
    case QuizOptionStatus.correct:
      return QuizTileColors(
        background: x.knowContainer,
        border: x.know,
        badge: x.know,
        badgeText: x.onKnow,
        text: x.ink,
      );
    case QuizOptionStatus.wrong:
      return QuizTileColors(
        background: x.practiceContainer,
        border: x.practice,
        badge: x.practice,
        badgeText: x.onPractice,
        text: x.ink,
      );
    case QuizOptionStatus.dimmed:
      return QuizTileColors(
        background: x.tile.withValues(alpha: 0.55),
        border: Colors.transparent,
        badge: scheme.primary.withValues(alpha: 0.08),
        badgeText: scheme.primary.withValues(alpha: 0.5),
        text: x.ink.withValues(alpha: 0.55),
      );
  }
}

/// The question card on top of a quiz or a path exercise.
class QuizPromptCard extends StatelessWidget {
  const QuizPromptCard({
    this.label,
    this.text,
    this.detail,
    this.child,
    super.key,
  });

  final String? label;
  final String? text;

  /// Smaller second line, e.g. romaji or the translation.
  final String? detail;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = this.text;
    final detail = this.detail;
    final label = this.label;
    final child = this.child;
    final compact = MediaQuery.sizeOf(context).height < 700;
    return StaggeredEntrance(
      index: 0,
      child: Container(
        width: double.infinity,
        padding: compact
            ? const EdgeInsets.fromLTRB(18, 14, 18, 16)
            : const EdgeInsets.fromLTRB(24, 20, 24, 24),
        decoration: BoxDecoration(
          color: scheme.primary,
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: (dark ? Colors.black : scheme.primary).withValues(
                alpha: dark ? 0.35 : 0.22,
              ),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (label != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: scheme.onPrimary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: scheme.onPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            if (text != null) ...[
              if (label != null) const SizedBox(height: 14),
              JapaneseText(
                text,
                style: TextStyle(
                  color: scheme.onPrimary,
                  fontSize: _fontSizeFor(text) * (compact ? 0.82 : 1),
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            if (detail != null) ...[
              const SizedBox(height: 8),
              Text(
                detail,
                style: TextStyle(
                  color: scheme.onPrimary.withValues(alpha: 0.85),
                  fontSize: 15,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (child != null) ...[const SizedBox(height: 16), child],
          ],
        ),
      ),
    );
  }
}

/// Answer tiles below each other, or two per row when there is room.
class QuizOptions extends StatelessWidget {
  const QuizOptions({required this.children, super.key});

  final List<Widget> children;

  static const double _gap = 10;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth >= 560
          ? (constraints.maxWidth - _gap) / 2
          : constraints.maxWidth;
      return Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

/// Option tile with TTS support for Japanese text.
class QuizOptionTile extends StatefulWidget {
  const QuizOptionTile({
    required this.index,
    required this.text,
    required this.status,
    required this.onTap,
    this.reading,
    this.onSpeak,
    super.key,
  });

  final int index;
  final String text;
  final QuizOptionStatus status;

  /// Romaji under the answer.
  final String? reading;
  final VoidCallback? onTap;
  final VoidCallback? onSpeak;

  @override
  State<QuizOptionTile> createState() => _QuizOptionTileState();
}

class _QuizOptionTileState extends State<QuizOptionTile> {
  bool _pressed = false;

  static const BorderRadius _evenRadius = BorderRadius.only(
    topLeft: Radius.circular(30),
    topRight: Radius.circular(16),
    bottomLeft: Radius.circular(16),
    bottomRight: Radius.circular(30),
  );
  static const BorderRadius _oddRadius = BorderRadius.only(
    topLeft: Radius.circular(16),
    topRight: Radius.circular(30),
    bottomLeft: Radius.circular(30),
    bottomRight: Radius.circular(16),
  );

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final colors = quizTileColors(context, status);
    final reading = widget.reading;
    final radius = _pressed && widget.onTap != null
        ? BorderRadius.circular(18)
        : (widget.index.isEven ? _evenRadius : _oddRadius);
    final letter = String.fromCharCode(65 + widget.index);

    final Widget badgeChild;
    if (status == QuizOptionStatus.correct) {
      badgeChild = Icon(Icons.check_rounded, size: 22, color: colors.badgeText);
    } else if (status == QuizOptionStatus.wrong) {
      badgeChild = Icon(Icons.close_rounded, size: 22, color: colors.badgeText);
    } else {
      badgeChild = Text(
        letter,
        style: TextStyle(
          color: colors.badgeText,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      );
    }

    final shaking = TweenAnimationBuilder<double>(
      tween: Tween<double>(
        begin: 0,
        end: status == QuizOptionStatus.wrong ? 1 : 0,
      ),
      duration: const Duration(milliseconds: 450),
      builder: (context, value, child) => Transform.translate(
        offset: Offset(math.sin(value * math.pi * 6) * 9 * (1 - value), 0),
        child: child,
      ),
      child: AnimatedScale(
        scale: _pressed && widget.onTap != null
            ? 0.97
            : (status == QuizOptionStatus.correct ? 1.02 : 1),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutBack,
        child: Semantics(
          button: widget.onTap != null,
          selected: status == QuizOptionStatus.selected,
          label: context.l10n.t('Option {letter}: {text}', {
            'letter': letter,
            'text': widget.text,
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: widget.onTap == null
                ? null
                : (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: () {
              if (widget.onTap != null) {
                widget.onTap!();
                if (widget.onSpeak != null) {
                  widget.onSpeak!();
                }
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              padding: const EdgeInsets.fromLTRB(12, 12, 18, 12),
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: radius,
                border: Border.all(color: colors.border, width: 2),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.badge,
                      shape: BoxShape.circle,
                    ),
                    child: badgeChild,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.text,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 17,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (reading != null)
                          Text(
                            reading,
                            style: TextStyle(
                              color: colors.text.withValues(alpha: 0.75),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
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
      ),
    );
    return StaggeredEntrance(index: widget.index + 1, child: shaking);
  }
}
