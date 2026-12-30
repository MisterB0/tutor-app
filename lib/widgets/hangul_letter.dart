// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../kana/hangul_composer.dart';
import '../theme/app_theme.dart';
import 'expressive_components.dart';

/// A Korean letter as a building block. Consonants are square and vowels are
/// round, so the kind shows without relying on the colour.
class HangulLetter extends StatelessWidget {
  const HangulLetter(this.letter, {required this.size, super.key});

  final String letter;
  final Size size;

  static BorderRadius radius(bool vowel, Size size) =>
      BorderRadius.circular(size.shortestSide * (vowel ? 0.5 : 0.24));

  static Color background(BuildContext context, bool vowel) =>
      vowel ? context.scheme.primary : context.x.tileAlt;

  @override
  Widget build(BuildContext context) {
    final vowel = isHangulVowel(letter);
    return Container(
      width: size.width,
      height: size.height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background(context, vowel),
        borderRadius: radius(vowel, size),
      ),
      child: Text(
        letter,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: vowel ? context.scheme.onPrimary : context.x.ink,
          fontSize: size.shortestSide * 0.56,
          height: 1.1,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Lets [child] spring in once. Give it a key that changes with the content.
class PopIn extends StatelessWidget {
  const PopIn({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.7, end: 1),
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutBack,
          builder: (_, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: child,
        );
}

/// The way in to building words, on the Hangul page and among the quizzes.
class HangulBuildCard extends StatelessWidget {
  const HangulBuildCard({
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ExpressiveTile(
    color: context.x.tile,
    radius: BorderRadius.circular(30),
    padding: const EdgeInsets.all(16),
    onTap: onTap,
    child: Row(
      children: [
        // 한 in its three blocks, each where it sits in the syllable.
        const ExcludeSemantics(
          child: Column(
            spacing: 4,
            children: [
              Row(
                spacing: 4,
                children: [
                  HangulLetter('ㅎ', size: Size(28, 28)),
                  HangulLetter('ㅏ', size: Size(28, 28)),
                ],
              ),
              HangulLetter('ㄴ', size: Size(60, 24)),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: context.x.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: context.scheme.onSurfaceVariant,
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Icon(
          Icons.chevron_right_rounded,
          color: context.scheme.onSurfaceVariant,
        ),
      ],
    ),
  );
}
